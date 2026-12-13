"""Render the ERD of the 14 3NF tables to docs/design/erd.png.

Kigali Smart Airport - Runway Slot Scheduling and Conflict Prevention System
INEZA Lisa Gabrielle - 28527 - INSY 8311 (AUCA)

Columns, data types, NOT NULL, PK/FK/UNIQUE/CHECK tags and FK delete rules are read
from database/ddl/01_create_tables.sql and 02_constraints.sql, so the picture always
matches the DDL. Only the layout (box positions and line routes) is hand-made.

Run:  python3 docs/design/erd_render.py
"""
import os
import re

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Circle, FancyBboxPatch, Rectangle

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
DDL = os.path.join(ROOT, "database", "ddl")
OUT = os.path.join(HERE, "erd.png")

# ---------------------------------------------------------------- parse DDL
create_sql = open(os.path.join(DDL, "01_create_tables.sql")).read()
cons_sql = open(os.path.join(DDL, "02_constraints.sql")).read()
idx_sql = open(os.path.join(DDL, "03_indexes.sql")).read()

TYPE_RE = r"(NUMBER\(\d+(?:,\d+)?\)|VARCHAR2\(\d+\)|CHAR\(\d+\)|DATE|TIMESTAMP)"
tables = {}  # name -> list of dict(name, type, nn, tags:set)
for m in re.finditer(r"CREATE TABLE (\w+) \((.*?)\n\) TABLESPACE", create_sql, re.S):
    tname, body = m.group(1).upper(), m.group(2)
    cols = []
    for line in body.splitlines():
        cm = re.match(r"\s+(\w+)\s+" + TYPE_RE + r"(.*)", line)
        if not cm or cm.group(1).upper() == "CONSTRAINT":
            continue
        cols.append(dict(name=cm.group(1), type=cm.group(2),
                         nn="NOT NULL" in cm.group(3), tags=set()))
    pk = re.search(r"PRIMARY KEY \((\w+)\)", body).group(1)
    for c in cols:
        if c["name"] == pk:
            c["tags"].add("PK")
    tables[tname] = cols


def col(t, name):
    return next(c for c in tables[t] if c["name"] == name)


for m in re.finditer(r"ALTER TABLE (\w+)\s+ADD CONSTRAINT \w+\s+UNIQUE \(([^)]*)\)", cons_sql):
    for cname in m.group(2).split(","):
        col(m.group(1).upper(), cname.strip())["tags"].add("UQ")
for m in re.finditer(r"CREATE UNIQUE INDEX \w+\s+ON (\w+) \(UPPER\((\w+)\)\)", idx_sql):
    col(m.group(1).upper(), m.group(2))["tags"].add("UQ")  # unique function-based index
for m in re.finditer(r"ALTER TABLE (\w+)\s+ADD CONSTRAINT \w+\s+CHECK \((.*?)\);", cons_sql, re.S):
    t, expr = m.group(1).upper(), m.group(2)
    for c in tables[t]:
        if re.search(r"\b" + c["name"] + r"\b", expr):
            c["tags"].add("CK")

fks = {}  # constraint name -> dict
for m in re.finditer(r"ALTER TABLE (\w+) ADD CONSTRAINT (\w+)\s+FOREIGN KEY \((\w+)\) "
                     r"REFERENCES (\w+) \((\w+)\)( ON DELETE (CASCADE|SET NULL))?;", cons_sql):
    child, name, ccol, parent = m.group(1).upper(), m.group(2), m.group(3), m.group(4).upper()
    rule = m.group(7) or "NO ACTION"
    col(child, ccol)["tags"].add("FK")
    fks[name] = dict(child=child, parent=parent, col=ccol, rule=rule,
                     optional=not col(child, ccol)["nn"])
assert len(tables) == 14, len(tables)
assert len(fks) == 18, len(fks)
# single-column UNIQUE FK -> child side is 0..1 (runway_slots.request_id)
single_uq = {(m.group(1).upper(), m.group(2)) for m in
             re.finditer(r"ALTER TABLE (\w+)\s+ADD CONSTRAINT \w+\s+UNIQUE \((\w+)\)", cons_sql)}
for fk in fks.values():
    fk["child_one"] = (fk["child"], fk["col"]) in single_uq

# ---------------------------------------------------------------- layout
W = 3.6            # box width (inches == data units)
RH = 0.25          # row height
HH = 0.44          # header height
X = {1: 0.6, 2: 5.9, 3: 11.2, 4: 16.5, 5: 21.8}

REF, OPS, AUD = "#1f4e79", "#9c4a00", "#4d4d4d"
pos = {  # table -> (column, top y, header colour)
    "AIRLINES": (1, 15.4, REF), "MANUFACTURERS": (1, 11.8, REF), "AIRPORTS": (1, 4.4, REF),
    "SYSTEM_USERS": (2, 15.4, REF), "AIRCRAFT_TYPES": (2, 12.2, REF),
    "GATES": (2, 5.2, REF), "RUNWAYS": (2, 2.4, REF),
    "AIRCRAFT": (3, 11.8, REF), "FLIGHT_SCHEDULES": (3, 9.1, OPS), "GATE_ASSIGNMENTS": (3, 4.0, OPS),
    "SLOT_REQUESTS": (4, 9.1, OPS), "WAKE_SEPARATION_RULES": (4, 4.6, AUD),
    "RUNWAY_SLOTS": (5, 8.7, OPS), "SLOT_AUDIT_LOGS": (5, 5.2, AUD),
}


def box(t):
    c, top, _ = pos[t]
    h = HH + RH * len(tables[t]) + 0.1
    return X[c], top - h, W, h  # x, y(bottom), w, h


# FK routes: list of points from PARENT edge to CHILD edge; label = (segment, fraction)
routes = {
    "fk_aircraft_types_manufacturers": ([(4.2, 11.3), (5.9, 11.3)], (0, .5)),
    "fk_aircraft_aircraft_types": ([(9.5, 10.9), (11.2, 10.9)], (0, .5)),
    "fk_system_users_airlines": ([(4.2, 14.6), (5.9, 14.6)], (0, .5)),
    "fk_flight_schedules_airlines": ([(0.6, 14.2), (0.3, 14.2), (0.3, 7.4), (11.2, 7.4)], (2, .62)),
    "fk_flight_schedules_aircraft": ([(13.0, 10.28 - 0.0), (13.0, 9.1)], (0, .5)),
    "fk_flight_schedules_origin": ([(3.0, 4.4), (3.0, 6.3), (11.2, 6.3)], (1, .58)),
    "fk_flight_schedules_dest": ([(3.7, 4.4), (3.7, 5.8), (11.2, 5.8)], (1, .58)),
    "fk_runways_airports": ([(4.2, 2.0), (5.9, 2.0)], (0, .5)),
    "fk_gates_airports": ([(4.2, 3.8), (5.9, 3.8)], (0, .5)),
    "fk_slot_requests_flight_schedules": ([(14.8, 8.5), (16.5, 8.5)], (0, .74)),
    "fk_slot_requests_runways": ([(9.5, 1.3), (16.0, 1.3), (16.0, 6.8), (16.5, 6.8)], (0, .62)),
    "fk_slot_requests_system_users": ([(9.5, 14.5), (18.3, 14.5), (18.3, 9.1)], (0, .74)),
    "fk_runway_slots_slot_requests": ([(20.1, 7.8), (21.8, 7.8)], (0, .5)),
    "fk_runway_slots_runways": ([(9.5, 0.9), (21.2, 0.9), (21.2, 6.6), (21.8, 6.6)], (0, .78)),
    "fk_runway_slots_system_users": ([(9.5, 15.0), (23.6, 15.0), (23.6, 8.7)], (0, .78)),
    "fk_gate_assignments_flight_schedules": ([(13.0, 5.08), (13.0, 4.0)], (0, .5)),
    "fk_gate_assignments_gates": ([(9.5, 3.6), (11.2, 3.6)], (0, .5)),
    "fk_gate_assignments_system_users": ([(9.5, 14.0), (15.3, 14.0), (15.3, 2.9), (14.8, 2.9)], (0, .52)),
}
VERB = {
    "fk_aircraft_types_manufacturers": "makes", "fk_aircraft_aircraft_types": "classifies",
    "fk_system_users_airlines": "employs", "fk_flight_schedules_airlines": "operates",
    "fk_flight_schedules_aircraft": "flies", "fk_flight_schedules_origin": "origin of",
    "fk_flight_schedules_dest": "destination of", "fk_runways_airports": "has",
    "fk_gates_airports": "has", "fk_slot_requests_flight_schedules": "needs",
    "fk_slot_requests_runways": "preferred runway", "fk_slot_requests_system_users": "requests",
    "fk_runway_slots_slot_requests": "granted as", "fk_runway_slots_runways": "allocated on",
    "fk_runway_slots_system_users": "approves", "fk_gate_assignments_flight_schedules": "parks at",
    "fk_gate_assignments_gates": "booked", "fk_gate_assignments_system_users": "assigns",
}
RULE_COL = {"CASCADE": "#b00020", "SET NULL": "#1565c0", "NO ACTION": "#333333"}
assert set(routes) == set(fks)

# ---------------------------------------------------------------- draw
fig = plt.figure(figsize=(26, 17), dpi=100)
ax = fig.add_axes([0, 0, 1, 1])
ax.set_xlim(0, 26)
ax.set_ylim(0, 17)
ax.set_aspect("equal")
ax.axis("off")

ax.text(0.3, 16.55, "Kigali Smart Airport — Runway Slot Scheduling: Entity-Relationship Diagram (14 tables, 3NF)",
        fontsize=20, weight="bold", va="center")
ax.text(0.3, 16.05, "INEZA Lisa Gabrielle · 28527 · INSY 8311 (AUCA) · PDB ineza_28527_runway_db · schema ineza_admin"
        " · generated from database/ddl/01_create_tables.sql + 02_constraints.sql",
        fontsize=11.5, color="#444", va="center")

MONO = dict(family="DejaVu Sans Mono")
for t in tables:
    x, y, w, h = box(t)
    colr = pos[t][2]
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.06",
                                fc="white", ec=colr, lw=1.6, zorder=3))
    ax.add_patch(Rectangle((x, y + h - HH), w, HH, fc=colr, ec=colr, lw=1.6, zorder=4))
    ax.text(x + w / 2, y + h - HH / 2, t, color="white", ha="center", va="center",
            fontsize=11.5, weight="bold", zorder=5)
    for i, c in enumerate(tables[t]):
        ry = y + h - HH - RH * (i + 0.5) - 0.03
        if i % 2:
            ax.add_patch(Rectangle((x + 0.02, ry - RH / 2), w - 0.04, RH, fc="#f2f4f7", ec="none", zorder=3.5))
        tags = " ".join(k for k in ("PK", "FK", "UQ", "CK") if k in c["tags"])
        ax.text(x + 0.08, ry, tags, fontsize=8.6, color=colr, weight="bold", va="center", zorder=5, **MONO)
        ax.text(x + 0.98, ry, c["name"], fontsize=9.4, va="center", zorder=5,
                weight="bold" if "PK" in c["tags"] else "normal",
                style="normal" if c["nn"] else "italic",
                color="#111" if c["nn"] else "#555", **MONO)
        ax.text(x + w - 0.08, ry, c["type"], fontsize=8.6, va="center", ha="right",
                color="#555", zorder=5, **MONO)

S = 0.17  # glyph half-size


def unit(a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = (dx * dx + dy * dy) ** 0.5
    return dx / n, dy / n


def bar(p, d, off, c):
    px, py = p[0] + d[0] * off, p[1] + d[1] * off
    ax.plot([px - d[1] * S, px + d[1] * S], [py + d[0] * S, py - d[0] * S], color=c, lw=1.6, zorder=2.5)


def ring(p, d, off, c):
    ax.add_patch(Circle((p[0] + d[0] * off, p[1] + d[1] * off), 0.075, fc="white", ec=c, lw=1.5, zorder=2.6))


def crow(p, d, c):
    tip = (p[0] + d[0] * 0.3, p[1] + d[1] * 0.3)
    for s in (-1, 0, 1):
        ax.plot([tip[0], p[0] - d[1] * S * s], [tip[1], p[1] + d[0] * S * s], color=c, lw=1.6, zorder=2.5)


for name, fk in fks.items():
    pts, (seg, frac) = routes[name]
    c = RULE_COL[fk["rule"]]
    xs, ys = zip(*pts)
    ax.plot(xs, ys, color=c, lw=1.6, zorder=2, solid_joinstyle="miter",
            ls=(0, (5, 3)) if fk["optional"] else "-")
    # parent end: || (mandatory FK) or |o (nullable FK)
    d0 = unit(pts[0], pts[1])
    bar(pts[0], d0, 0.14, c)
    if fk["optional"]:
        ring(pts[0], d0, 0.34, c)
    else:
        bar(pts[0], d0, 0.26, c)
    # child end: o< (0..many) or o| (0..1 when the FK column is UNIQUE)
    d1 = unit(pts[-1], pts[-2])
    if fk["child_one"]:
        bar(pts[-1], d1, 0.14, c)
    else:
        crow(pts[-1], d1, c)
    ring(pts[-1], d1, 0.42, c)
    # label
    a, b = pts[seg], pts[seg + 1]
    lx, ly = a[0] + (b[0] - a[0]) * frac, a[1] + (b[1] - a[1]) * frac
    short = (b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2 < 2.0 ** 2
    if short and a[1] == b[1]:            # short horizontal: two lines above/below
        ax.text(lx, ly + 0.2, VERB[name], ha="center", va="center", fontsize=8.6, color=c, zorder=6)
        ax.text(lx, ly - 0.2, fk["rule"], ha="center", va="center", fontsize=8.6, color=c,
                weight="bold", zorder=6)
    elif short:                            # short vertical: beside the line
        ax.text(lx + 0.12, ly, f"{VERB[name]}\n{fk['rule']}", ha="left", va="center",
                fontsize=8.6, color=c, weight="bold", zorder=6, linespacing=1.1)
    else:
        ax.text(lx, ly, f"{VERB[name]} · {fk['rule']}", ha="center", va="center", fontsize=8.8,
                color=c, weight="bold", zorder=6,
                bbox=dict(boxstyle="round,pad=0.18", fc="white", ec=c, lw=0.8))

# gap in gate_assignments.assigned_by where it passes under flight -> slot_requests
ax.add_patch(Rectangle((15.3 - 0.08, 8.5 - 0.16), 0.16, 0.32, fc="white", ec="none", zorder=2.05))
ax.plot([14.8, 16.5], [8.5, 8.5], color=RULE_COL["CASCADE"], lw=1.6, zorder=2.1)

# ---------------------------------------------------------------- legend
lx, ly = 18.8, 13.9
ax.add_patch(FancyBboxPatch((lx, ly - 4.25), 4.45, 4.25, boxstyle="round,pad=0,rounding_size=0.08",
                            fc="#fbfbfb", ec="#999", lw=1, zorder=1))
L = [("Legend", dict(weight="bold", fontsize=12)),
     ("PK primary key (identity)   FK foreign key", {}),
     ("UQ unique   CK check constraint", {}),
     ("bold = PK · italic grey = nullable column", {}),
     ("Line colour / label = ON DELETE rule:", {}), ]
for i, (s, kw) in enumerate(L):
    ax.text(lx + 0.15, ly - 0.3 - i * 0.33, s, fontsize=kw.get("fontsize", 9.6),
            weight=kw.get("weight", "normal"), va="center", zorder=2)
for i, (r, c) in enumerate(RULE_COL.items()):
    yy = ly - 2.0 - i * 0.3
    ax.plot([lx + 0.25, lx + 0.95], [yy, yy], color=c, lw=2, zorder=2)
    ax.text(lx + 1.1, yy, r, color=c, weight="bold", fontsize=9.6, va="center", zorder=2)
ax.text(lx + 0.15, ly - 3.05, "Dashed line = optional FK (nullable)", fontsize=9.6, va="center", zorder=2)
# glyph samples
gy = ly - 3.55
for gx, kind, txt in ((lx + 0.25, "one", "exactly one"), (lx + 2.3, "zone", "zero or one")):
    ax.plot([gx, gx + 0.6], [gy, gy], color="#333", lw=1.6, zorder=2)
    bar((gx, gy), (1, 0), 0.14, "#333")
    (bar if kind == "one" else ring)((gx, gy), (1, 0), 0.26 if kind == "one" else 0.34, "#333")
    ax.text(gx + 0.7, gy, txt, fontsize=9.4, va="center", zorder=2)
gy -= 0.42
ax.plot([lx + 0.25, lx + 0.85], [gy, gy], color="#333", lw=1.6, zorder=2)
crow((lx + 0.85, gy), (-1, 0), "#333")
ring((lx + 0.85, gy), (-1, 0), 0.42, "#333")
ax.text(lx + 0.95, gy, "zero or many", fontsize=9.4, va="center", zorder=2)

# notes under the stand-alone tables
ax.text(16.5, 2.75, "lookup by (leader, follower) wake\ncategory — no FK", fontsize=9, color=AUD,
        va="top", style="italic")
ax.text(21.8, 2.15, "no FK on purpose: audit history\nmust survive deletes", fontsize=9, color=AUD,
        va="top", style="italic")

fig.savefig(OUT, dpi=100, facecolor="white")
print("wrote", OUT)
