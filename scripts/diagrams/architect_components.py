"""Components diagram of the controls portal (draft).

Needs drawio_lib.py, the diagram library of the organization, in PYTHONPATH.
Usage: python scripts/diagrams/architect_components.py docs [--png]
Writes architect_components.drawio and, with --png, the PNG (needs Chrome, Edge or Chromium and network access).
"""

import sys

from drawio_lib import Diagram

args = [a for a in sys.argv[1:] if not a.startswith("--")]
W = 2800
d = Diagram("controls portal components", W, 2100, cloud="aws")
d.title_bar("Controls portal - AWS components (one environment, read-only)", draft="spec 001")

# Containers
d.container("acct", 340, 110, 1880, 1470, "AWS account: Shared Services", "account")
d.container("reg", 700, 230, 1480, 1110, "Region us-east-2 - stk-useast2-ctrlportal-app-org", "region")
d.container("edge", 380, 780, 280, 365, "Region us-east-1<br>stk-useast1-ctrlportal-edge-org", "stack",
            title="bottom")
d.container("api", 1160, 590, 280, 420, "Serving functions", "stack")
d.container("hooks", 1760, 800, 280, 220, "Owned by the hooks repository", "external")
d.container("band", 380, 1370, 1800, 180, "Deployment, monitoring and cost", "band")
d.container("mgmt", 2280, 200, 480, 300, "Management account of the organization", "external")
d.box("pub", 40, 1100, 260, 120, "Publishers<br>hooks and Checkov<br>repositories (stage 4)", fill="#f1f5f9",
      stroke="#334155", valign="middle", align="center", bold=False)
d.box("gh", 40, 1400, 260, 120, "GitHub Actions<br>only main", fill="#f1f5f9",
      stroke="#334155", valign="middle", align="center", bold=False)
d.box("mail", 2300, 1410, 240, 100, "Operations mailbox", fill="#f1f5f9", stroke="#334155", valign="middle",
      align="center", bold=False)

# Icons
d.icon("users", 170, 490, "users", "user", "Users of the listed groups<br>(and anonymous Internet)")
d.icon("cdn", 520, 490, "cloudfront", "net", "cfd-useast2-<br>ctrlportal-org", lab="right")
d.icon("site", 900, 340, "s3", "storage", "bckt-...-ctrlportal-site-...<br>static site, private")
d.icon("pool", 1500, 340, "cognito", "sec", "cgnp-useast2-ctrlportal-org<br>federation only", lab="left")
d.icon("apigw", 900, 640, "api_gateway", "net", "apig-useast2-ctrlportal-org<br>JWT authorizer")
d.icon("fnCat", 1300, 670, "lambda", "compute", "fnc-...-catalog-org")
d.icon("fnExc", 1300, 900, "lambda", "compute", "fnc-...-exceptions-org")
d.icon("data", 1900, 670, "s3", "storage", "bckt-...-ctrlportal-data-...<br>catalog/ and exceptions/<br>(empty until stage 4)")
d.icon("table", 1900, 900, "dynamodb", "db", "Hook exceptions table")
d.icon("fnPub", 1300, 1160, "lambda", "compute", "fnc-...-publish-org (stage 4)<br>validates, then replaces")
d.icon("cflog", 520, 880, "cloudwatch_2", "mgmt", "CloudFront access log<br>and download alarm")
d.icon("acm", 520, 1010, "certificate_manager_3", "sec", "Site certificate<br>(with the own address)")
d.icon("idc", 2400, 340, "mxgraph.aws4.single_sign_on", "sec", "IAM Identity Center<br>and Identity Store", lab="above")
d.icon("key", 2640, 340, "key_management_service", "sec", "Instance key<br>(used by 8)")
d.icon("cfn", 520, 1460, "cloudformation", "mgmt", "CloudFormation (SAM)", lab="right")
d.icon("bdg", 940, 1460, "budgets_2", "mgmt", "Monthly budget", lab="right")
d.icon("cw", 1400, 1460, "cloudwatch_2", "mgmt", "Logs 90 days, alarms", lab="below")
d.icon("sns", 1900, 1460, "sns", "integ", "sns-...-alerts-org", lab="below")

# Arrows
d.edge("users", "cdn", (1, 0.5), (0, 0.5), num="auto")
d.edge("cdn", "site", (0.5, 0), (0, 0.5), [(520, 340)], num="auto", lp=0.3)
d.edge("users", "pool", (0.5, 0), (0.5, 0), [(170, 195), (1500, 195)], num="auto")
d.edge("pool", "idc", (1, 0.5), (0, 0.5), num="auto", kind="trust")
d.edge("cdn", "apigw", (0.5, 1), (0, 0.5), [(520, 640)], num="auto", lp=0.3)
d.edge("apigw", "pool", (0.5, 0), (0.5, 1), [(900, 510), (1500, 510)], num="auto", kind="trust")
d.edge("apigw", "api", (1, 0.5), (0, round((640 - 590) / 420, 4)), num="auto")
d.edge("api", "idc", (0.5, 0), (0.5, 1), [(1300, 555), (2400, 555)], num="auto")
d.edge("fnCat", "data", (1, 0.5), (0, 0.5), num="auto", lp=-0.2)
d.edge("fnExc", "data", (1, 0.25), (0, 0.75), [(1640, 880.5), (1640, 689.5)], num="auto")
d.edge("fnExc", "table", (1, 0.5), (0, 0.5), num="auto", lp=-0.2)
d.edge("pub", "fnPub", (1, 0.5), (0, 0.5), num="auto", lp=0.1)
d.edge("fnPub", "data", (1, 0.5), (1, 0.5), [(2110, 1160), (2110, 670)], num="auto")
d.edge("cdn", "cflog", (0, 0.75), (0, 0.5), [(430, 509.5), (430, 880)], num="auto")
d.edge("cw", "sns", (1, 0.5), (0, 0.5), num="auto", kind="alert")
d.edge("sns", "mail", (1, 0.5), (0, 0.5), num="auto", kind="alert")
d.edge("gh", "cfn", (1, 0.5), (0, 0.5), num="auto", kind="control")

bottom = d.legend(40, 1620, W - 80, [
    (None, "Site and login"),
    ((1, 2), "The browser loads the static site from CloudFront. Only the distribution reads the site bucket."),
    ((3, 4), "The user signs in: Cognito sends the login to Identity Center with SAML and issues short tokens."),
    (None, "Data requests"),
    (5, "Calls to /api/* go through the same distribution, without cache, with the token."),
    (6, "The API checks the token against the user pool (trust, not a call for each request)."),
    (7, "Each route has its own function and role: catalog and exceptions."),
    (8, "Both functions read the status and the groups of the user, live, before they return any data."),
    (9, "The catalog function reads only catalog/."),
    ((10, 11), "The exceptions function reads only exceptions/ and the table of the hooks repository."),
    (None, "Publication (stage 4)"),
    ((12, 13), "A publisher declares what it sends, catalog or exceptions. The function validates it and replaces the previous one."),
    (None, "Operation"),
    (14, "CloudFront delivers its access log and metrics (AWS only offers this in us-east-1). Its alarm has its own topic there."),
    ((15, 16), "Alarms on failures, data sources and number of requests send an email."),
    (17, "GitHub Actions deploys with OIDC and without stored keys."),
], notes=[
    "Stages 1 to 3 use sample data packaged with the functions: the functions have no access to the data bucket or the table, and there is no publication.",
    "Trust boundaries: Internet to CloudFront, Cognito and API; account to management account; publishers and GitHub "
    "to the account; table owned by another repository.",
    "The SAML application of Identity Center is created by hand in its console: AWS offers no other way.",
    "No VPC. The DNS records belong to the DNS repository.",
])
d.h = bottom + 40
d.write(args[0] if args else "docs", "architect_components", png="--png" in sys.argv)
