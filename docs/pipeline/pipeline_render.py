"""Render the end-to-end data pipeline to docs/pipeline/data_pipeline.png.

Kigali Smart Airport - Runway Slot Scheduling and Conflict Prevention System
INEZA Lisa Gabrielle - 28527 - INSY 8311 (AUCA)

Snake layout: stages 1-4 left to right on the top row, then stages 5-8 right to left
on the bottom row.   Run:  python3 docs/pipeline/pipeline_render.py
"""
import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data_pipeline.png")

STAGES = [
    ("Data source", "#1f4e79",
     ["nycflights13 · licence CC0 1.0", "336,776 flights (+ planes,", "airlines, airports) in data/raw/"]),
    ("Quality check & design", "#2e6b9e",
     ["issues counted in dataset card", "UNF → 1NF → 2NF → 3NF", "ERD + data dictionary"]),
    ("Database", "#3a7d44",
     ["PDB ineza_28527_runway_db", "schema owner ineza_admin", "runway_data / _idx / _temp"]),
    ("Cleaning & loading", "#4f8a3a",
     ["external tables → STG_ staging", "23 counted cleaning steps → 14 3NF", "tables · 2,206 JFK flights 1–7 Jul 2013"]),
    ("Business logic", "#9c4a00",
     ["pkg_runway_mgmt: 5 functions,", "4 procedures · cursor + BULK", "COLLECT batch · window analytics"]),
    ("Rules, security & auditing", "#b03a2e",
     ["weekday/holiday DML triggers", "(compound) · DML_AUDIT_LOG", "slot rules · roles · bind vars"]),
    ("Innovation", "#6a3d9a",
     ["Streamlit app", "via python-oracledb", "calling the PL/SQL package"]),
    ("Final results", "#4d4d4d",
     ["live runway timeline", "conflict alerts · KPIs", "audit dashboard"]),
]

BW, BH = 5.0, 3.0        # box size (inches)
GAP = 1.3
X0 = 0.75
ROW_Y = {0: 5.4, 1: 0.6}  # bottom of the box per row

fig = plt.figure(figsize=(26, 10.0), dpi=100)
ax = fig.add_axes([0, 0, 1, 1])
ax.set_xlim(0, 26)
ax.set_ylim(0, 10.0)
ax.set_aspect("equal")
ax.axis("off")

ax.text(0.75, 9.45, "Kigali Smart Airport — Runway Slot Scheduling: data pipeline", fontsize=22,
        weight="bold", va="center")
ax.text(0.75, 8.95, "INEZA Lisa Gabrielle · 28527 · INSY 8311 (AUCA) · from raw open data to a live, "
        "audited runway scheduling app", fontsize=13, color="#444", va="center")


def place(i):
    row = 0 if i < 4 else 1
    k = i if row == 0 else 7 - i       # bottom row runs right to left
    return X0 + k * (BW + GAP), ROW_Y[row]


for i, (title, colr, lines) in enumerate(STAGES):
    x, y = place(i)
    ax.add_patch(FancyBboxPatch((x, y), BW, BH, boxstyle="round,pad=0,rounding_size=0.15",
                                fc="white", ec=colr, lw=2.4, zorder=2))
    ax.add_patch(FancyBboxPatch((x, y + BH - 0.75), BW, 0.75, boxstyle="round,pad=0,rounding_size=0.15",
                                fc=colr, ec=colr, lw=2.4, zorder=3))
    ax.text(x + 0.22, y + BH - 0.375, f"{i + 1}", color="white", fontsize=19, weight="bold",
            va="center", zorder=4)
    ax.text(x + 0.62, y + BH - 0.375, title, color="white", fontsize=14.5, weight="bold",
            va="center", zorder=4)
    for j, s in enumerate(lines):
        ax.text(x + BW / 2, y + BH - 1.25 - j * 0.55, s, ha="center", va="center", fontsize=13.5,
                color="#222", zorder=4)

ARROW = dict(arrowstyle="-|>,head_length=0.9,head_width=0.5", lw=3, color="#555", zorder=1, mutation_scale=22)
for i in range(7):
    (x1, y1), (x2, y2) = place(i), place(i + 1)
    if i == 3:   # turn down from stage 4 to stage 5
        a = FancyArrowPatch((x1 + BW / 2, y1 - 0.05), (x2 + BW / 2, y2 + BH + 0.05), **ARROW)
    elif i < 3:
        a = FancyArrowPatch((x1 + BW + 0.05, y1 + BH / 2), (x2 - 0.05, y2 + BH / 2), **ARROW)
    else:
        a = FancyArrowPatch((x1 - 0.05, y1 + BH / 2), (x2 + BW + 0.05, y2 + BH / 2), **ARROW)
    ax.add_patch(a)

fig.savefig(OUT, dpi=100, facecolor="white")
print("wrote", OUT)
