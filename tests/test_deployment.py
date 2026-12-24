"""The deployment scheme: deploy prepares change sets, apply executes one plan. `aws`, `sam` and `gh` are fakes."""

import json
import os
import subprocess
from pathlib import Path
from typing import Any

import pytest
import yaml  # type: ignore[import-untyped]

ROOT = Path(__file__).parents[1]
APP = "stk-useast2-ctrlportal-app-org"
EDGE = "stk-useast1-ctrlportal-edge-org"
SHA = "a" * 40
PLAN = f"plan-{SHA}-7-1"
LEAKS = ["123456789012", "arn:aws:", "owner@example.com", "bckt-private", "E1OLD", "E2NEW", "d-0123456789"]


def change(logical_id: str, action: str = "Add", replacement: str | None = None) -> dict[str, str]:
    item = {"LogicalResourceId": logical_id, "ResourceType": "AWS::S3::Bucket", "Action": action}
    return item if replacement is None else {**item, "Replacement": replacement}


def deployed() -> dict[str, Any]:
    stored = {"DistributionId": "E1OLD", "HooksTableKeyArn": "****"}
    return {name: {"status": "UPDATE_COMPLETE", "parameters": dict(stored)} for name in (APP, EDGE)}


class Pipeline:
    def __init__(self, tmp: Path, stage: str = "prepare", **state: Any) -> None:
        self.tmp = tmp
        # A copy of what the script reads, so that the stage of the committed parameters does not decide the tests.
        self.repo = tmp / "repo"
        for folder in ("scripts", "parameters"):
            (self.repo / folder).mkdir(parents=True)
        for name in ("scripts/changesets.sh", "samconfig.toml", "templates"):
            (self.repo / name).symlink_to(ROOT / name)
        values = json.loads((ROOT / "parameters/org.json").read_text())
        (self.repo / "parameters/org.json").write_text(json.dumps({**values, "AddressStage": stage}))
        (tmp / "bin").mkdir()
        for tool in ("aws", "sam", "gh"):
            (tmp / "bin" / tool).symlink_to(ROOT / "tests/fakes/tool.py")
        self.path = tmp / "state.json"
        start = {"stacks": {}, "sets": {}, "calls": [], "changes": {}, "distribution": "E1OLD", "head": SHA, "runs": []}
        self.path.write_text(json.dumps({**start, **state}))
        self.output = ""

    def state(self) -> dict[str, Any]:
        return json.loads(self.path.read_text())  # type: ignore[no-any-return]

    def update(self, **values: Any) -> None:
        self.path.write_text(json.dumps({**self.state(), **values}))

    def run(self, *arguments: str) -> subprocess.CompletedProcess[str]:
        env = {
            "PATH": f"{self.tmp / 'bin'}:{os.environ['PATH']}",
            "FAKE_STATE": str(self.path),
            "RUNNER_TEMP": str(self.tmp),
            "GITHUB_STEP_SUMMARY": str(self.tmp / "summary.md"),
            "GITHUB_OUTPUT": str(self.tmp / "output"),
            "GITHUB_REPOSITORY": "org/portal",
            "GITHUB_SHA": SHA,
            "GITHUB_RUN_NUMBER": "7",
            "GITHUB_RUN_ATTEMPT": "1",
            "ALERT_EMAIL": "owner@example.com",
            "SAML_METADATA_URL": "https://example.com/metadata/x",
            "IDENTITY_STORE_ID": "d-0123456789",
            "INSTANCE_KEY_ARN": "arn:aws:kms:us-east-2:123456789012:key/abc",
            "GROUP_IDS": '{"SecOps":"g"}',
            "HOOKS_TABLE_KEY_ARN": "",
            "PUBLISHER_SUBJECT": "",
        }
        script = ["bash", str(self.repo / "scripts/changesets.sh"), *arguments]
        result = subprocess.run(script, env=env, capture_output=True, text=True, timeout=60)  # noqa: S603
        self.output = result.stdout + result.stderr
        return result

    def summary(self) -> str:
        return (self.tmp / "summary.md").read_text()

    def operations(self, operation: str) -> list[str]:
        """The stacks on which an operation of CloudFormation was called."""
        return [call[call.index("--stack-name") + 1] for call in self.state()["calls"] if operation in call]

    def assert_nothing_private(self) -> None:
        # A mask command is read by the runner and never shown.
        shown = [line for line in self.output.splitlines() if not line.startswith("::add-mask::")]
        text = "\n".join(shown) + self.summary()
        assert not [value for value in LEAKS if value in text], text


def test_the_first_deployment_plans_the_application_and_apply_does_the_edge_stack_after_it(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, changes={APP: [change("Distribution")], EDGE: [change("AccessLogGroup")]})

    assert pipeline.run("plan").returncode == 0, pipeline.output
    assert pipeline.operations("create-change-set") == [APP]
    assert pipeline.operations("execute-change-set") == []
    assert "FIRST DEPLOYMENT" in pipeline.summary() and "AccessLogDelivery (AWS::Logs::Delivery)" in pipeline.summary()
    assert f"`{PLAN}`" in pipeline.summary()
    assert pipeline.state()["sets"][f"{APP}/{PLAN}"]["type"] == "CREATE"
    pipeline.assert_nothing_private()

    # A second plan finds the stack in REVIEW_IN_PROGRESS and still creates it.
    assert pipeline.run("plan").returncode == 0, pipeline.output
    assert pipeline.state()["sets"][f"{APP}/{PLAN}"]["type"] == "CREATE"

    assert pipeline.run("apply", PLAN).returncode == 0, pipeline.output
    assert pipeline.operations("execute-change-set") == [APP, EDGE]
    assert pipeline.operations("update-termination-protection") == [APP, EDGE]
    assert pipeline.state()["stacks"][EDGE]["parameters"]["DistributionId"] == "E1OLD"
    pipeline.assert_nothing_private()


def test_an_update_plan_shows_the_changes_flags_the_dangerous_ones_and_prints_nothing_private(tmp_path: Path) -> None:
    changes = {
        APP: [change("SiteBucket", "Remove"), change("UserPool", "Modify", "True"), change("Api", "Modify", "False")]
    }
    pipeline = Pipeline(tmp_path, stacks=deployed(), changes=changes)

    assert pipeline.run("plan").returncode == 0, pipeline.output

    summary = pipeline.summary()
    assert "| SiteBucket | AWS::S3::Bucket | Remove | - | **DELETED** |" in summary
    assert "| UserPool | AWS::S3::Bucket | Modify | True | **REPLACED** |" in summary
    assert "| Api | AWS::S3::Bucket | Modify | False |  |" in summary
    assert "WARNING: 2 resources" in summary and "Edge stack: no changes." in summary
    assert pipeline.operations("execute-change-set") == []
    passed = {item["ParameterKey"]: item for item in pipeline.state()["sets"][f"{APP}/{PLAN}"]["parameters"]}
    # A missing private value keeps what the stack has and is never passed empty; an undeclared public one is left out.
    assert passed["HooksTableKeyArn"] == {"ParameterKey": "HooksTableKeyArn", "UsePreviousValue": True}
    assert "PublisherSubject" not in passed and "DownloadThresholdBytes" not in passed
    pipeline.assert_nothing_private()


def test_without_changes_the_plan_succeeds_and_apply_executes_nothing(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, stacks=deployed())

    assert pipeline.run("plan").returncode == 0, pipeline.output
    assert "Nothing to change in the stacks" in pipeline.summary()
    assert pipeline.run("apply", PLAN).returncode == 0, pipeline.output
    assert pipeline.operations("execute-change-set") == []
    assert pipeline.operations("update-termination-protection") == [APP, EDGE]
    # The publication of the site reads them.
    assert "E1OLD" in (tmp_path / "outputs.json").read_text()


def test_apply_stops_when_the_distribution_is_not_the_one_of_the_edge_plan(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, stacks=deployed(), changes={EDGE: [change("DownloadsAlarm", "Modify", "False")]})
    assert pipeline.run("plan").returncode == 0, pipeline.output
    pipeline.update(distribution="E2NEW")

    assert pipeline.run("apply", PLAN).returncode != 0
    assert "distribution changed" in pipeline.output
    assert pipeline.operations("execute-change-set") == []


def test_apply_executes_nothing_when_one_change_set_of_the_plan_is_gone(tmp_path: Path) -> None:
    changes = {APP: [change("Api")], EDGE: [change("DownloadsAlarm")]}
    pipeline = Pipeline(tmp_path, stacks=deployed(), changes=changes)
    assert pipeline.run("plan").returncode == 0, pipeline.output
    pipeline.update(sets={key: value for key, value in pipeline.state()["sets"].items() if key.startswith(APP)})

    assert pipeline.run("apply", PLAN).returncode != 0
    assert "not available" in pipeline.output
    assert pipeline.operations("execute-change-set") == []


def test_a_failed_execution_shows_only_names_and_kinds_of_error(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, stacks=deployed(), changes={APP: [change("Distribution")]}, execution_fails=True)
    assert pipeline.run("plan").returncode == 0, pipeline.output

    assert pipeline.run("apply", PLAN).returncode != 0
    assert "Distribution\tCREATE_FAILED" in pipeline.output and "ValidationError" in pipeline.output
    pipeline.assert_nothing_private()


@pytest.mark.parametrize("failing", [[APP, 2], [EDGE, 1], [EDGE, 2]])
def test_a_failed_state_read_stops_the_plan_and_is_never_a_first_deployment(tmp_path: Path, failing: list[Any]) -> None:
    changes = {APP: [change("Api")], EDGE: [change("DownloadsAlarm", "Remove")]}
    pipeline = Pipeline(tmp_path, stacks=deployed(), changes=changes, failing_read=failing)

    assert pipeline.run("plan").returncode != 0, pipeline.output
    assert not (tmp_path / "plan/plan.json").exists()


def test_the_certificate_of_the_site_goes_from_the_edge_stack_to_the_application(tmp_path: Path) -> None:
    stacks = deployed()
    stacks[EDGE]["certificate"] = True
    pipeline = Pipeline(tmp_path, stage="both", stacks=stacks, changes={APP: [change("Distribution", "Modify")]})

    assert pipeline.run("plan").returncode == 0, pipeline.output
    passed = {item["ParameterKey"] for item in pipeline.state()["sets"][f"{APP}/{PLAN}"]["parameters"]}
    assert "SiteCertificateArn" in passed
    pipeline.assert_nothing_private()


@pytest.mark.parametrize(("stage", "accepted"), [("prepare", True), ("both", False), ("own", False)])
def test_only_prepare_is_planned_without_the_site_certificate(tmp_path: Path, stage: str, accepted: bool) -> None:
    pipeline = Pipeline(tmp_path, stage=stage, stacks=deployed())

    assert (pipeline.run("plan").returncode == 0) is accepted, pipeline.output


def test_a_failed_read_of_the_certificate_is_not_an_absent_one(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, stacks=deployed(), failing_outputs=EDGE)

    assert pipeline.run("plan").returncode != 0
    assert pipeline.operations("create-change-set") == []


def test_a_failed_edge_stack_leaves_the_application_stack_protected(tmp_path: Path) -> None:
    changes = {APP: [change("Api")], EDGE: [change("DownloadsAlarm")]}
    pipeline = Pipeline(tmp_path, stacks=deployed(), changes=changes, execution_fails=EDGE)
    assert pipeline.run("plan").returncode == 0, pipeline.output

    assert pipeline.run("apply", PLAN).returncode != 0
    assert pipeline.operations("update-termination-protection") == [APP]


def test_a_refused_termination_protection_fails_apply(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, stacks=deployed(), protection_refused=EDGE)
    assert pipeline.run("plan").returncode == 0, pipeline.output

    assert pipeline.run("apply", PLAN).returncode != 0
    pipeline.assert_nothing_private()


def test_apply_stops_before_executing_when_the_state_of_the_stack_cannot_be_read(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, stacks=deployed(), changes={APP: [change("Api")]})
    assert pipeline.run("plan").returncode == 0, pipeline.output
    pipeline.update(reads={}, failing_read=[APP, 1])

    assert pipeline.run("apply", PLAN).returncode != 0
    assert pipeline.operations("execute-change-set") == []


def test_apply_never_changes_an_existing_edge_stack_without_a_review(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, changes={APP: [change("Api")], EDGE: [change("DownloadsAlarm", "Remove")]})
    assert pipeline.run("plan").returncode == 0, pipeline.output
    pipeline.update(stacks={**pipeline.state()["stacks"], EDGE: deployed()[EDGE]})

    assert pipeline.run("apply", PLAN).returncode != 0
    assert pipeline.operations("execute-change-set") == []


@pytest.mark.parametrize("edge_exists", [False, True])
def test_an_application_stack_without_outputs_is_planned(tmp_path: Path, edge_exists: bool) -> None:
    stacks = {APP: {"status": "IMPORT_COMPLETE", "parameters": {}, "no_outputs": True}}
    if edge_exists:
        stacks[EDGE] = deployed()[EDGE]
    changes = {APP: [change("Distribution")], EDGE: [change("DownloadsAlarm")]}
    pipeline = Pipeline(tmp_path, stacks=stacks, changes=changes, distribution="E2NEW")

    assert pipeline.run("plan").returncode == 0, pipeline.output
    assert pipeline.operations("create-change-set") == [APP]
    # An existing edge stack waits for the next plan: apply stops after the application stack.
    assert (pipeline.run("apply", PLAN).returncode == 0) is not edge_exists, pipeline.output
    assert pipeline.operations("execute-change-set") == ([APP] if edge_exists else [APP, EDGE])


def test_a_stack_that_failed_its_creation_is_refused(tmp_path: Path) -> None:
    pipeline = Pipeline(tmp_path, stacks={APP: {"status": "ROLLBACK_COMPLETE", "parameters": {}}})

    assert pipeline.run("plan").returncode != 0
    assert "ROLLBACK_COMPLETE" in pipeline.output and pipeline.operations("create-change-set") == []


@pytest.mark.parametrize(
    "plan",
    ["", "7", f"plan-{SHA}-7", f"plan-{SHA[:8]}-7-1", f"{PLAN}; true", f"{PLAN}\n{PLAN}", f"plan-{'b' * 40}-7-1"],
)
def test_apply_refuses_another_form_or_another_commit_before_any_call(tmp_path: Path, plan: str) -> None:
    pipeline = Pipeline(tmp_path)

    assert pipeline.run("require_plan_id", plan).returncode != 0
    assert pipeline.run("check_run", plan).returncode != 0
    assert pipeline.state()["calls"] == []


def deploy_run(**values: Any) -> dict[str, Any]:
    repository = {"full_name": "org/portal"}
    run = {"id": 99, "run_number": 7, "run_attempt": 1, "head_sha": SHA, "head_branch": "main", "event": "push"}
    run |= {"status": "completed", "conclusion": "success", "repository": repository, "head_repository": repository}
    return run | values


@pytest.mark.parametrize(
    ("state", "accepted"),
    [
        ({"runs": [deploy_run()]}, True),
        ({"runs": [deploy_run()], "head": "b" * 40}, False),
        ({"runs": [deploy_run(id=100, run_number=8), deploy_run()]}, False),
        ({"runs": [deploy_run(conclusion="failure")]}, False),
        ({"runs": [deploy_run(run_attempt=2)]}, False),
        ({"runs": [deploy_run(event="pull_request")]}, False),
        ({"runs": [deploy_run(head_repository={"full_name": "fork/portal"})]}, False),
        ({"runs": []}, False),
    ],
)
def test_apply_takes_only_the_newest_successful_run_of_the_head_of_main(
    tmp_path: Path, state: dict[str, Any], accepted: bool
) -> None:
    pipeline = Pipeline(tmp_path, **state)

    assert (pipeline.run("check_run", PLAN).returncode == 0) is accepted, pipeline.output
    if accepted:
        assert (tmp_path / "output").read_text() == "run-id=99\n"


def test_the_workflows_keep_the_split_and_no_expression_inside_a_script() -> None:
    workflows = {
        name: yaml.safe_load((ROOT / f".github/workflows/{name}.yml").read_text(encoding="utf-8"))
        for name in ("deploy", "apply")
    }
    steps = {name: [step for job in flow["jobs"].values() for step in job["steps"]] for name, flow in workflows.items()}
    scripts = {name: "\n".join(step.get("run", "") for step in found) for name, found in steps.items()}

    # YAML reads the key "on" as true. Only a person starts apply.
    assert list(workflows["apply"][True]) == ["workflow_dispatch"]
    assert workflows["deploy"]["concurrency"] == workflows["apply"]["concurrency"]
    assert workflows["apply"]["concurrency"]["cancel-in-progress"] is False
    assert "${{" not in scripts["deploy"] + scripts["apply"]
    assert "apply" not in scripts["deploy"].split() and "execute-change-set" not in scripts["deploy"]
    assert "sam deploy" not in scripts["deploy"] + scripts["apply"]
    # Both checks of the plan run before the job asks for AWS credentials.
    names = [step.get("run", step.get("uses", "")) for step in steps["apply"]]
    credentials = next(i for i, text in enumerate(names) if "configure-aws-credentials" in text)
    assert [i for i, text in enumerate(names) if "require_plan_id" in text or "check_run" in text] < [credentials]
