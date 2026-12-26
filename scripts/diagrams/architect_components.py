"""Components diagram of the controls portal.

Needs drawio_lib.py, the diagram library of the organization, in PYTHONPATH.
Usage: python scripts/diagrams/architect_components.py docs [--png]
"""

import sys

from drawio_lib import GREY, Diagram

args = [a for a in sys.argv[1:] if not a.startswith("--")]
W = 2800
d = Diagram("controls portal components", W, 2300, cloud="aws")
d.title_bar("Controls portal - AWS components (one environment, read-only)")


def plain(cid, x, y, w, h, label, stroke="#334155", fill="#f1f5f9", dashed=False, **kw):
    d.box(
        cid,
        x,
        y,
        w,
        h,
        label,
        fill=fill,
        stroke=stroke,
        dashed=dashed,
        valign="middle",
        align="center",
        bold=False,
        **kw,
    )


# Containers
d.container("acct", 360, 110, 1940, 1440, "AWS account: Shared Services", "account")
d.container(
    "reg", 830, 195, 1440, 1310, "Region us-east-2 - application stack stk-useast2-ctrlportal-app-org", "region"
)
d.container(
    "edge",
    390,
    780,
    410,
    460,
    "Region us-east-1 - edge stack<br>stk-useast1-ctrlportal-edge-org",
    "stack",
    title="bottom",
)
d.container("fns", 1360, 610, 250, 410, "Read functions", "stack")
d.container("hooks", 1750, 830, 270, 195, "Owned by the hooks repository", "external")
d.box(
    "pubbox",
    1700,
    1060,
    360,
    175,
    "Only with real data: not active yet",
    stroke=GREY,
    dashed=True,
    fill="#fafafa",
    fs=13,
)
d.container("mgmt", 2340, 195, 420, 670, "Management account of the organization", "external")
d.container("ghc", 30, 1300, 300, 260, "GitHub Actions, main only", "external")
plain("deploy", 45, 1345, 270, 85, "<b>deploy</b> (on merge)<br>prepares the change sets,<br>executes nothing")
plain("apply", 45, 1455, 270, 85, "<b>apply</b> (started by hand)<br>executes them and<br>publishes the site")
plain("pub", 2340, 1080, 420, 120, "Publishers: hooks and Checkov repositories<br>(not active yet)", dashed=True)
plain("mail", 1370, 1590, 260, 80, "Operations mailbox")
d.box("dns", 30, 160, 310, 110, "", fill="#fafafa", stroke=GREY, dashed=True)
d.icon("r53", 90, 215, "route_53", "net", "DNS records, owned by<br>nubesegura-aws-dns", lab="right")
plain(
    "stages",
    400,
    355,
    380,
    75,
    "Own address: <b>controls.nube-segura.com</b><br>turned on in stages: prepare, both, own",
    stroke="#232F3E",
    fill="#ffffff",
)

# Icons
d.icon("users", 170, 520, "users", "user", "Person in a<br>listed group")
d.icon("cdn", 590, 520, "cloudfront", "net", "cfd-useast2-<br>ctrlportal-org", lab="above")
d.icon("site", 940, 520, "s3", "storage", "Site bucket<br>private, static files")
d.icon("pool", 1150, 340, "cognito", "sec", "Cognito user pool<br>SAML federation", lab="above")
d.icon("apigw", 1150, 700, "api_gateway", "net", "HTTP API, JWT authorizer<br>own name: api subdomain")
d.icon("apicert", 1150, 900, "certificate_manager_3", "sec", "API certificate<br>(ACM)")
d.icon("fnCat", 1480, 700, "lambda", "compute", "fnc-...-catalog-org")
d.icon("fnExc", 1480, 900, "lambda", "compute", "fnc-...-exceptions-read-org")
d.icon("data", 1880, 700, "s3", "storage", "Data bucket<br>catalog/, exceptions/")
d.icon("table", 1880, 920, "dynamodb", "db", "Hook exceptions table")
d.icon("fnPub", 1880, 1130, "lambda", "compute", "fnc-...-publish-org<br>and publisher role")
d.icon("cflog", 500, 880, "cloudwatch_2", "mgmt", "CloudFront<br>access log")
d.icon("acm", 690, 880, "certificate_manager_3", "sec", "Site certificate<br>(ACM)")
d.icon("alE", 500, 1060, "cloudwatch_2", "mgmt", "3 alarms: downloads,<br>certificate expiry")
d.icon("snsE", 690, 1060, "sns", "integ", "Alert topic<br>us-east-1")
d.icon("cw", 1150, 1330, "cloudwatch_2", "mgmt", "Logs and 5 alarms")
d.icon("sns", 1500, 1330, "sns", "integ", "sns-...-alerts-org", lab="above")
d.icon("bdg", 1850, 1330, "budgets_2", "mgmt", "Monthly budget")
d.icon("cfn", 590, 1440, "cloudformation", "mgmt", "CloudFormation (SAM)<br>both stacks")
d.icon(
    "idc", 2550, 340, "mxgraph.aws4.single_sign_on", "sec", "IAM Identity Center<br>Identity Store: groups", lab="above"
)
d.icon("key", 2550, 700, "key_management_service", "sec", "Identity Center key<br>(group lookups)")


def later(src, dst, a, b, pts=(), lp=0.0):
    d.edge(src, dst, a, b, pts, num="auto", color=GREY, lp=lp)


# Arrows
d.edge("users", "cdn", (1, 0.5), (0, 0.5), num="auto")
d.edge("cdn", "site", (1, 0.5), (0, 0.5), num="auto")
d.edge("users", "pool", (0.5, 0), (0, 0.5), [(170, 320 + 20)], num="auto", lp=0.3)
d.edge("pool", "idc", (1, 0.5), (0, 0.5), num="auto", kind="trust", lp=0.2)
d.edge("cdn", "apigw", (0.5, 1), (0, 0.5), [(590, 700)], num="auto", lp=0.2)
d.edge("apigw", "pool", (0.5, 0), (0.5, 1), num="auto", kind="trust")
d.edge("apigw", "fns", (1, 0.5), (0, round((700 - 610) / 410, 4)), num="auto", lp=0.1)
d.edge("fns", "idc", (0.5, 0), (0.5, 1), [(1485, 545), (2550, 545)], num="auto")
later("fnCat", "data", (1, 0.5), (0, 0.5), lp=0.2)
later("fnExc", "data", (1, 0.25), (0, 0.75), [(1660, 880.5), (1660, 719.5)], lp=-0.4)
later("fnExc", "table", (1, round((920 - 861) / 78, 4)), (0, 0.5), lp=0.2)
later("pub", "fnPub", (0, 0.5), (1, round((1140 - 1091) / 78, 4)), lp=-0.3)
later("fnPub", "data", (1, 0.25), (1, 0.5), [(2130, 1110.5), (2130, 700)])
d.edge("cdn", "cflog", (0, 0.75), (0, 0.5), [(430, 539.5), (430, 880)], num="auto", kind="event")
d.edge("alE", "snsE", (1, 0.5), (0, 0.5), num="auto", kind="alert")
d.edge("snsE", "mail", (1, 0.5), (0, 0.5), [(785, 1060), (785, 1630)], num="auto", kind="alert", lp=0.3)
d.edge("cw", "sns", (1, 0.5), (0, 0.5), num="auto", kind="alert")
d.edge("bdg", "sns", (0, 0.5), (1, 0.5), num="auto", kind="alert")
d.edge("sns", "mail", (0.5, 1), (0.5, 0), num="auto", kind="alert", lp=0.4)
d.edge("deploy", "cfn", (1, 0.5), (0, 0.25), [(450, 1387.5), (450, 1420.5)], num="auto", kind="control", lp=-0.3)
d.edge("apply", "cfn", (1, 0.5), (0, 0.75), [(450, 1497.5), (450, 1459.5)], num="auto", kind="control", lp=-0.3)

bottom = d.legend(
    40,
    1720,
    W - 80,
    [
        (None, "Site and login"),
        ((1, 2), "The browser loads the static site from CloudFront. Only the distribution reads the site bucket."),
        (
            (3, 4),
            "The person signs in: Cognito sends the browser to IAM Identity Center (SAML) and issues short tokens.",
        ),
        (None, "Data requests"),
        (
            5,
            "Calls to /api/* use the same address, without cache, with the token; "
            "CloudFront calls the API by its own name.",
        ),
        (6, "The API checks the token against the user pool."),
        (7, "Each route has its own function and role: catalog and exceptions."),
        (
            8,
            "Before they answer, both functions read the status and the groups "
            "of the person, live, from the Identity Store.",
        ),
        (None, "Real data (grey arrows, not active yet)"),
        (9, "The catalog function reads only catalog/."),
        ((10, 11), "The exceptions function reads only exceptions/ and the table of the hooks repository."),
        (
            (12, 13),
            "A publisher invokes the publication function, which validates the document "
            "before it replaces the previous one.",
        ),
        (None, "Operation and deployment"),
        (14, "CloudFront delivers its access log to us-east-1."),
        ((15, 16), "us-east-1: alarms on downloads and on the site certificate send an email through their topic."),
        (
            (17, 18, 19),
            "us-east-2: alarms on failures, requests, data sources and the API certificate, "
            "and the budget notices, send an email.",
        ),
        (20, "deploy builds the package and creates the change sets of both stacks. It executes none."),
        (21, "apply executes those change sets and publishes the site files."),
    ],
    notes=[
        "With sample data, the current mode, the functions use samples packaged with them and have no access to the "
        "data bucket or the table; the publication function and the publisher role do not exist.",
        "Own address, stages: prepare creates the certificates and the API name; both adds the address to CloudFront "
        "next to the AWS one; own accepts sign-in only on the own address.",
        "DNS records of the other repository: the site name to CloudFront, the API name to API Gateway, and the "
        "certificate validation records.",
        "The SAML application of Identity Center is created by hand. The deploy role belongs to the accounts baseline. "
        "No VPC. The other workflows check the code and do not deploy.",
        "Solid: synchronous call. Dashed navy: trust or log delivery. Red: alerts. Orange dashed: deployment. Grey: "
        "only with real data. Grey dashed box: other repository or account, or not active yet.",
    ],
    semantics=False,
)
# The last heading falls at the foot of the left column: move it to the top of the right one.
head = "&lt;br&gt;&lt;br&gt;&lt;b&gt;Operation and deployment&lt;/b&gt;"
right = next(i for i, c in enumerate(d.cells) if c.startswith('<mxCell id="legend_right"'))
if any(head in c for c in d.cells):
    d.cells = [c.replace(head, "") for c in d.cells]
    d.cells[right] = d.cells[right].replace(
        'value="', 'value="&lt;b&gt;Operation and deployment&lt;/b&gt;&lt;br&gt;', 1
    )
d.h = bottom + 40
d.write(args[0] if args else "docs", "architect_components", png="--png" in sys.argv)
