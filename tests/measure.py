# /// script
# requires-python = ">=3.11"
# dependencies = ["pdfplumber"]
# ///
"""Measure rules and words in a PDF table.

Run as a script, it builds every LaTeX case and saves its measurements:
    uv run tests/measure.py        (needs mise, which fetches Tectonic)
"""

import json
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import pdfplumber

TESTS = Path(__file__).parent
CASES = TESTS / "cases"
REFERENCE = TESTS / "reference"
TECTONIC = [
    "mise",
    "x",
    "github:tectonic-typesetting/tectonic@0.17.0",
    "--",
    "tectonic",
]
TEX_POINTS = 72.27 / 72  # LaTeX's 1pt is a little smaller than Typst's and PDF's


def measure_page(page, scale: float = 1, overhang: bool = False) -> dict:
    """Rules as (x0, x1, y, weight) and words as (text, x, baseline).

    Positions are relative to the left end and centre of the topmost rule, with
    y pointing down. Vertical lines, if any, are (x, y0, y1, weight). Pieces of one rule are merged. `overhang` says that rules stick
    out of the table by half their weight, as they do in Typst.
    """
    pieces = []
    uprights = []
    for shape in page.lines + page.rects:
        weight = shape["linewidth"] or 1  # 1pt is the PDF default and reported as 0
        if shape["height"] > shape["width"]:
            if shape["object_type"] == "rect":
                weight = shape["width"]
            x = (shape["x0"] + shape["x1"]) / 2
            uprights.append((round(x, 2), shape["top"], shape["bottom"], weight))
            continue
        if shape["object_type"] == "rect":
            weight = shape["height"]
        (x0, y), (x1, _) = shape["pts"][0], shape["pts"][1]
        if shape["object_type"] == "rect":
            y = (shape["top"] + shape["bottom"]) / 2
        pieces.append((round(y, 2), min(x0, x1), max(x0, x1), weight))

    rules: list[list[float]] = []
    for y, x0, x1, weight in sorted(pieces):
        last = rules[-1] if rules else None
        if (
            last
            and abs(last[2] - y) < 0.02
            and abs(last[3] - weight) < 0.02
            and x0 <= last[1] + 0.02
        ):
            last[1] = max(last[1], x1)
        else:
            rules.append([x0, x1, y, weight])

    verticals: list[list[float]] = []
    for x, y0, y1, weight in sorted(uprights):
        last = verticals[-1] if verticals else None
        if last and abs(last[0] - x) < 0.02 and y0 <= last[2] + 0.05:
            last[2] = max(last[2], y1)
        else:
            verticals.append([x, y0, y1, weight])

    left, top = rules[0][0] + overhang * rules[0][3] / 2, rules[0][2]
    words = []
    for word in page.extract_words(return_chars=True, x_tolerance=1.5):
        *_, x, baseline = word["chars"][0]["matrix"]
        words.append((word["text"], x - left, page.height - baseline - top))
    result = {
        "rules": [
            [round(v * scale, 3) for v in (x0 - left, x1 - left, y - top, w)]
            for x0, x1, y, w in rules
        ],
        "words": [
            [text, round(x * scale, 3), round(y * scale, 3)] for text, x, y in words
        ],
    }
    if verticals:
        result["verticals"] = [
            [round(v * scale, 3) for v in (x - left, y0 - top, y1 - top, w)]
            for x, y0, y1, w in verticals
        ]
    return result


def measure(pdf: Path, scale: float = 1, overhang: bool = False) -> list[dict]:
    with pdfplumber.open(pdf) as document:
        return [measure_page(page, scale, overhang) for page in document.pages]


def build_reference(tex: Path) -> str:
    with tempfile.TemporaryDirectory() as out:
        subprocess.run([*TECTONIC, "-o", out, tex], check=True, capture_output=True)
        [page] = measure(Path(out) / f"{tex.stem}.pdf", TEX_POINTS)
    rows = [
        f' "{key}": [\n  ' + ",\n  ".join(map(json.dumps, page[key])) + "\n ]"
        for key in page
    ]
    (REFERENCE / f"{tex.stem}.json").write_text("{\n" + ",\n".join(rows) + "\n}\n")
    return tex.stem


if __name__ == "__main__":
    REFERENCE.mkdir(exist_ok=True)
    with ThreadPoolExecutor(4) as pool:
        for name in pool.map(build_reference, sorted(CASES.glob("*.tex"))):
            print(name)
