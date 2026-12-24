"""Layers diagram of the controls portal.

Needs drawio_lib.py, the diagram library of the organization, in PYTHONPATH.
Usage: python scripts/diagrams/architect_layers.py docs [--png]
"""

import sys

from drawio_lib import GREY, Diagram

args = [a for a in sys.argv[1:] if not a.startswith("--")]
W = 2500
d = Diagram("controls portal layers", W, 1900, cloud="aws")
d.title_bar("Controls portal - layered view (one environment)")

LANES = [("Clients", "user"), ("Edge, API and identity", "net"), ("Compute", "compute"), ("Data", "db"),
         ("Operation", "mgmt"), ("Deployment and names", "mgmt")]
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


def node(cid, lane, col, title, role, w=BW, later=False, other=False):
    d.node(cid, COL[col], lane_y(lane) + (LANE_H - BH) / 2, w, BH, title, role,
           stroke=GREY if later or other else stroke[lane], dashed=later or other)


node("browser", 0, "A", "Browser", "static web site; signs in and calls the API", w=WIDE)
node("pub", 0, "D", "Publishers (not active yet)", "hooks and Checkov repositories", later=True)
node("cdn", 1, "A", "CloudFront and site bucket", "own address, turned on in stages")
node("apigw", 1, "B", "HTTP API", "JWT authorizer and request limit")
node("pool", 1, "C", "Cognito user pool", "SAML federation, short tokens")
node("idc", 1, "D", "IAM Identity Center", "SAML and Identity Store: the groups", other=True)
node("fnExc", 2, "B", "Exceptions function", "only SecOps")
node("fnCat", 2, "C", "Catalog function", "every listed group")
node("fnPub", 2, "D", "Publication function (not active yet)", "created only with real data", later=True)
node("table", 3, "A", "Hook exceptions table", "owned by the hooks repository", other=True)
node("data", 3, "B", "Data bucket", "catalog/ and exceptions/; real data is not active yet", w=BUCKET)
node("cw", 4, "A", "Alarms and logs, us-east-2", "API, data sources, certificate; budget")
node("sns", 4, "B", "Alert topic, us-east-2", "email to operations")
node("edge", 4, "C", "Edge stack, us-east-1", "access log; downloads and certificate alarms")
node("snsE", 4, "D", "Alert topic, us-east-1", "email to operations")
node("deploy", 5, "A", "GitHub Actions: deploy", "on merge to main: prepares change sets")
node("apply", 5, "B", "GitHub Actions: apply", "started by hand: executes, publishes site")
node("acm", 5, "C", "Certificates (ACM)", "site in us-east-1, API in us-east-2")
node("dns", 5, "D", "DNS records", "owned by nubesegura-aws-dns", other=True)

UP = -0.5


def later(src, dst, a, b, pts=(), lp=0.0):
    d.edge(src, dst, a, b, pts, num="auto", color=GREY, lp=lp)


d.edge("browser", "cdn", (at("A", "A", WIDE), 1), (0.5, 0), num="auto", lp=UP)
d.edge("browser", "pool", (at("C", "A", WIDE), 1), (0.5, 0), num="auto", lp=UP)
d.edge("pool", "idc", (1, 0.5), (0, 0.5), num="auto", kind="trust")
d.edge("cdn", "apigw", (1, 0.5), (0, 0.5), num="auto")
d.edge("apigw", "pool", (1, 0.5), (0, 0.5), num="auto", kind="trust")
d.edge("apigw", "fnExc", (0.5, 1), (0.5, 0), num="auto", lp=UP)
d.edge("apigw", "fnCat", (0.75, 1), (0.5, 0), [(COL["B"] + BW * 0.75, gap(2)), (COL["C"] + BW / 2, gap(2))],
       num="auto")
d.edge("fnCat", "idc", (0.75, 0), (0.5, 1), [(COL["C"] + BW * 0.75, gap(2)), (COL["D"] + BW / 2, gap(2))],
       num="auto", lp=0.3)
later("fnExc", "table", (0, 0.5), (0.5, 0), [(COL["A"] + BW / 2, mid(2))])
later("fnExc", "data", (0.5, 1), (at("B", "B", BUCKET), 0), lp=UP)
later("fnCat", "data", (0.5, 1), (at("C", "B", BUCKET), 0), lp=UP)
later("pub", "fnPub", (1, 0.5), (1, 0.5), [(2435, mid(0)), (2435, mid(2))])
later("fnPub", "data", (0.5, 1), (at("C", "B", BUCKET, 0.85), 0),
      [(COL["D"] + BW / 2, gap(3)), (COL["C"] + BW * 0.85, gap(3))])
d.edge("cw", "sns", (1, 0.5), (0, 0.5), num="auto", kind="alert")
d.edge("edge", "snsE", (1, 0.5), (0, 0.5), num="auto", kind="alert")
d.edge("deploy", "apply", (1, 0.5), (0, 0.5), num="auto", kind="control")

bottom = d.legend(40, lane_y(len(LANES)) + 10, W - 80, [
    (1, "The browser loads the static site."),
    ((2, 3), "The person signs in through Cognito with the IAM Identity Center user (SAML)."),
    (4, "Data requests use the same address, under /api/, without cache."),
    (5, "The API checks the token against the user pool."),
    ((6, 7), "Each route goes to its own function, with its own role."),
    (8, "Both functions, catalog and exceptions, read the live groups from the Identity Store before they answer."),
    ((9, 10, 11), "With real data each function reads only its prefix; exceptions also reads the hooks table."),
    ((12, 13), "With real data a publisher sends a document; it replaces the previous one only when it is valid."),
    ((14, 15), "In each Region the alarms send an email through the topic of that Region."),
    (16, "deploy prepares the change sets and executes none; apply executes the ones of that plan."),
], notes=[
    "The current mode is sample data, packaged with the functions: no access to real data, and no publication.",
    "The own address is turned on in stages: prepare, both, own.",
    "Icons, names and single resources are in the components diagram. Roles and encryption are not drawn.",
    "Solid: synchronous call. Dashed navy: trust. Red: alerts. Orange dashed: deployment. Grey arrows: only with real "
    "data. Grey dashed box: other repository or account, or not active yet.",
], title="Flow legend and notes", semantics=False)
d.h = bottom + 40
d.write(args[0] if args else "docs", "architect_layers", png="--png" in sys.argv)
