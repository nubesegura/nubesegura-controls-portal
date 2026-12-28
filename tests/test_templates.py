"""Rules of the application stack that no linter knows."""

import json
import shutil
import subprocess
from fnmatch import fnmatchcase
from pathlib import Path
from typing import Any

import pytest
from cfnlint.decode import decode  # type: ignore[import-untyped]

TEMPLATE = Path(__file__).parents[1] / "templates" / "app.yaml"


def load() -> Any:
    template, errors = decode(str(TEMPLATE))
    assert not errors and template is not None
    return template


def value_of(node: Any, template: Any, values: dict[str, str]) -> Any:
    """The part of the condition language that the template uses."""
    if not isinstance(node, dict):
        return node
    ((function, argument),) = node.items()
    if function == "Ref":
        return values[argument]
    if function == "Condition":
        return value_of(template["Conditions"][argument], template, values)
    items = [value_of(item, template, values) for item in argument]
    if function == "Fn::Equals":
        return items[0] == items[1]
    if function == "Fn::Not":
        return not items[0]
    assert function == "Fn::And", function
    return all(items)


def in_mode(node: Any, holds: dict[str, bool]) -> Any:
    """The node as CloudFormation builds it: `Fn::If` resolved, `AWS::NoValue` removed."""
    if isinstance(node, dict):
        if "Fn::If" in node:
            condition, yes, no = node["Fn::If"]
            return in_mode(yes if holds[condition] else no, holds)
        return {key: value for key, item in node.items() if (value := in_mode(item, holds)) != {"Ref": "AWS::NoValue"}}
    if isinstance(node, list):
        return [value for item in node if (value := in_mode(item, holds)) != {"Ref": "AWS::NoValue"}]
    return node


def conditions(template: Any, mode: str, stage: str, key: str = "key-arn") -> dict[str, bool]:
    # The key has a value in both modes: the sample mode must give nothing even then.
    certificate = "" if stage == "prepare" else "certificate-arn"
    values = {"DataMode": mode, "HooksTableKeyArn": key, "AddressStage": stage, "SiteCertificateArn": certificate}
    return {name: value_of(node, template, values) for name, node in template["Conditions"].items()}


def resources(kind: str, mode: str = "sample", stage: str = "prepare", key: str = "key-arn") -> dict[str, Any]:
    template = load()
    holds = conditions(template, mode, stage, key)
    return {
        name: in_mode(item["Properties"], holds)
        for name, item in template["Resources"].items()
        if item["Type"] == kind and ("Condition" not in item or holds[item["Condition"]])
    }


def test_every_route_requires_the_token() -> None:
    routes = resources("AWS::ApiGatewayV2::Route").values()

    assert sorted(route["RouteKey"] for route in routes) == [
        "GET /api/catalog",
        "GET /api/exceptions",
        "POST /api/exception-registrations",
    ]
    assert all(route["AuthorizationType"] == "JWT" and route["AuthorizerId"] for route in routes)


def test_sample_mode_gives_no_permission_on_data() -> None:
    assert not resources("AWS::IAM::Policy") and not resources("AWS::IAM::ManagedPolicy")
    actions: list[str] = []
    for role in resources("AWS::IAM::Role").values():
        assert "ManagedPolicyArns" not in role
        for policy in role["Policies"]:
            for statement in policy["PolicyDocument"]["Statement"]:
                action = statement["Action"]
                actions += [action] if isinstance(action, str) else action

    assert {action.split(":")[0] for action in actions} == {"identitystore", "kms", "logs"}


def statements_of(role: str, mode: str = "real") -> list[dict[str, Any]]:
    properties = resources("AWS::IAM::Role", mode)[role]
    assert "ManagedPolicyArns" not in properties
    return [statement for policy in properties["Policies"] for statement in policy["PolicyDocument"]["Statement"]]


def allow(sid: str, action: str | list[str], resource: Any, **more: Any) -> dict[str, Any]:
    return {"Sid": sid, "Effect": "Allow", "Action": action, "Resource": resource, **more}


def test_the_real_mode_adds_only_these_permissions_on_data() -> None:
    catalog = {"Fn::Sub": "${DataBucket.Arn}/catalog/*"}
    exceptions = {"Fn::Sub": "${DataBucket.Arn}/exceptions/*"}
    region = {"R": {"Fn::Join": ["", {"Fn::Split": ["-", {"Ref": "AWS::Region"}]}]}}
    table = "arn:${AWS::Partition}:dynamodb:${AWS::Region}:${AWS::AccountId}:table/tb-${R}-cfnhooks-exceptions-org"
    through_table = {"StringEquals": {"kms:ViaService": {"Fn::Sub": "dynamodb.${AWS::Region}.amazonaws.com"}}}

    def added(role: str) -> list[dict[str, Any]]:
        sample = statements_of(role, "sample")
        return [statement for statement in statements_of(role) if statement not in sample]

    assert added("CatalogRole") == [allow("ReadPublishedCatalog", "s3:GetObject", catalog)]
    # The directory, its key and the own log group, in both modes.
    own_logs = allow(
        "OwnLogs", ["logs:CreateLogStream", "logs:PutLogEvents"], {"Fn::GetAtt": ["RegisterLogGroup", "Arn"]}
    )
    assert added("RegisterRole") == []
    assert statements_of("RegisterRole") == [*statements_of("CatalogRole", "sample")[:-1], own_logs]
    assert added("ExceptionsRole") == [
        allow("ReadExceptionsCopy", "s3:GetObject", exceptions),
        allow("ScanHooksExceptions", "dynamodb:Scan", {"Fn::Sub": [table, region]}),
        allow("HooksTableKey", "kms:Decrypt", {"Ref": "HooksTableKeyArn"}, Condition=through_table),
    ]
    assert statements_of("PublishRole")[:-1] == [
        allow("ListDataBucket", "s3:ListBucket", {"Fn::GetAtt": ["DataBucket", "Arn"]}),
        allow("ReadPublishedCatalog", "s3:GetObject", catalog),
        allow("WritePublished", "s3:PutObject", [catalog, exceptions]),
    ]
    assert statements_of("PublishRole")[-1] == allow(
        "OwnLogs", ["logs:CreateLogStream", "logs:PutLogEvents"], {"Fn::GetAtt": ["PublishLogGroup", "Arn"]}
    )


def test_the_publisher_role_invokes_one_function_with_an_exact_subject() -> None:
    trust = resources("AWS::IAM::Role", "real")["PublisherRole"]["AssumeRolePolicyDocument"]["Statement"]
    provider = "arn:${AWS::Partition}:iam::${AWS::AccountId}:oidc-provider/token.actions.githubusercontent.com"

    assert trust == [
        {
            "Effect": "Allow",
            "Principal": {"Federated": {"Fn::Sub": provider}},
            "Action": "sts:AssumeRoleWithWebIdentity",
            "Condition": {
                "StringEquals": {
                    "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
                    "token.actions.githubusercontent.com:sub": {"Ref": "PublisherSubject"},
                }
            },
        }
    ]
    assert statements_of("PublisherRole") == [
        allow("InvokePublication", "lambda:InvokeFunction", {"Fn::GetAtt": ["PublishFunction", "Arn"]})
    ]


def test_without_the_hooks_key_there_is_no_table_and_no_permission_on_it() -> None:
    role = resources("AWS::IAM::Role", "real", key="")["ExceptionsRole"]
    sids = [statement["Sid"] for statement in role["Policies"][0]["PolicyDocument"]["Statement"]]
    variables = resources("AWS::Serverless::Function", "real", key="")["ExceptionsFunction"]["Environment"]

    assert sids == ["GroupLookup", "InstanceKey", "ReadExceptionsCopy", "OwnLogs"]
    assert "EXCEPTIONS_TABLE" not in variables["Variables"]


@pytest.mark.parametrize("name", ["CatalogFunction", "ExceptionsFunction", "RegisterFunction"])
def test_the_connected_sources_reach_the_functions_only_with_real_data(name: str) -> None:
    def variables(mode: str) -> dict[str, Any]:
        found: dict[str, Any] = resources("AWS::Serverless::Function", mode)[name]["Environment"]["Variables"]
        return found

    parameter = load()["Parameters"]["ConnectedSources"]
    assert (parameter["Default"], parameter["AllowedValues"]) == ("none", ["none", "hook", "checkov", "both"])
    assert variables("real")["CONNECTED_SOURCES"] == {"Ref": "ConnectedSources"}
    assert "CONNECTED_SOURCES" not in variables("sample")
    assert ("DATA_BUCKET" in variables("real")) == (name != "RegisterFunction")


def test_a_source_that_is_not_connected_raises_no_alarm() -> None:
    patterns = [item["FilterPattern"] for item in resources("AWS::Logs::MetricFilter", "real").values()]

    assert patterns and not [pattern for pattern in patterns if "source_not_connected" in pattern]


def test_the_real_mode_stops_without_its_values() -> None:
    rule = load()["Rules"]["RealModeValues"]

    assert rule["RuleCondition"] == {"Fn::Equals": [{"Ref": "DataMode"}, "real"]}
    assert [item["Assert"] for item in rule["Assertions"]] == [
        {"Fn::Not": [{"Fn::Equals": [{"Ref": name}, ""]}]} for name in ("PublisherSubject",)
    ]


def test_only_the_named_readers_are_left_out_of_the_exceptions_deny() -> None:
    statements = resources("AWS::S3::BucketPolicy")["DataBucketPolicy"]["PolicyDocument"]["Statement"]
    deny = next(item for item in statements if item["Sid"] == "DenyExceptionsReadExceptNamedReaders")
    account = "arn:${AWS::Partition}:iam::${AWS::AccountId}:"
    reserved = account + "role/aws-reserved/sso.amazonaws.com/us-east-2/AWSReservedSSO_"

    assert deny["Effect"] == "Deny" and deny["Principal"] == "*"
    assert list(deny["Action"]) == ["s3:GetObject", "s3:GetObjectVersion"]
    assert deny["Resource"] == {"Fn::Sub": "${DataBucket.Arn}/exceptions/*"}
    assert list(deny["Condition"]) == ["ArnNotLike"]
    assert list(deny["Condition"]["ArnNotLike"]) == ["aws:PrincipalArn"]
    allowed = deny["Condition"]["ArnNotLike"]["aws:PrincipalArn"]
    assert allowed == [
        {"Fn::GetAtt": ["ExceptionsRole", "Arn"]},
        {
            "Fn::Sub": [
                account + "role/iamr-${R}-baseline-breakglass-org",
                {"R": {"Fn::Join": ["", {"Fn::Split": ["-", {"Ref": "AWS::Region"}]}]}},
            ]
        },
        {"Fn::Sub": account + "root"},
        {"Fn::Sub": reserved + "SecOps_*"},
    ]
    for name in ("FinOps", "SecOps-Directory", "SecOps-Executor"):
        other = f"{reserved}{name}_0123456789abcdef"
        assert not any(fnmatchcase(other, item["Fn::Sub"]) for item in allowed[2:])


@pytest.mark.parametrize("mode", ["sample", "real"])
def test_only_the_publisher_and_the_administrators_write_the_data(mode: str) -> None:
    statements = resources("AWS::S3::BucketPolicy", mode)["DataBucketPolicy"]["PolicyDocument"]["Statement"]
    deny = next(item for item in statements if item["Sid"] == "DenyWritesExceptPublisherAndAdministrators")
    account = "arn:${AWS::Partition}:iam::${AWS::AccountId}:"
    region = {"R": {"Fn::Join": ["", {"Fn::Split": ["-", {"Ref": "AWS::Region"}]}]}}
    publisher = [{"Fn::GetAtt": ["PublishRole", "Arn"]}] if mode == "real" else []
    administrators = [
        {"Fn::Sub": [account + "role/iamr-${R}-baseline-breakglass-org", region]},
        {"Fn::Sub": account + "root"},
        {"Fn::Sub": account + "role/aws-reserved/sso.amazonaws.com/us-east-2/AWSReservedSSO_SecOps_*"},
    ]

    assert deny == {
        "Sid": deny["Sid"],
        "Effect": "Deny",
        "Principal": "*",
        "Action": [
            "s3:PutObject",
            "s3:DeleteObject",
            "s3:DeleteObjectVersion",
            "s3:ReplicateObject",
            "s3:ReplicateDelete",
        ],
        "Resource": [{"Fn::Sub": "${DataBucket.Arn}/catalog/*"}, {"Fn::Sub": "${DataBucket.Arn}/exceptions/*"}],
        "Condition": {"ArnNotLike": {"aws:PrincipalArn": publisher + administrators}},
    }


@pytest.mark.parametrize("stage", ["prepare", "both", "own"])
def test_each_stage_of_the_own_address(stage: str) -> None:
    distribution = resources("AWS::CloudFront::Distribution", stage=stage)["Distribution"]["DistributionConfig"]
    api = resources("AWS::ApiGatewayV2::Api", stage=stage)["Api"]
    client = resources("AWS::Cognito::UserPoolClient", stage=stage)["UserPoolClient"]
    template = load()
    address = in_mode(template["Outputs"]["SiteAddress"]["Value"], conditions(template, "sample", stage))
    mapping = resources("AWS::ApiGatewayV2::ApiMapping", stage=stage)["ApiDomainMapping"]
    prepare = stage == "prepare"
    old = [{"Fn::Sub": "https://${Distribution.DomainName}/"}] if stage != "own" else []

    assert distribution.get("Aliases") == (None if prepare else [{"Ref": "SiteDomainName"}])
    assert distribution["ViewerCertificate"] == (
        {"CloudFrontDefaultCertificate": True}
        if prepare
        else {
            "AcmCertificateArn": {"Ref": "SiteCertificateArn"},
            "SslSupportMethod": "sni-only",
            "MinimumProtocolVersion": "TLSv1.2_2021",
        }
    )
    execute_api = {"Fn::Sub": "${Api}.execute-api.${AWS::Region}.${AWS::URLSuffix}"}
    assert distribution["Origins"][1]["DomainName"] == (execute_api if prepare else {"Ref": "ApiDomain"})
    assert api["DisableExecuteApiEndpoint"] is (stage == "own")
    assert client["CallbackURLs"] == [*old, {"Fn::Sub": "https://${SiteDomainName}/"}]
    assert client["LogoutURLs"] == [{"Fn::Sub": item["Fn::Sub"] + "?signed-out"} for item in client["CallbackURLs"]]
    assert address == ({"Fn::GetAtt": ["Distribution", "DomainName"]} if prepare else {"Ref": "SiteDomainName"})
    assert mapping == {"ApiId": {"Ref": "Api"}, "DomainName": {"Ref": "ApiDomain"}, "Stage": {"Ref": "ApiStage"}}


def test_the_own_address_stops_without_its_certificate() -> None:
    rule = load()["Rules"]["OwnAddressValues"]

    assert rule["RuleCondition"] == {"Fn::Not": [{"Fn::Equals": [{"Ref": "AddressStage"}, "prepare"]}]}
    assert [item["Assert"] for item in rule["Assertions"]] == [
        {"Fn::Not": [{"Fn::Equals": [{"Ref": "SiteCertificateArn"}, ""]}]}
    ]


@pytest.mark.parametrize("mode", ["sample", "real"])
@pytest.mark.parametrize(
    ("name", "function", "method_and_path"),
    [
        ("ExceptionsResourcePolicy", "ExceptionsFunction", "GET/api/exceptions"),
        ("RegisterResourcePolicy", "RegisterFunction", "POST/api/exception-registrations"),
    ],
)
def test_only_the_route_invokes_the_function(mode: str, name: str, function: str, method_and_path: str) -> None:
    policy = resources("AWS::Lambda::ResourcePolicy", mode)[name]
    allow_route, deny = policy["PolicyDocument"]["Statement"]
    arn = {"Fn::GetAtt": [function, "Arn"]}
    route = {
        "Fn::Sub": "arn:${AWS::Partition}:execute-api:${AWS::Region}:${AWS::AccountId}:${Api}/*/" + method_and_path
    }

    assert "Condition" not in load()["Resources"][name]
    assert policy["ResourceArn"] == arn
    assert allow_route == {
        "Sid": "AllowApiRoute",
        "Effect": "Allow",
        "Principal": {"Service": "apigateway.amazonaws.com"},
        "Action": "lambda:InvokeFunction",
        "Resource": arn,
        "Condition": {
            "StringEquals": {"aws:SourceAccount": {"Ref": "AWS::AccountId"}},
            "ArnLike": {"aws:SourceArn": route},
        },
    }
    assert deny["Effect"] == "Deny" and deny["Principal"] == "*"
    assert list(deny["Action"]) == ["lambda:InvokeFunction", "lambda:InvokeFunctionUrl"]
    # By name and with any qualifier, $LATEST included.
    assert deny["Resource"] == [arn, {"Fn::Sub": "${" + function + ".Arn}:*"}]
    assert deny["Condition"] == {"ArnNotLike": {"aws:SourceArn": route}}
    # Both resource types write the same policy: no permission names the function, in any form.
    assert function not in json.dumps(list(resources("AWS::Lambda::Permission", mode).values()))


def test_the_list_function_exists_with_its_policy_before_the_api_reaches_it() -> None:
    template = load()["Resources"]
    region = {"R": {"Fn::Join": ["", {"Fn::Split": ["-", {"Ref": "AWS::Region"}]}]}}

    # A new name: the function is created, and receives its policy, before the integration moves to it.
    assert template["ExceptionsFunction"]["Properties"]["FunctionName"] == {
        "Fn::Sub": ["fnc-${R}-ctrlportal-exceptions-read-org", region]
    }
    assert template["ExceptionsIntegration"]["DependsOn"] == "ExceptionsResourcePolicy"


def test_the_audit_records_are_protected_whatever_the_parameters_say() -> None:
    template = load()["Resources"]
    bucket, policy = template["DataBucket"], template["DataBucketPolicy"]
    statements = [
        item
        for item in policy["Properties"]["PolicyDocument"]["Statement"]
        if item.get("Sid", "").startswith("DenyAudit")
    ]
    rules = bucket["Properties"]["LifecycleConfiguration"]["Rules"]
    rule = next(item for item in rules if item["Id"] == "expire-audit-records")

    assert "Condition" not in bucket and "Condition" not in policy
    assert "Condition" not in template["RegisterResourcePolicy"]
    assert "Fn::If" not in json.dumps([statements, rule])
    assert [item["Sid"] for item in statements] == [
        "DenyAuditReadExceptNamedReaders",
        "DenyAuditWriteExceptRegistration",
        "DenyAuditOverwrite",
        "DenyAuditDeleteExceptAdministrators",
    ]
    assert all(item["Effect"] == "Deny" and item["Principal"] == "*" for item in statements)
    assert all(item["Resource"] == {"Fn::Sub": "${DataBucket.Arn}/audit/*"} for item in statements)
    account = "arn:${AWS::Partition}:iam::${AWS::AccountId}:"
    region = {"R": {"Fn::Join": ["", {"Fn::Split": ["-", {"Ref": "AWS::Region"}]}]}}
    break_glass = {"Fn::Sub": [account + "role/iamr-${R}-baseline-breakglass-org", region]}
    root = {"Fn::Sub": account + "root"}
    sec_ops = {"Fn::Sub": account + "role/aws-reserved/sso.amazonaws.com/us-east-2/AWSReservedSSO_SecOps_*"}
    register = {"Fn::Sub": [account + "role/iamr-${R}-ctrlportal-register-org", region]}

    def except_for(principals: Any) -> dict[str, Any]:
        return {"ArnNotLike": {"aws:PrincipalArn": principals}}

    assert [(list(item["Action"]) if isinstance(item["Action"], list) else item["Action"]) for item in statements] == [
        ["s3:GetObject", "s3:GetObjectVersion"],
        ["s3:PutObject", "s3:ReplicateObject"],
        "s3:PutObject",
        ["s3:DeleteObject", "s3:DeleteObjectVersion", "s3:ReplicateDelete"],
    ]
    assert [item["Condition"] for item in statements] == [
        except_for([break_glass, root, sec_ops]),
        except_for(register),
        {"Null": {"s3:if-none-match": "true"}},
        except_for([break_glass, root]),
    ]
    assert rule["Status"] == "Enabled"
    assert (rule["Prefix"], rule["ExpirationInDays"]) == ("audit/", 365)
    assert rule["NoncurrentVersionExpiration"] == {"NoncurrentDays": 1}


def test_a_failed_registration_raises_the_alarm() -> None:
    failures = resources("AWS::Logs::MetricFilter")["RegisterFailureFilter"]
    alarm = resources("AWS::CloudWatch::Alarm")["RegisterFailuresAlarm"]
    events = ("audit_failed", "not_confirmed", "source_unavailable")

    assert failures["FilterPattern"] == "{ " + " || ".join(f'$.event = "{name}"' for name in events) + " }"
    assert failures["LogGroupName"] == {"Ref": "RegisterLogGroup"}
    assert alarm["AlarmActions"] == [{"Ref": "AlertTopic"}]
    counted = [item["MetricStat"]["Metric"]["MetricName"] for item in alarm["Metrics"] if "MetricStat" in item]
    assert counted == [failures["MetricTransformations"][0]["MetricName"], "Errors"]
    assert alarm["Metrics"][-1]["Expression"] == "failures + errors" and alarm["Threshold"] == 1


@pytest.mark.parametrize("stage", ["prepare", "both", "own"])
@pytest.mark.parametrize("mode", ["sample", "real"])
def test_post_is_allowed_only_with_the_guard(mode: str, stage: str) -> None:
    distribution = resources("AWS::CloudFront::Distribution", mode, stage)["Distribution"]["DistributionConfig"]
    behaviors = [distribution["DefaultCacheBehavior"], *distribution["CacheBehaviors"]]
    with_post = [item for item in behaviors if "POST" in item["AllowedMethods"]]

    assert [item["PathPattern"] for item in with_post] == ["/api/*"]
    assert with_post[0]["FunctionAssociations"] == [
        {
            "EventType": "viewer-request",
            "FunctionARN": {"Fn::GetAtt": ["ApiGuardFunction", "FunctionMetadata.FunctionARN"]},
        }
    ]
    assert resources("AWS::CloudFront::Function", mode, stage)["ApiGuardFunction"]["AutoPublish"] is True


REGISTRATION = "/api/exception-registrations"


def length(value: str, *more: str) -> dict[str, Any]:
    """The `content-length` header as CloudFront gives it to a function."""
    header: dict[str, Any] = {"value": value}
    if more:
        header["multiValue"] = [{"value": item} for item in (value, *more)]
    return {"content-length": header}


@pytest.mark.parametrize(
    ("method", "uri", "headers", "status"),
    [
        ("POST", REGISTRATION, length("1"), None),
        ("POST", REGISTRATION, length("8192"), None),
        ("POST", REGISTRATION, length("8193"), 413),
        ("POST", REGISTRATION, length("0"), 411),
        ("POST", REGISTRATION, {}, 411),
        ("POST", REGISTRATION, length("5", "5"), 411),
        ("POST", REGISTRATION, length("5, 5"), 411),
        ("POST", REGISTRATION, length("1e3"), 411),
        ("POST", REGISTRATION, length("-1"), 411),
        ("POST", REGISTRATION, {**length("5"), "transfer-encoding": {"value": "chunked"}}, 411),
        ("POST", "/api/exceptions", length("5"), 404),
        ("POST", REGISTRATION + "/", length("5"), 404),
        ("PUT", REGISTRATION, length("5"), 405),
        ("DELETE", "/api/exceptions", {}, 405),
        ("OPTIONS", REGISTRATION, {}, 405),
        ("HEAD", "/api/catalog", {}, 405),
        ("GET", "/api/catalog", {}, None),
        ("GET", "/api/exceptions", {"authorization": {"value": "token"}}, None),
    ],
)
def test_the_edge_guard(method: str, uri: str, headers: dict[str, Any], status: int | None) -> None:
    """Runs the code of the template. `None`: the request goes on to the API as it came."""
    node = shutil.which("node")
    assert node, "Node.js is required to run the code of the CloudFront function"
    code = resources("AWS::CloudFront::Function")["ApiGuardFunction"]["FunctionCode"]
    request = {"method": method, "uri": uri, "headers": headers}
    call = "process.stdout.write(JSON.stringify(handler({request: JSON.parse(process.argv[1])})))"
    script = [node, "-e", f"{code}\n{call}", json.dumps(request)]
    result = json.loads(subprocess.run(script, capture_output=True, text=True, timeout=30, check=True).stdout)  # noqa: S603

    if status is None:
        assert result == request
    else:
        assert result["statusCode"] == status and set(result) == {"statusCode", "statusDescription"}
