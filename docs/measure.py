"""Measure the tables in docs/stations for the comparison. Run by `just docs`."""

import json
import os
import re
import shlex
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).parent.parent
STATIONS = ROOT / "docs/stations"
OUT = ROOT / "tests/out"
TYPST = shlex.split(os.environ.get("TYPST", "typst"))
sys.path.insert(0, str(ROOT / "tests"))

from measure import TEX_POINTS, measure


def summarise(page: dict) -> dict:
    baseline = {text: y for text, _, y in page["words"]}
    *_, midrule, bottom = [rule[2] for rule in page["rules"]]
    return {
        "height": bottom,
        "row": baseline["Odense"] - baseline["Aarhus"],
        "above-midrule": midrule - baseline["Station"],
        "below-midrule": baseline["Aarhus"] - midrule,
        "mean": baseline["Mean"] - baseline["Skagen"],
    }


def compile_typst(name: str, suffix: str, *options: str) -> Path:
    source = (
        "#set page(width: 14cm, height: 9cm, margin: 5mm)\n"
        '#set text(font: "New Computer Modern", size: 10pt)\n'
        f'#include "/docs/stations/{name}.typ"\n'
    )
    target = OUT / f"station-{name}.{suffix}"
    command = [*TYPST, "compile", "--root", ROOT, *options, "-", target]
    subprocess.run(command, input=source, text=True, check=True, capture_output=True)
    return target


def measure_station(name: str) -> dict:
    [page] = measure(compile_typst(name, "pdf"), overhang=True)
    options = ("--features", "html", "--format", "html")
    html = compile_typst(name, "html", *options).read_text()
    return summarise(page) | {
        "html-rows": len(re.findall(r"<tr\b", html)),
        "html-cells": len(re.findall(r"<t[hd]\b", html)),
    }


if __name__ == "__main__":
    names = sorted(path.stem for path in STATIONS.glob("*.typ"))
    with ThreadPoolExecutor() as pool:
        results = dict(zip(names, pool.map(measure_station, names)))
    [latex] = measure(OUT / "latex.pdf", TEX_POINTS)
    results["latex"] = summarise(latex)
    rounded = {
        name: {key: round(value, 1) for key, value in result.items()}
        for name, result in results.items()
    }
    (STATIONS / "measurements.json").write_text(json.dumps(rounded, indent=2) + "\n")
