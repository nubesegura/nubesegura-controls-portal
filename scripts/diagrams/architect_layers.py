"""Layers diagram of the controls portal (draft).

Needs drawio_lib.py, the diagram library of the organization, in PYTHONPATH.
Usage: python scripts/diagrams/architect_layers.py docs [--png]
Writes architect_layers.drawio and, with --png, the PNG (needs Chrome, Edge or Chromium and network access).
"""

import sys

from drawio_lib import GREY, Diagram

args = [a for a in sys.argv[1:] if not a.startswith("--")]
W = 2500
d = Diagram("controls portal layers", W, 1600, cloud="aws")
d.title_bar("Controls portal - layered view (one environment)", draft="spec 001")

LANES = [("Clients", "user"), ("Edge, API and identity", "net"), ("Compute", "compute"), ("Data", "db"),
         ("Platform", "mgmt")]
TOP, LANE_H, GAP, BW, BH = 110, 180, 20, 400, 100
COL = {"A": 380, "B": 920, "C": 1460, "D": 2000}
WIDE = COL["C"] + BW - COL["A"]
BUCKET = COL["C"] + BW - COL["B"]


def lane_y(i):
    return TOP + i * (LANE_H + GAP)


def mid(i):
    return lane_y(i) + LANE_H / 2


def gap(i):
    """Corridor above lane i."""
    return lane_y(i) - GAP / 2


def at(col, start, width, f=0.5):
    """Fraction of a wide box that matches a point of a column."""
    return round((COL[col] + BW * f - COL[start]) / width, 4)


stroke = [d.lane(f"lane{i}", lane_y(i), LANE_H, name, tint) for i, (name, tint) in enumerate(LANES)]


def node(cid, lane, col, title, role, w=BW, **kw):
    d.node(cid, COL[col], lane_y(lane) + (LANE_H - BH) / 2, w, BH, title, role,
           stroke=kw.pop("stroke", stroke[lane]), **kw)


node("browser", 0, "A", "Browser", "Flutter web site; tokens and data only in memory", w=WIDE)
node("pub", 0, "D", "Publishers (stage 4)", "workflows of hooks and Checkov", stroke=GREY, dashed=True)
node("cdn", 1, "A", "CloudFront and site bucket", "HTTPS, private bucket, no control data")
node("apigw", 1, "B", "HTTP API", "token check and request limit")
node("pool", 1, "C", "Cognito user pool", "SAML federation, tokens of 5 minutes")
node("idc", 1, "D", "IAM Identity Center", "users, groups and Identity Store", stroke=GREY, dashed=True)
node("fnExc", 2, "B", "Exceptions function", "only SecOps")
node("fnCat", 2, "C", "Catalog function", "every listed group")
node("fnPub", 2, "D", "Publication function (stage 4)", "validates, then replaces")
node("table", 3, "A", "Hook exceptions table", "DynamoDB, owned by the hooks repository", stroke=GREY, dashed=True)
node("data", 3, "B", "Data bucket (empty until stage 4)", "exceptions/ and catalog/, separate readers", w=BUCKET)
node("cfn", 4, "A", "GitHub Actions and SAM", "OIDC, only main, two stacks")
node("cw", 4, "B", "CloudWatch", "logs 90 days, alarms")
node("sns", 4, "C", "Alert topic", "email to operations")
node("bdg", 4, "D", "Budget", "monthly cost, two notices")

UP = -0.5
d.edge("browser", "cdn", (at("A", "A", WIDE), 1), (0.5, 0), num="auto", lp=UP)
d.edge("browser", "pool", (at("C", "A", WIDE), 1), (0.5, 0), num="auto", lp=UP)
d.edge("pool", "idc", (1, 0.5), (0, 0.5), num="auto", kind="trust")
d.edge("cdn", "apigw", (1, 0.5), (0, 0.5), num="auto")
d.edge("apigw", "pool", (1, 0.5), (0, 0.5), num="auto", kind="trust")
d.edge("apigw", "fnExc", (0.5, 1), (0.5, 0), num="auto", lp=UP)
d.edge("apigw", "fnCat", (0.75, 1), (0.5, 0), [(COL["B"] + BW * 0.75, gap(2)), (COL["C"] + BW / 2, gap(2))],
       num="auto")
d.edge("fnCat", "idc", (0.75, 0), (0.5, 1), [(COL["C"] + BW * 0.75, gap(2)), (COL["D"] + BW / 2, gap(2))],
       num="auto")
d.edge("fnExc", "table", (0, 0.5), (0.5, 0), [(COL["A"] + BW / 2, mid(2))], num="auto")
d.edge("fnExc", "data", (0.5, 1), (at("B", "B", BUCKET), 0), num="auto", lp=UP)
d.edge("fnCat", "data", (0.5, 1), (at("C", "B", BUCKET), 0), num="auto", lp=UP)
d.edge("pub", "fnPub", (1, 0.5), (1, 0.5), [(2435, mid(0)), (2435, mid(2))], num="auto")
d.edge("fnPub", "data", (0.5, 1), (at("C", "B", BUCKET, 0.85), 0),
       [(COL["D"] + BW / 2, gap(3)), (COL["C"] + BW * 0.85, gap(3))], num="auto")
d.edge("cw", "sns", (1, 0.5), (0, 0.5), num="auto", kind="alert")

bottom = d.legend(40, lane_y(len(LANES)) + 10, W - 80, [
    (1, "The browser loads the static site."),
    ((2, 3), "The user signs in through Cognito with the Identity Center user (SAML)."),
    (4, "Data requests use the same address, under /api/, without cache."),
    (5, "The API checks the token against the user pool."),
    ((6, 7), "Each route goes to its own function, with its own role."),
    (8, "Both functions, catalog and exceptions, read the live groups of the user before they answer."),
    (9, "The exceptions function reads the hook exceptions live."),
    ((10, 11), "Each function reads only its own prefix of the bucket."),
    ((12, 13), "The publishers send a catalog or exceptions, and say which; the document replaces the previous one only when it is valid."),
    (14, "The alarms send an email."),
], notes=[
    "In stages 1 to 3 the functions use sample data packaged with them, and have no access to real data.",
    "Grey dashed boxes belong to other repositories or accounts.",
], title="Flow legend and notes")
d.h = bottom + 40
d.write(args[0] if args else "docs", "architect_layers", png="--png" in sys.argv)
