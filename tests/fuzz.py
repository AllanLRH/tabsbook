# /// script
# requires-python = ">=3.12"
# dependencies = ["pdfplumber", "pillow"]
# ///
"""Try random tables. Run with `just fuzz`.

    just fuzz            # 100 new cases
    just fuzz 1234       # case 1234 alone
    just fuzz 1234 500   # 500 cases, from number 1234

The number of a case decides everything about it, so a failure can be repeated from it.
The sources of a failure are kept in tests/out/fuzz as well: another version of this file
makes other tables from the same number.

Each case is checked in three ways:

- `plain`: with invisible rules that take no space, a table looks like Typst's own.
- `pieces`: rules drawn in the cells look like those that Typst draws.
- `rules`: no rule is doubled, crosses text or leaves the table, and no text is lost.
"""

import os
import random
import re
import shlex
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from itertools import combinations
from pathlib import Path

import pdfplumber
from PIL import Image, ImageChops, ImageFilter

ROOT = Path(__file__).parent.parent
OUT = ROOT / "tests/out/fuzz"
TYPST = shlex.split(os.environ.get("TYPST", "typst"))

# Where a rule goes, if there is one. {n} is the number of the cell.
MARK = "§"
NESTED_MARK = "¤"  # in a table in a cell, always for an invisible rule
INVISIBLE = "midrule(stroke: none, above: 0pt, below: 0pt), "

ANYTHING = ["[a{n}]"] * 12 + [
    "[b{n} \\ c]",
    "[- i{n}\n - j]",
    "[$ x^2/y $]",
    "[*s{n}* _e_]",
    "[#lorem(9)]",
    "[p{n}\n\n q]",
    "[`raw{n}`]",
    "[#footnote[n{n}]]",
    "[#h(1fr) r{n}]",
    "[#block(fill: aqua, width: 100%)[k{n}]]",
    "[= H{n}]",
    "[#table(columns: 2, stroke: 1pt, [x], [y{n}])]",
    "[#table(columns: 1, [x], ¤[y{n}])]",
    "[#c.step()#context c.display()]",
    "[#figure([f{n}], caption: [k])]",
    "[#v(4pt)v{n}]",
    "[#rotate(90deg, reflow: true)[rr{n}]]",
    "[#text(16pt)[B{n}]]",
    "[#set text(red); st{n}]",
    "[#align(right)[ar{n}]]",
    "[/ T{n}: d]",
    "[#colbreak(weak: true)w{n}]",
    '[#link("https://a.b")[l{n}]]',
    "[ y{n} ]",
]
WORDS = ["[w{n}]"] * 12 + ["[w{n} \\ v{n}]", "[w{n} \\ v{n} \\ u{n}]", "[w{n} $a/b$]"]
# No percentages above or below: Typst takes them from the height of the row, but beside a
# rule from that of the cell's own content.
CELL_SETTINGS = [
    "fill: silver",
    "fill: none",
    "align: right + bottom",
    "align: horizon",
    "inset: 0pt",
    "inset: (left: 9pt)",
    "inset: (y: 8pt)",
    "inset: (x: 10%)",
    "stroke: 1pt",
    "breakable: false",
]
TABLE_SETTINGS = [
    ["gutter: 3pt", "column-gutter: 5pt", "row-gutter: (2pt, 6pt)"],
    ["fill: (x, y) => if calc.odd(x + y) { silver }", "fill: silver"],
    ["align: center", "align: horizon", "align: (right, left)"],
    ["inset: 2pt", "inset: (x: 1pt, y: 7pt)", "inset: (left: 0pt, right: 3%)"],
]
SETTINGS = [
    "#set text(dir: rtl)",
    "#show: columns.with(2)",
    "#set par(first-line-indent: (amount: 1em, all: true), justify: true)",
    "#show table.cell.where(y: 0): strong",
    "#show table.cell: it => { set text(8pt); it }",
    "#set table.cell(breakable: false)",
    "#set align(center)",
    "#show table: set text(0.8em)",
    "#set block(spacing: 3pt, above: 9pt)",
    '#set text(top-edge: "bounds", bottom-edge: "bounds")',
    "#set block(breakable: false)",
    "#set pad(9pt)",
    "#set par(spacing: 3em, leading: 2em)",
    "#set line(stroke: red)",
]
CONTAINERS = [
    "figure({}, caption: [c])",
    "block(breakable: false, {})",
    "rotate(20deg, {})",
    "scale(70%, reflow: true, {})",
    "grid(columns: 2, [x], {})",
    "box({})",
    "align(bottom, {})",
    "context {{ let t = {}; [#measure(t).width]; t }}",
    "place(top, {})",
    "pad(x: 1cm, {})",
]
BREAKABLE = ("{}", "grid", "align", "pad")
OPTIONS = [
    "booktabs",
    "booktabs",
    "booktabs.with(..typst-spacing)",
    "booktabs.with(above-rule: 0pt, below-rule: 6pt, cmidrule-trim: 3pt)",
    "booktabs.with(thin: 2pt, light: 0.2pt, above-rule: 5pt)",
    "booktabs.with(heavy: 2pt, light: 1pt, vertical: 1.5pt)",
]


def make_table(rng: random.Random, bodies: list[str], cell_settings: list[str]):
    """The number of columns, settings and children of a random table with marks."""
    columns = rng.randint(1, 4)
    count = 0

    def cell(colspan: int, rowspan: int) -> str:
        nonlocal count
        count += 1
        fields = [f"colspan: {colspan}"] if colspan > 1 else []
        fields += [f"rowspan: {rowspan}"] if rowspan > 1 else []
        fields += [rng.choice(cell_settings)] if rng.random() < 0.06 else []
        body = rng.choice(bodies).replace("{n}", str(count))
        return (f"table.cell({', '.join(fields)}){body}" if fields else body) + ", "

    def rows(count: int, tallest: int = 3) -> str:
        out = ""
        ends = [0] * columns  # where the last cell of each column ends
        for y in range(count):
            free = [x for x in range(columns) if ends[x] <= y]
            while free:
                x = free.pop(0)
                colspan = 1
                while free and free[0] == x + colspan and rng.random() < 0.08:
                    free.pop(0)
                    colspan += 1
                is_tall = rng.random() < 0.1 and colspan < columns
                rowspan = rng.randint(1, min(tallest, count - y)) if is_tall else 1
                ends[x : x + colspan] = [y + rowspan] * colspan
                out += cell(colspan, rowspan)
            # Not above a row that is covered from above, or two rules may meet there.
            if y + 1 < count and min(ends) <= y + 1 and rng.random() < 0.3:
                out += MARK
        return out

    children = MARK
    has_header = rng.random() < 0.6
    if has_header:
        children += f"table.header({rows(rng.randint(1, 2), 2)}), {MARK}"
    children += rows(rng.choice([2, 5, 9, 30]))
    if has_header and rng.random() < 0.3:
        level = rng.choice([1, 2, 2])
        children += f"{MARK}table.header(level: {level}, {rows(1)}), {MARK}{rows(5)}"
    if rng.random() < 0.3:
        children += f"{MARK}table.footer({rows(1)}), "

    widths = [columns, f"(1fr,) * {columns}", f"(auto,) * {columns - 1} + (1fr,)"]
    settings = f"columns: {rng.choice(widths)}, "
    for choices in TABLE_SETTINGS:
        if rng.random() < 0.18:
            settings += rng.choice(choices) + ", "
    return columns, settings, children + MARK


def make_document(
    rng: random.Random, containers: list[str], settings: list[str] = SETTINGS
) -> str:
    """A document with places for the settings of tables and for the table."""
    height = rng.choice(["6cm", "9cm", "20cm", "auto"])
    setting = rng.choice(settings) if rng.random() < 0.4 else ""
    container = rng.choice(containers) if rng.random() < 0.4 else "{}"
    if not container.startswith(BREAKABLE) or "block(" in setting:
        height = "auto"  # or Typst squashes the rows that don't fit
    # Not `format`, as Typst uses braces as well.
    content = container.replace("{}", "TABLE").replace("{{", "{").replace("}}", "}")
    return f"""\
#import "/lib.typ": *
#set page(width: 10cm, height: {height}, margin: 5mm)
#set text(size: 9pt)
#let c = counter("c")
{setting}
#show: OPTIONS
Before.
#{content}
"""


def with_rules(rng: random.Random, children: str, columns: int, extra: str = "") -> str:
    """Put random rules in place of the marks."""

    def rule(_) -> str:
        kind = rng.choice(["midrule", "midrule", "cmidrule", "cmidrule", "space"])
        if kind == "space":
            return "addlinespace(), "
        if kind == "midrule":
            return f"cmidrule(0, {columns}{extra}), " if extra else "midrule(), "
        start, end = sorted(rng.sample(range(columns + 1), 2))
        trim = extra or rng.choice(["", ', trim: "l"', ', trim: "r"', ', trim: "lr"'])
        return f"cmidrule({start}, {end}{trim}), "

    inner = re.sub(MARK, rule, children[1:-1])
    return f"toprule(), {inner}bottomrule()"


def compile_source(source: str, target: Path, *options: str) -> str:
    """Compile and return Typst's messages."""
    command = [*TYPST, "compile", "--root", ROOT, *options, "-", target]
    try:
        result = subprocess.run(
            command,
            input=source,
            check=False,
            capture_output=True,
            text=True,
            timeout=20,
        )
    except subprocess.TimeoutExpired:
        return "takes more than 20 s"
    return result.stderr or ("failed" if result.returncode else "")


def is_impossible(messages: str) -> bool:
    return "starts or ends inside a merged cell" in messages


def compare(name: str, ours: str, theirs: str) -> str | None:
    """What differs between the pages of two sources."""
    messages = []
    for side, source in (("a", ours), ("b", theirs)):
        target = OUT / f"{name}-{side}-{{0p}}.png"
        messages.append(compile_source(source, target, "--ppi", "120"))
    if any(map(is_impossible, messages)):
        return None
    if messages[0] != messages[1] or "error:" in messages[0]:
        return f"messages: {messages[0][:300]!r}, {messages[1][:300]!r}"
    pages = [sorted(OUT.glob(f"{name}-{side}-*.png")) for side in "ab"]
    if len(pages[0]) != len(pages[1]):
        return f"{len(pages[0])} pages, not {len(pages[1])}"
    for number, pair in enumerate(zip(*pages), 1):
        a, b = (Image.open(page).convert("L") for page in pair)
        if a.size != b.size:
            return f"page {number} measures {a.size}, not {b.size}"
        # Lines may be rounded to the next pixel, so compare with the darkest and the
        # lightest one around each.
        lighter = ImageChops.subtract(a, b.filter(ImageFilter.MaxFilter(3)))
        darker = ImageChops.subtract(b.filter(ImageFilter.MinFilter(3)), a)
        difference = ImageChops.add(lighter, darker).point(lambda v: 255 * (v > 60))
        if difference.histogram()[255] > 8:
            return f"page {number} differs in {difference.getbbox()}"
    return None


def check_plain(number: int) -> tuple[str | None, dict[str, str]]:
    rng = random.Random(number)
    _, settings, children = make_table(rng, ANYTHING, CELL_SETTINGS)
    document = make_document(rng, CONTAINERS)

    def source(options: str, rule: str) -> str:
        table = f"table({settings}{children})".replace(MARK, rule)
        table = table.replace(NESTED_MARK, rule)
        return document.replace("OPTIONS", options).replace("TABLE", table)

    ours = source("booktabs.with(inset: 5pt)", INVISIBLE)
    theirs = source("it => { set table(stroke: none); it }", "")
    return compare(f"{number}-plain", ours, theirs), {"": ours, "-expected": theirs}


def check_pieces(number: int) -> tuple[str | None, dict[str, str]]:
    rng = random.Random(number)
    # The stroke of a cell covers a rule drawn in it, but not one of Typst's.
    strokeless = [it for it in CELL_SETTINGS if "stroke" not in it]
    columns, settings, children = make_table(rng, ANYTHING, strokeless)
    # A trimmed rule lacks half its weight at the ends, which shows if that is much.
    options = rng.choice([it for it in OPTIONS if "2pt" not in it])
    document = make_document(rng, CONTAINERS).replace("OPTIONS", options)
    seed = rng.random()

    def source(trim: str) -> str:
        rules = with_rules(random.Random(seed), children, columns, f", trim: {trim}")
        table = f"table({settings}{rules})".replace(NESTED_MARK, INVISIBLE)
        return document.replace("TABLE", table)

    ours, theirs = source("0.0001pt"), source("none")
    return compare(f"{number}-pieces", ours, theirs), {"": ours, "-expected": theirs}


def find_flaws(page, has_gutter: bool) -> list[str]:
    words = page.extract_words(x_tolerance=1.5, y_tolerance=1.5)
    level = [line for line in page.lines if line["width"] > max(line["height"], 12)]
    upright = [line for line in page.lines if line["height"] > line["width"]]
    flaws = []
    for line in level:
        for word in words:
            if word["text"][0] not in "uvw":
                continue
            is_beside = line["x0"] < word["x1"] - 1 and line["x1"] > word["x0"] + 1
            if is_beside and word["top"] + 2.5 < line["top"] < word["bottom"] - 2:
                flaws.append(f"rule at {line['top']:.1f} crosses {word['text']}")
    for a, b in combinations(level, 2):
        overlap = min(a["x1"], b["x1"]) - max(a["x0"], b["x0"])
        if 0.4 < abs(a["top"] - b["top"]) < 5 and overlap > 2:
            flaws.append(f"rules at {a['top']:.1f} and {b['top']:.1f}")
    if level and not has_gutter:  # Typst doesn't close a page at a gutter
        top = min(line["top"] for line in level) - 1.2
        bottom = max(line["bottom"] for line in level) + 1.2
        for line in upright:
            if line["top"] < top or line["bottom"] > bottom:
                flaws.append(f"vertical rule leaves the table at {line['x0']:.1f}")
    return flaws


def check_rules(number: int) -> tuple[str | None, dict[str, str]]:
    rng = random.Random(number)
    # Text without an inset may touch a rule, and the stroke of a cell looks like one.
    roomy = [it for it in CELL_SETTINGS if it not in ("inset: 0pt", "stroke: 1pt")]
    columns, settings, children = make_table(rng, WORDS, roomy)
    rules = with_rules(rng, children, columns)
    lines = "".join(
        f"table.vline(x: {x}), " for x in range(1, columns) if rng.random() < 0.3
    )
    # Where a table can break, so that all of it is on a page, and has the page for itself.
    containers = [it for it in CONTAINERS if it.startswith(BREAKABLE)]
    one_column = [it for it in SETTINGS if "columns" not in it and "block" not in it]
    document = make_document(rng, containers, one_column)
    document = document.replace("OPTIONS", rng.choice(OPTIONS))
    source = document.replace("TABLE", f"table({settings}{lines}{rules})")

    target = OUT / f"{number}-rules.pdf"
    messages = compile_source(source, target)
    if is_impossible(messages):
        return None, {}
    if messages:
        return messages[:300], {"": source}
    with pdfplumber.open(target) as pdf:
        flaws = [
            f"page {page.page_number}: {flaw}"
            for page in pdf.pages
            for flaw in find_flaws(page, "gutter" in settings)
        ]
        text = "".join(char["text"] for page in pdf.pages for char in page.chars)
    lost = set(re.findall(r"\bw\d+", rules)) - set(re.findall(r"w\d+", text))
    if lost:
        flaws.append(f"lost {', '.join(sorted(lost))}")
    return "; ".join(flaws[:3]) or None, {"": source}


CHECKS = {"plain": check_plain, "pieces": check_pieces, "rules": check_rules}


def run(job: tuple[int, str]) -> str | None:
    number, name = job
    for file in OUT.glob(f"{number}-{name}*"):
        file.unlink()
    flaw, sources = CHECKS[name](number)
    if flaw is None:
        for file in OUT.glob(f"{number}-{name}*"):
            file.unlink()
        return None
    paths = []
    for suffix, source in sources.items():
        path = OUT / f"{number}-{name}{suffix}.typ"
        path.write_text(source)
        paths.append(str(path.relative_to(ROOT)))
    return f"case {number}, {name}: {flaw}\n  {' '.join(paths)}\n  just fuzz {number}"


def main() -> None:
    numbers = [int(argument) for argument in sys.argv[1:]]
    first = numbers[0] if numbers else random.randrange(1_000_000)
    count = numbers[1] if len(numbers) > 1 else 1 if numbers else 100
    OUT.mkdir(parents=True, exist_ok=True)
    version = subprocess.check_output([*TYPST, "--version"], text=True).strip()
    print(f"{version}: just fuzz {first} {count}", flush=True)

    jobs = [(number, name) for number in range(first, first + count) for name in CHECKS]
    failures = 0
    with ThreadPoolExecutor(max(1, (os.cpu_count() or 2) // 2)) as pool:
        for failure in pool.map(run, jobs):
            if failure:
                failures += 1
                print(failure, flush=True)
    print(f"{failures} of {len(jobs)} checks failed")
    sys.exit(failures > 0)


if __name__ == "__main__":
    main()
