"""Run with `just test`. Needs the `typst` CLI, but not TeX."""

import json
import os
import re
import shlex
import subprocess
from itertools import pairwise
from pathlib import Path

import pdfplumber
import pytest
from measure import CASES, REFERENCE, measure

ROOT = Path(__file__).parent.parent
TYPST = shlex.split(os.environ.get("TYPST", "typst"))
TOLERANCE = 0.05  # pt
SETUP = """
#import "/lib.typ": *
#set page(width: 12cm, height: 9cm, margin: 5mm)
#set text(font: "New Computer Modern", size: 10pt)
"""


def run(source: Path | str, target: Path, *options: str) -> subprocess.CompletedProcess:
    is_file = isinstance(source, Path)
    return subprocess.run(
        [
            *TYPST,
            "compile",
            "--root",
            ROOT,
            *options,
            source if is_file else "-",
            target,
        ],
        input=None if is_file else source,
        cwd=ROOT,
        check=False,
        capture_output=True,
        text=True,
    )


@pytest.fixture
def typeset(tmp_path):
    """Compile Typst source or a file and return the measured pages."""

    def typeset(source: Path | str) -> list[dict]:
        target = tmp_path / "out.pdf"
        result = run(source, target)
        assert result.returncode == 0, result.stderr
        assert "warning" not in result.stderr, result.stderr
        return measure(target, overhang=True)

    return typeset


# --- Against LaTeX -----------------------------------------------------------


@pytest.mark.parametrize("name", sorted(path.stem for path in CASES.glob("*.typ")))
def test_matches_latex(name, typeset):
    latex = json.loads((REFERENCE / f"{name}.json").read_text())
    [typst] = typeset(CASES / f"{name}.typ")

    assert [word[0] for word in typst["words"]] == [word[0] for word in latex["words"]]
    for ours, theirs in zip(typst["words"], latex["words"]):
        assert ours[1:] == pytest.approx(theirs[1:], abs=TOLERANCE), theirs[0]

    assert len(typst["rules"]) == len(latex["rules"])
    for ours, theirs in zip(typst["rules"], latex["rules"]):
        x0, x1, y, weight = theirs
        assert ours[2:] == pytest.approx([y, weight], abs=TOLERANCE)
        # An untrimmed end sticks out by half the weight in Typst.
        assert any(
            ours[0] == pytest.approx(x, abs=TOLERANCE) for x in (x0, x0 - weight / 2)
        ), theirs
        assert any(
            ours[1] == pytest.approx(x, abs=TOLERANCE) for x in (x1, x1 + weight / 2)
        ), theirs

    verticals = typst.get("verticals", []), latex.get("verticals", [])
    assert len(verticals[0]) == len(verticals[1])
    for ours, theirs in zip(*verticals):
        assert ours == pytest.approx(theirs, abs=TOLERANCE)


# --- Rebuilding tables -------------------------------------------------------

# Rebuilt with no added space, each of these has to come out as Typst lays it out.
TABLES = {
    "plain": "columns: 3, [a], [b], [c], [d], [e], MARK [f], [g]",
    "spans": "columns: 3, table.cell(colspan: 2)[a], [b], MARK table.cell(rowspan: 2)[c], [d], [e], [f], [g], [h]",
    "full-width rowspan": "columns: 2, table.cell(colspan: 2, rowspan: 2)[a], MARK [b], [c]",
    "only x": "columns: 3, table.cell(x: 2)[a], [b], [c], [d], MARK table.cell(x: 0)[e], [f]",
    "only y": "columns: 3, [a], table.cell(y: 2)[b], [c], [d], MARK [e], [f], [g], [h]",
    "pinned": "columns: 3, table.cell(x: 1, y: 1)[a], [b], [c], [d], MARK [e], [f], [g]",
    "groups": "columns: 2, table.header([a], [b], MARK [c]), [d], [e], [f], MARK table.footer([g], [h])",
    "late header": "columns: 2, table.cell(y: 3)[z], table.header(repeat: false, [a], [b]), MARK [c], [d], [e]",
    "pinned header": "columns: 2, table.header(table.cell(x: 1, y: 0)[a], table.cell(x: 0, y: 0)[b]), MARK [c], [d]",
    "tracks": "columns: (1fr, 2cm, auto), column-gutter: (3pt, 9pt), row-gutter: 4pt, align: (left, center, right),"
    " [a], [b], [c], MARK [d], [e], [f]",
    "insets": "columns: 2, inset: (x, y) => (x: 2pt + x * 3pt, top: 1pt + y * 2pt), [a], table.cell(inset: 9pt)[b],"
    " MARK [c], table.cell(inset: (left: 1pt))[d]",
}


@pytest.mark.parametrize("table", TABLES.values(), ids=TABLES.keys())
def test_rebuilding_keeps_the_layout(table, typeset):
    setup = SETUP + "#show: booktabs.with(inset: 5pt)\n#line(length: 1pt)\n"
    # The short line gives the measurements of both documents an origin.
    native = typeset(setup + f"#table(stroke: none, {table.replace('MARK', '')})")
    rebuilt = typeset(setup + f"#table({table.replace('MARK', 'addlinespace(0pt),')})")
    assert rebuilt == native


def test_tables_without_commands_are_untouched(typeset):
    table = "#table(columns: 2, table.header([a], [b]), [c], [d], table.hline(stroke: 2pt), [e], $display(a/b)$)"
    assert typeset(SETUP + "#show: booktabs\n" + table) == typeset(SETUP + table)


def test_other_lines_and_cell_settings_survive(typeset):
    [page] = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 2, toprule(), [a], [b], table.hline(stroke: 3pt), [c],"
        " table.cell(stroke: (bottom: 2pt))[d], [e], [f], bottomrule())"
    )
    assert [rule[3] for rule in page["rules"]] == pytest.approx([0.8, 3, 2, 0.8])


# --- Things LaTeX can't show -------------------------------------------------

LONG = "..range(60).map(i => [#i]),"
PAGES = {
    "around the header": f"toprule(), table.header([A], [B]), midrule(), {LONG} bottomrule()",
    "inside the header": f"table.header(toprule(), [A], [B], midrule()), {LONG} bottomrule()",
}


@pytest.mark.parametrize("table", PAGES.values(), ids=PAGES.keys())
def test_header_rules_and_space_repeat(table, typeset):
    first, *others = typeset(SETUP + f"#show: booktabs\n#table(columns: 2, {table})")
    assert others
    for page in others:
        assert page["rules"][:2] == first["rules"][:2]
        # Both header words and the first row after the rule.
        assert [w[2] for w in page["words"][:4]] == pytest.approx(
            [w[2] for w in first["words"][:4]], abs=0.01
        )
    for page in (first, *others):
        assert [rule[3] for rule in page["rules"]] == pytest.approx([0.8, 0.5, 0.8])


def test_footer_rule_and_space_repeat(typeset):
    pages = typeset(
        SETUP
        + f"#show: booktabs\n#table(columns: 2, toprule(), {LONG} midrule(), table.footer([Sum], [9]), bottomrule())"
    )
    assert len(pages) > 1
    gaps = []
    for page in pages:
        assert [rule[3] for rule in page["rules"]] == pytest.approx([0.8, 0.5, 0.8])
        rule, (_, _, last_row), (_, _, footer) = (
            page["rules"][1][2],
            page["words"][-3],
            page["words"][-1],
        )
        gaps.append((rule - last_row, footer - rule))
    assert all(gap == pytest.approx(gaps[0], abs=0.01) for gap in gaps)


def test_rules_in_a_header_with_grouped_columns_repeat(typeset):
    pages = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 2, toprule(), table.header(table.cell(colspan: 2)[G],"
        f' cmidrule(0, 2, trim: "lr"), [A], [B]), midrule(), {LONG} bottomrule())'
    )
    assert len(pages) > 1
    assert all(page["rules"][:3] == pages[0]["rules"][:3] for page in pages)


def test_space_outside_the_table(typeset):
    def gaps(options):
        [page] = typeset(
            SETUP
            + f"#show: booktabs.with({options})\nAbove\n#table(toprule(), [x], bottomrule())\nBelow"
        )
        (above, _, below), (top, bottom) = page["words"], page["rules"]
        return top[2] - above[2], below[2] - bottom[2]

    above, below = gaps("")
    assert gaps("above-top: 7pt, below-bottom: 4pt") == pytest.approx(
        (above + 7, below + 4), abs=0.01
    )


def test_trimmed_rules_cross_column_gutters_and_missing_cells(typeset):
    [page] = typeset(
        SETUP + "#show: booktabs\n#table(columns: 3, column-gutter: 10pt, toprule(),"
        " [a], [b], [c], cmidrule(0, 3, trim: 2pt), [d], bottomrule())"
    )
    full, trimmed, _ = page["rules"]
    assert len(page["rules"]) == 3
    assert trimmed[0] == pytest.approx(2, abs=0.01)
    assert full[1] - 0.4 - trimmed[1] == pytest.approx(2, abs=0.01)


def row_baselines(typeset, *rows, options=""):
    cells = ", ".join(f"[{name}], {body}" for name, body in rows)
    [page] = typeset(
        SETUP
        + f"#show: booktabs\n#table(columns: 2, {options} toprule(), {cells}, bottomrule())"
    )
    names = [name for name, _ in rows]
    return [y for text, _, y in page["words"] if text in names]


@pytest.mark.parametrize("maths", ["$x^2$", "$x_i^2$", "[$x$ (m)]"])
def test_ordinary_inline_maths_keeps_the_row_height(maths, typeset):
    k, l, m = row_baselines(typeset, ("k", maths), ("l", maths), ("m", maths))
    assert (l - k, m - l) == pytest.approx((12, 12), abs=TOLERANCE)


@pytest.mark.parametrize(
    "fraction",
    [
        "$display(a/b)$",
        "[*in $display(a/b)$*]",
        "underline[$display(a/b)$]",
        'link("https://typst.app")[$display(a/b)$]',
        "text(blue)[$display(a/b)$]",
    ],
)
def test_rows_make_room_for_tall_inline_maths(fraction, typeset):
    k, l, m, n = row_baselines(
        typeset, ("k", "[gyp]"), ("l", fraction), ("m", fraction), ("n", "[z]")
    )
    # The same rows in LaTeX. Its maths font has slightly different heights.
    assert (l - k, m - l, n - m) == pytest.approx((14.67, 17.93, 15.26), abs=0.4)


def test_maths_is_measured_in_its_own_size(typeset):
    fraction = "text(20pt)[$display(a/b)$]"
    k, l = row_baselines(typeset, ("k", fraction), ("l", fraction))
    assert l - k > 2 * 17.9


def test_room_in_the_inset_is_used_for_tall_inline_maths(typeset):
    fraction = "$display(a/b)$"
    rows = ("k", fraction), ("l", fraction)
    k, l = row_baselines(typeset, *rows, options="inset: 8pt,")
    plain_k, plain_l = row_baselines(
        typeset, ("k", "[a]"), ("l", "[a]"), options="inset: 8pt,"
    )
    # Typst itself makes the line 2.4pt deeper. The inset has room for the rest.
    assert l - k == pytest.approx(plain_l - plain_k + 2.42, abs=TOLERANCE)


def test_typst_spacing_keeps_the_proportions_of_latex(typeset):
    def steps(options):
        [page] = typeset(
            SETUP
            + f"#show: booktabs.with({options})\n#table(toprule(), [a], midrule(), [b], [c],"
            " addlinespace(), [d], bottomrule())"
        )
        a, b, c, d = [y for _, _, y in page["words"]]
        return c - b, (b - a) / (c - b), (d - c) / (c - b)

    row, *proportions = steps("..typst-spacing")
    assert row == pytest.approx(16.83, abs=TOLERANCE)  # as in a plain Typst table
    assert proportions == pytest.approx(steps("")[1:], abs=0.02)
    # Later options win.
    assert steps("..typst-spacing, line-space: 0pt")[2] == pytest.approx(1, abs=0.01)


def test_the_thinner_rule_breaks_where_rules_cross(typeset):
    def lines(stroke):
        [page] = typeset(
            SETUP
            + f"#show: booktabs\n#table(columns: 2, table.vline(x: 1, stroke: {stroke}), toprule(),"
            " [a], [b], midrule(), [c], [d], bottomrule())"
        )
        return len(page["rules"]), len(page["verticals"])

    assert lines("0.5pt") == (3, 2)
    assert lines("0.6pt") == (4, 1)


def test_merged_cells_hide_vertical_rules(typeset):
    [page] = typeset(
        SETUP + "#show: booktabs\n#table(columns: 2, table.vline(x: 1), toprule(),"
        " table.cell(colspan: 2)[a], midrule(), [c], [d], bottomrule())"
    )
    [upright] = page["verticals"]
    midrule, bottomrule = page["rules"][1:]
    assert midrule[2] < upright[1] < upright[2] < bottomrule[2]


def test_a_cut_rule_reaches_across_a_gutter(typeset):
    [page] = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 2, column-gutter: 10pt, table.vline(x: 1, stroke: 1pt),"
        " toprule(), [a], [b], midrule(), [c], [d], bottomrule())"
    )
    [upright] = page["verticals"]
    _, before, after, _ = page["rules"]
    assert upright[0] - before[1] == pytest.approx(after[0] - upright[0], abs=0.05)


def test_vertical_rules_repeat_with_the_header(typeset):
    first, *others = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 2, table.vline(x: 1), toprule(), table.header([A], [B]),"
        f" midrule(), {LONG} bottomrule())"
    )
    assert others
    for page in others:
        header, body = page["verticals"]
        assert header == pytest.approx(first["verticals"][0], abs=0.01)
        # After a page break Typst draws the first row's line, half its weight longer.
        assert body[1] == pytest.approx(first["verticals"][1][1] - 0.2, abs=0.01)


def test_vertical_rules_follow_scaling(typeset):
    def verticals(wrap):
        [page] = typeset(
            SETUP
            + f"#show: booktabs\n#{wrap}(table(columns: 2, table.vline(x: 1), toprule(), [a], [b],"
            " midrule(), [c], [d], bottomrule()))"
        )
        return [length for line in page["verticals"] for length in line[1:3]]

    assert verticals("scale.with(200%, reflow: true)") == pytest.approx(
        [2 * value for value in verticals("box")], abs=0.05
    )


def test_colours(tmp_path):
    source = SETUP + (
        "#show: booktabs\n#set table.hline(stroke: red)\n#table(columns: 2, toprule(), table.header([a], [b]),"
        ' midrule(stroke: blue), [c], [d], cmidrule(0, 1, trim: "r"), [e], [f], bottomrule())'
    )
    result = run(source, tmp_path / "out.svg")
    assert result.returncode == 0, result.stderr
    colours = re.findall(r'stroke="(#\w+)"', (tmp_path / "out.svg").read_text())
    assert set(colours) == {"#ff4136", "#0074d9"}
    assert colours.count("#0074d9") == 2  # one piece per column


def test_sizes_follow_the_text(typeset):
    def extent(size):
        [page] = typeset(
            SETUP
            + f"#show: booktabs\n#set text(size: {size}pt)\n#table(toprule(), [x], midrule(), [y], bottomrule())"
        )
        return page["rules"][-1][2:]

    assert extent(20) == pytest.approx([2 * value for value in extent(10)], abs=0.01)


def test_html_has_no_extra_cells(tmp_path):
    source = '#import "/lib.typ": *\n#show: booktabs\n' + (
        "#table(columns: 2, toprule(), table.header([a], [b]), midrule(), [c], [d],"
        ' cmidrule(0, 1, trim: "r"), [e], [f], bottomrule(below: 3pt))'
    )
    result = run(
        source, tmp_path / "out.html", "--features", "html", "--format", "html"
    )
    assert result.returncode == 0, result.stderr
    assert "ignored" not in result.stderr
    html = re.sub(r"\s", "", (tmp_path / "out.html").read_text())
    assert re.findall("<table>.*</table>", html) == [
        (
            "<table><thead><tr><th>a</th><th>b</th></tr></thead><tbody><tr><td>c</td><td>d</td></tr>"
            "<tr><td>e</td><td>f</td></tr></tbody></table>"
        )
    ]


ERRORS = {
    "cmidrule(1, 1), [a], [b]": "needs 0 <= start < end",
    "cmidrule(0, 3), [a], [b]": "in a table with 2 columns",
    'cmidrule(0, 1, trim: "x"), [a], [b]': "trim must be",
    "toprule(above: 3), [a], [b]": "above must be a length",
    "addlinespace(1pt, 2pt), [a], [b]": "at most one length",
    "[a], [b], midrule(), midrule(), [c], [d]": "two rules between the same rows",
    'table.cell(colspan: 2)[a], cmidrule(0, 1, trim: "r"), table.cell(colspan: 2)[b]': "inside a merged cell",
    'column-gutter: 1fr, [a], [b], cmidrule(0, 2, trim: "r"), [c], [d]': "use a length",
}


@pytest.mark.parametrize("table, message", ERRORS.items(), ids=ERRORS.values())
def test_errors(table, message, tmp_path):
    result = run(
        SETUP + f"#show: booktabs\n#table(columns: 2, {table})", tmp_path / "out.pdf"
    )
    assert result.returncode != 0
    assert message in result.stderr


# --- Attempts to break the layout ---------------------------------------------

RULES = 'table.vline(x: 1), toprule(), [a], [b], [c], cmidrule(0, 2, trim: "r"), cmidrule(2, 3),'
RULES += " [d], [e], [f], [g], [h], [i], midrule(), [j], [k], [l], bottomrule()"


@pytest.mark.parametrize(
    "setting",
    [
        "#set par(first-line-indent: (amount: 2em, all: true))",
        "#set line(length: 3pt, stroke: (paint: red, thickness: 5pt, dash: (1pt, 2pt)), angle: 20deg)",
        "#set block(above: 3em, below: 3em)",
        "#set block(inset: 3pt)",
        "#set block(breakable: false)",
        "#show table: it => figure(align(left, it))",
        "#set block(stroke: 1pt, fill: yellow, radius: 3pt)",
        "#set pad(9pt)",
        "#set par(leading: 3em, spacing: 3em, justify: true)",
        "#show table.cell: it => { set text(blue); it }",
        "#show par: it => { v(1em); it }",
    ],
)
def test_document_settings_do_not_leak_into_tables(setting, typeset):
    def table(setting):
        source = f"#place(top + left, table(columns: 3, {RULES}))"
        return typeset(SETUP + "#show: booktabs\n" + setting + "\n" + source)

    [page], [plain] = table(setting), table("")
    for kind in ("rules", "verticals"):
        assert len(page[kind]) == len(plain[kind])
        for ours, theirs in zip(page[kind], plain[kind]):
            assert ours == pytest.approx(theirs, abs=0.01)
    for ours, theirs in zip(page["words"], plain["words"]):
        assert ours[1:] == pytest.approx(theirs[1:], abs=0.01)


def test_blocks_in_cells_keep_their_settings(typeset):
    def bottom(setting):
        source = f"#show: booktabs\n{setting}\n#table(columns: 1, toprule(),"
        [page] = typeset(SETUP + source + " [#block[x]], [y], bottomrule())")
        return page["rules"][-1][2]

    assert bottom("#set block(inset: 3pt)") == pytest.approx(bottom("") + 6, abs=0.01)


def test_things_placed_in_a_cell_are_placed_in_the_whole_cell(typeset):
    [page] = typeset(
        SETUP + "#show: booktabs\n#table(columns: 2, align: horizon, toprule(),"
        " [a#place(top)[b]], [#v(50pt)], cmidrule(0, 2, trim: 3pt), [], [], bottomrule())"
    )
    y = {word: y for word, _, y in page["words"]}
    assert y["b"] < y["a"] - 15


def test_show_rules_can_read_and_replace_cells(typeset):
    """As the package `zero` does to align numbers."""
    rule = """
        #show table.cell: it => if it.body == [1] {
          table.cell(x: it.x, y: it.y, inset: it.inset, align: it.align)[one]
        } else { it }
    """
    inner = "table(columns: 2, stroke: none, [1], [n])"
    own = 'table(columns: 2, toprule(), [1], [m], cmidrule(0, 1, trim: "r"), [1], [1], bottomrule())'
    table = (
        "#table(columns: (2cm, 3cm), table.vline(x: 1), toprule(), table.header([1], [h]), midrule(),"
        f' [1], {inner}, cmidrule(0, 1, trim: "r"), [1], {own}, bottomrule())'
    )
    [plain] = typeset(SETUP + "#show: booktabs\n" + table)
    [page] = typeset(SETUP + "#show: booktabs\n" + rule + table)
    assert [w[0].replace("one", "1") for w in page["words"]] == [
        w[0] for w in plain["words"]
    ]
    assert sum(w[0] == "one" for w in page["words"]) == 7
    # The nested table gets wider with its text, but no rule is drawn twice.
    assert len(page["rules"]) == len(plain["rules"])


@pytest.mark.parametrize("wrap", ["box(it)", "block(it)", "pad(3pt, it)", "emph(it)"])
def test_show_rules_around_cells_look_the_same_beside_rules(wrap, typeset):
    def words(rule):
        source = f"{SETUP}#show: booktabs\n#show table.cell: it => {wrap}\n"
        [page] = typeset(
            f"{source}#table(columns: (2cm, 3cm), align: center, toprule(),"
            f" [a], [b], {rule}, [c], [d], bottomrule())"
        )
        return [value for _, x, y in page["words"] for value in (x, y)]

    # A trimmed rule is drawn in the cells, the other one isn't.
    trimmed = words("midrule(stroke: none), addlinespace(0pt)")
    assert words('cmidrule(0, 2, trim: "lr", stroke: 0pt)')[::2] == pytest.approx(
        trimmed[::2], abs=0.01
    )


def test_partial_strokes_ignore_line_settings(tmp_path):
    source = SETUP + "#show: booktabs\n#set line(stroke: red)\n"
    result = run(source + f"#table(columns: 3, {RULES})", tmp_path / "out.svg")
    assert result.returncode == 0, result.stderr
    assert "#ff4136" not in (tmp_path / "out.svg").read_text()


def test_the_side_of_a_vertical_rule_follows_the_text_direction(typeset):
    def line(x, position):
        [page] = typeset(
            SETUP + "#show: booktabs\n#set text(dir: rtl)\n#table(columns: 3,"
            f" table.vline(x: {x}, position: {position}), toprule(), [a], [b], [c], bottomrule())"
        )
        return page["verticals"]

    assert line(0, "left") == line(1, "right") == line(1, "start")
    assert line(3, "right") == line(3, "start")


@pytest.mark.parametrize(
    "rule",
    [
        "#show table: set text(0.5em)",
        "#show table: it => { set text(0.5em); it }",
        "#show table: it => block(inset: 3pt, { set text(0.5em); it })",
        "#show table: set text(5pt)",
        "#show table.where(columns: (auto,) * 3): set text(0.5em)",
    ],
)
@pytest.mark.parametrize("order", ["{rule}\n{booktabs}", "{booktabs}\n{rule}"])
def test_relative_text_sizes_apply_once(rule, order, typeset):
    def table(setup):
        [page] = typeset(SETUP + setup + f"\n#table(columns: 3, {RULES})")
        return page

    page = table(order.format(rule=rule, booktabs="#show: booktabs"))
    plain = table("#set text(5pt)\n#show: booktabs")
    for kind in ("rules", "words"):
        for ours, theirs in zip(page[kind], plain[kind], strict=True):
            assert ours[-3:] == pytest.approx(theirs[-3:], abs=0.02)


@pytest.mark.parametrize("vline", ["", "table.vline(x: 1), "])
@pytest.mark.parametrize("footer", ["", "midrule(), table.footer([f], [g]), "])
@pytest.mark.parametrize(
    "level, last",
    [
        (1, "[z], [x]"),
        (2, "[z], [x]"),
        (2, "table.cell(fill: silver)[z], [x]"),
        (2, "table.cell(rowspan: 2)[z], [x], [x]"),
        (2, "table.cell(rowspan: 2, fill: silver)[z], [x], [x]"),
    ],
)
def test_rules_above_later_headers(vline, footer, level, last, typeset):
    def section(name):
        rows = ", ".join(f"[{name}{n}], [x]" for n in range(5))
        rows += f", {last}"
        return f"midrule(), table.header(level: {level}, [Sub], [{name}]), midrule(), {rows}, "

    table = f"#table(columns: 2, {vline}toprule(), table.header([Main], [x]), "
    table += f"{section('a')}{section('b')}{section('c')}{footer}bottomrule())\n"
    # All in one document, with every place for the page break.
    heights = range(90, 180, 6)
    source = SETUP + "#show: booktabs\n#set page(margin: 5mm)\n"
    source += "".join(f"#page(height: {h + 28}pt)[{table}]\n" for h in heights)
    pages = typeset(source)
    assert len(pages) > 2 * len(heights)
    for number, page in enumerate(pages, 1):
        ys = [y for _, _, y, weight in page["rules"] if weight < 2]  # not the fills
        assert all(b - a > 8 or b == a for a, b in pairwise(ys)), f"page {number}: {ys}"
        words = [(text, y) for text, _, y in page["words"]]
        if ("Main", words[0][1]) in words and len(words) > 4:
            second = min(y for _, y in words if y > words[0][1] + 1)
            assert any(words[0][1] < y < second for y in ys), f"page {number}"


def test_vertical_rules_stay_on_the_page_with_row_gutters(typeset):
    rows = ", ".join(
        f"[r{n}], [s{n}]" + (", midrule()" if n in (2, 5, 7) else "") for n in range(12)
    )
    table = "#table(columns: 2, row-gutter: 4pt, table.vline(x: 1), toprule(),"
    table += f" table.header([M], [m]), midrule(), {rows}, bottomrule())\n"
    heights = range(100, 190, 7)
    source = SETUP + "#show: booktabs\n"
    source += "".join(f"#page(height: {height}pt)[{table}]\n" for height in heights)
    pages = typeset(source)
    assert len(pages) > 2 * len(heights)
    for number, page in enumerate(pages, 1):
        ys = [y for _, _, y, _ in page["rules"]]
        for _, start, end, _ in page["verticals"]:
            assert min(ys) - 0.5 < start < end < max(ys) + 0.5, f"page {number}"


def test_trimmed_rules_after_a_fractional_row_gutter(typeset):
    def heights(trim):
        [page] = typeset(
            SETUP
            + "#show: booktabs\n#block(height: 5cm, table(row-gutter: 1fr, toprule(), [a],"
            f" cmidrule(0, 1{trim}), [b], [c], bottomrule()))"
        )
        return [y for _, _, y, _ in page["rules"]]

    assert heights(", trim: 1pt") == pytest.approx(heights(""), abs=0.01)


def test_vertical_rules_cross_row_gutters(typeset):
    def verticals(options):
        [page] = typeset(
            SETUP + f"#show: booktabs\n#table(columns: 3, {options} {RULES})"
        )
        return page["verticals"], page["rules"]

    lines, rules = verticals("row-gutter: 8pt,")
    assert len(lines) == len(verticals("")[0]) == 2
    # From the first to the third row, and in the last one.
    assert lines[0][2] - lines[0][1] > 3 * 12 + 2 * 8
    assert lines[0][2] < rules[-2][2] < lines[1][1]


def test_a_breaking_row_does_not_affect_other_tables(typeset):
    def table(b, c):
        return (
            "table(columns: 2, table.vline(x: 1), toprule(), table.header([A], [B]), midrule(),"
            f" [{b}], {c}, midrule(), [x], [y], bottomrule())"
        )

    long = "[#range(30).map(i => [#i]).join(linebreak())]"
    first, *_ = typeset(
        SETUP
        + f"#show: booktabs\n#{table('k', '[l]')}\n#pagebreak()\n#{table('k', long)}"
    )
    assert len(first["verticals"]) == 3
    # Also with a table inside, before the row that breaks.
    pages = typeset(SETUP + f"#show: booktabs\n#{table('#' + table('k', '[l]'), long)}")
    assert len(pages) > 1
    for page in pages:
        assert_rule_beside_numbers(page)


# Row spans that overlap, with a cell of one row to draw in, and without.
STAGGERED = (
    "table.cell(rowspan: 2)[a], [b], [1], table.cell(rowspan: 2)[c], [2], [d], [3],"
)
MORE_STAGGERED = (
    "table.cell(rowspan: 2)[a], [b], [1], table.cell(rowspan: 3)[c], [2],"
    " table.cell(rowspan: 2)[d], [3], [4],"
)


@pytest.mark.parametrize(
    "options, cells",
    [
        ("", "..range(12).map(i => [#i]),"),
        ("row-gutter: 8pt,", "..range(12).map(i => [#i]),"),
        ("row-gutter: 8pt,", "..range(6).map(i => [#i]),"),
        ("", STAGGERED),
        ("", MORE_STAGGERED),
        ("row-gutter: 8pt,", MORE_STAGGERED),
    ],
)
def test_pieces_of_a_vertical_rule_do_not_overlap(options, cells, tmp_path):
    source = f"#table(columns: 3, {options} table.vline(x: 1, stroke: 4pt), toprule(),"
    source += f" {cells} bottomrule())"
    result = run(SETUP + "#show: booktabs\n" + source, tmp_path / "out.pdf")
    assert result.returncode == 0, result.stderr
    with pdfplumber.open(tmp_path / "out.pdf") as document:
        lines = [x for x in document.pages[0].lines if x["height"] > x["width"]]
    ends = sorted((line["top"], line["bottom"]) for line in lines)
    assert len(ends) > 1
    for (_, bottom), (top, _) in pairwise(ends):
        assert top == pytest.approx(bottom, abs=0.01)


def test_vertical_rules_in_one_place_keep_their_strokes(tmp_path):
    source = (
        "#show: booktabs\n#table(columns: 2, table.vline(x: 1, end: 2, stroke: red),"
        " table.vline(x: 1, start: 2, stroke: blue), ..range(8).map(i => [#i]), bottomrule())"
    )
    result = run(SETUP + source, tmp_path / "out.svg")
    assert result.returncode == 0, result.stderr
    colours = re.findall(r'stroke="(#\w+)"', (tmp_path / "out.svg").read_text())
    assert {"#ff4136", "#0074d9"} <= set(colours)
    assert colours.count("#ff4136") == 1


def test_trimmed_rules_stay_with_the_row_above_at_a_page_break(typeset):
    rows = "..range(30).map(i => ([#i], [x], cmidrule(0, 2, trim: 3pt))).flatten(),"
    pages = typeset(
        SETUP + "#show: booktabs\n#table(columns: 2, toprule(), table.header([A], [B]),"
        f" midrule(), {rows} [y], [z], bottomrule())"
    )
    assert len(pages) > 1
    for page in pages:
        _, midrule, first, *_ = page["rules"]
        assert first[2] - midrule[2] > 12


def test_a_trimmed_rule_after_a_row_that_breaks(typeset):
    long = "[#range(30).map(i => [#i]).join(linebreak())]"
    first, *_, last = typeset(
        SETUP
        + f"#show: booktabs\n#table(columns: 2, toprule(), {long}, [b], cmidrule(0, 2, trim: 3pt),"
        " [x], [y], bottomrule())"
    )
    assert all(rule[3] == pytest.approx(0.8) for rule in first["rules"])
    top, trimmed, _ = last["rules"]
    assert trimmed[0] == pytest.approx(3, abs=0.01)
    assert top[1] - 0.4 - trimmed[1] == pytest.approx(3, abs=0.01)


@pytest.mark.parametrize(
    "wrap", ["rotate.with(90deg, reflow: true)", "skew.with(ax: 20deg, reflow: true)"]
)
def test_rules_in_a_region_without_a_width(wrap, typeset):
    [page] = typeset(SETUP + f"#show: booktabs\n#{wrap}(table(columns: 3, {RULES}))")
    assert len(page["words"]) >= 1


@pytest.mark.parametrize(
    "cells",
    [
        "table.cell(x: 0, y: 0)[a], table.cell(x: 1, y: 0)[b], table.cell(x: 0, y: 1)[c], table.cell(x: 1, y: 1)[d]",
        "[a], [b], table.cell(y: 1)[c], table.cell(y: 1)[d]",
        "table.cell(rowspan: 2)[a], table.cell(rowspan: 2)[b]",
    ],
)
def test_the_last_rule_goes_below_all_cells(cells, typeset):
    [page] = typeset(
        SETUP + f"#show: booktabs\n#table(columns: 2, toprule(), {cells}, bottomrule())"
    )
    *_, bottom = page["rules"]
    assert bottom[2] > max(y for _, _, y in page["words"])


@pytest.mark.parametrize(
    "fill",
    [
        "fill: (_, y) => if y in (0, 3) { silver },",
        "fill: (silver, silver),",
        "SET",
    ],
)
def test_fills_end_at_the_rules(fill, tmp_path):
    setting = "#show table.cell.where(y: 1): set text(red)\n"
    if fill == "SET":
        setting, fill = "#set table.cell(fill: silver)\n", ""
    source = (
        f"#show: booktabs\n{setting}#table(columns: 2, {fill} toprule(), table.header([A], [B]),"
        " midrule(), [a], [b], [c], [d], midrule(), table.footer([S], [T]), bottomrule())"
    )
    result = run(SETUP + source, tmp_path / "out.pdf")
    assert result.returncode == 0, result.stderr
    with pdfplumber.open(tmp_path / "out.pdf") as document:
        page = document.pages[0]
        fills = [shape for shape in page.rects if shape["height"] > 5]
        lines = [line["top"] for line in page.lines if line["width"] > 5]
    top, after_header, before_footer, bottom = sorted({round(y, 1) for y in lines})
    edges = {round(shape[side], 1) for shape in fills for side in ("top", "bottom")}
    for rule in (top, after_header, before_footer, bottom):
        assert any(abs(rule - edge) < 0.15 for edge in edges), (rule, edges)
    assert not any(0.15 < abs(rule - edge) < 5 for rule in lines for edge in edges)


@pytest.mark.parametrize(
    "cells, rule",
    [
        # Along the cells above, a dead end. It has to change over to those below.
        ("table.cell(colspan: 2)[a], [b], RULE [c], table.cell(colspan: 2)[d]", (0, 1)),
        ("[a], table.cell(colspan: 2)[b], RULE table.cell(colspan: 2)[c], [d]", (0, 2)),
        ("table.header([a], table.cell(colspan: 2)[b]), RULE [c], [d], [e]", (0, 2)),
        ("[a], [b], [c], RULE table.footer(table.cell(colspan: 2)[d], [e])", (0, 1)),
    ],
)
@pytest.mark.parametrize("options", ["", "row-gutter: 6pt,"])
def test_rules_next_to_merged_cells(cells, rule, options, typeset):
    start, end = rule
    table = cells.replace("RULE", f"cmidrule({start}, {end}, trim: 2pt),")
    [page] = typeset(
        SETUP
        + f"#show: booktabs\n#table(columns: (1cm, 1cm, 1cm), {options} toprule(), {table}, bottomrule())"
    )
    _, trimmed, _ = page["rules"]
    centimetre = 28.346
    assert trimmed[:2] == pytest.approx(
        [start * centimetre + 2, end * centimetre - 2], abs=0.01
    )


def test_vertical_rules_end_where_they_should_beside_merged_cells(typeset):
    [page] = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 3, table.vline(x: 1, start: 2), toprule(), [a], [b], [1],"
        " table.cell(rowspan: 2)[c], table.cell(rowspan: 2)[d], [2], [3], bottomrule())"
    )
    baseline = next(y for text, _, y in page["words"] if text == "2")
    # Row 2 and 3 are merged beside the rule, so there is no cell it could be drawn in.
    assert min(y0 for _, y0, _, _ in page["verticals"]) > baseline


@pytest.mark.parametrize(
    "rule",
    [
        "midrule()",
        "cmidrule(0, 2, trim: 3pt)",
        'cmidrule(0, 1, trim: "r"), cmidrule(1, 2)',
    ],
)
@pytest.mark.parametrize("footer", ["", "midrule(), table.footer([S], [T]),"])
@pytest.mark.parametrize("place", ["", "#show: columns.with(2)"])
@pytest.mark.parametrize("merged, gutter", [(False, 0), (False, 3), (True, 0)])
def test_no_double_rules_at_page_breaks(rule, footer, place, merged, gutter, typeset):
    rows = [
        "table.cell(colspan: 2)[m]" if merged and i % 2 else f"[{i}], [x]"
        for i in range(40)
    ]
    body = f", {rule}, ".join(rows)
    pages = typeset(
        SETUP
        + f"#show: booktabs\n{place}\n#table(columns: 2, row-gutter: {gutter}pt, toprule(), table.header([A], [B]),"
        f" midrule(), {body}, {footer} bottomrule())"
    )
    assert len(pages) > 1
    for page in pages:
        for column in {round(rule[0] / 100) for rule in page["rules"]}:
            heights = sorted(
                {round(r[2], 1) for r in page["rules"] if round(r[0] / 100) == column}
            )
            assert min(b - a for a, b in pairwise(heights)) > 12


def test_a_rule_above_a_broken_row_is_drawn_once(typeset):
    long = r" \ ".join("x" * 20)
    pages = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 2, toprule(), table.header([A], [B]), midrule(),"
        f" [a], [b], midrule(), [c], [{long}], bottomrule())"
    )
    assert len(pages) > 1
    for page in pages[1:]:
        assert len({round(rule[2], 1) for rule in page["rules"]}) == 3


@pytest.mark.parametrize("direction", ["ltr", "rtl"])
def test_rules_stay_between_cells_of_different_widths(direction, typeset):
    [page] = typeset(
        SETUP
        + f"#set text(dir: {direction})\n#show: booktabs\n#table(columns: 3, toprule(), table.header([A], [B], [C]),"
        " midrule(), [a], [b], [c], midrule(), table.cell(colspan: 3, inset: (x: 9pt))[d], midrule(),"
        " [e], [f], [g], midrule(), table.footer([S], [T], [U]), bottomrule())"
    )
    assert len({round(rule[2], 1) for rule in page["rules"]}) == 6


@pytest.mark.parametrize(
    "rule", ["midrule()", "cmidrule(0, 1)", "cmidrule(0, 2, trim: 1pt)"]
)
def test_a_rule_goes_below_the_merged_cell_before_it(rule, typeset):
    [page] = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 2, toprule(), [a], table.cell(rowspan: 4)[E], [b],"
        f" table.cell(rowspan: 2)[c], {rule}, [d], [e], bottomrule())"
    )
    baseline = {text: y for text, _, y in page["words"]}
    _, middle, _ = page["rules"]
    assert baseline["c"] < middle[2] < baseline["d"]


@pytest.mark.parametrize("space", range(0, 60, 6))
def test_rules_between_merged_cells_at_a_page_break(space, typeset):
    merged = "table.cell(colspan: 3)[m]"
    rows = ", cmidrule(1, 3), ".join([merged] * 14)
    pages = typeset(
        SETUP
        + f"#show: booktabs\n#v({space}pt)\n#table(columns: 3, table.vline(x: 1), toprule(),"
        f" table.header([A], [B], [C]), midrule(), [a], [b], [c], cmidrule(1, 3), {rows}, bottomrule())"
    )
    assert sum(word[0] == "m" for page in pages for word in page["words"]) == 14


def test_no_double_rules_at_page_breaks_beside_merged_cells(typeset):
    group = "table.cell(rowspan: 2)[a], [b], [c], table.cell(colspan: 2)[d]"
    body = ", cmidrule(1, 2), ".join([group] * 20).replace(
        "table.cell(colspan: 2)", "cmidrule(1, 2), table.cell(colspan: 2)"
    )
    for space in range(0, 50, 10):
        pages = typeset(
            SETUP
            + f"#show: booktabs\n#v({space}pt)\n#table(columns: 2, toprule(), table.header([A], [B]), midrule(), {body}, bottomrule())"
        )
        for page in pages:
            heights = sorted({round(rule[2], 1) for rule in page["rules"]})
            assert min(b - a for a, b in pairwise(heights)) > 10


def test_no_rule_below_the_end_of_a_page_with_gutters(typeset):
    group = (
        "[a], [b], cmidrule(0, 1), cmidrule(1, 2, trim: 1pt), table.cell(colspan: 2)[c]"
    )
    body = ", ".join([group.replace("(0, 1)", "(0, 1, trim: 1pt)")] * 20)
    for space in range(0, 40, 8):
        pages = typeset(
            SETUP + f"#show: booktabs\n#v({space}pt)\n"
            f"#table(columns: 2, row-gutter: 3pt, toprule(), {body}, bottomrule())"
        )
        for page in pages:
            heights = sorted({round(rule[2], 1) for rule in page["rules"]})
            # More than the gutter.
            assert min(b - a for a, b in pairwise(heights)) > 5


def test_a_rule_below_a_broken_row_is_drawn_once(typeset):
    long = r" \ ".join("x" * 20)
    pages = typeset(
        SETUP
        + f"#show: booktabs\n#table(columns: 2, toprule(), [c], [{long}], midrule(),"
        " [a], [b], midrule(), table.footer([S], [T]), bottomrule())"
    )
    assert len(pages) > 1
    for page in pages[:-1]:
        assert len({round(rule[2], 1) for rule in page["rules"]}) == 3


def test_empty_rows_are_as_high_as_others(typeset):
    heights = []
    for cell in ("[]", "[ ]", "[x]"):
        [page] = typeset(
            SETUP
            + f"#show: booktabs\n#table(columns: 2, toprule(), [a], [b], {cell}, {cell}, midrule(), [c], [d], bottomrule())"
        )
        heights.append([rule[2] for rule in page["rules"]])
    assert heights[0] == heights[1] == pytest.approx(heights[2], abs=0.01)


def test_a_rule_below_a_merged_cell_across_pages(typeset):
    pages = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 2, toprule(), table.cell(rowspan: 30)[a], ..range(30).map(i => [#i]),"
        ' cmidrule(0, 1, trim: "r"), cmidrule(1, 2, trim: "l"), [c], [d], bottomrule())'
    )
    assert len(pages) == 2
    assert [len(page["rules"]) for page in pages] == [2, 4]


def test_a_trim_longer_than_the_rule_leaves_nothing(typeset):
    [page] = typeset(
        SETUP
        + "#show: booktabs\n#table(columns: 2, toprule(), [a], [b], cmidrule(0, 1, trim: 2cm), [c], [d], bottomrule())"
    )
    assert len(page["rules"]) == 2


@pytest.mark.parametrize("setting", ["dir: rtl", 'lang: "ar"'])
@pytest.mark.parametrize("gutter", ["0pt", "7pt"])
def test_right_to_left_tables_are_mirrored(setting, gutter, typeset):
    def lines(setting):
        [page] = typeset(
            SETUP + f"#show: booktabs\n#set text({setting})\n#place(top + left,"
            f" table(columns: (1cm, 2cm, 3cm), column-gutter: {gutter}, {RULES}))"
        )
        return page["rules"], page["verticals"]

    (rules, verticals), (plain_rules, plain_verticals) = lines(setting), lines("")
    left, right = plain_rules[0][:2]
    mirrored = [
        [left + right - x1, left + right - x0, *r] for x0, x1, *r in plain_rules
    ]
    for ours, theirs in zip(
        sorted(rules, key=lambda r: (r[2], r[0])),
        sorted(mirrored, key=lambda r: (r[2], r[0])),
        strict=True,
    ):
        assert ours == pytest.approx(theirs, abs=TOLERANCE)
    for ours, (x, *rest) in zip(verticals, plain_verticals, strict=True):
        assert ours == pytest.approx([left + right - x, *rest], abs=TOLERANCE)


def test_percentage_insets(typeset):
    [page] = typeset(
        SETUP
        + "#show: booktabs\n#block(width: 100pt, table(columns: (1fr, 1fr), inset: (left: 10%, right: 20%, y: 4pt),"
        " table.vline(x: 1), toprule(), [a], [b], cmidrule(0, 1, trim: 5pt), [c], [d], [e], [f],"
        " midrule(), [g], [h], bottomrule()))"
    )
    trimmed = page["rules"][1]
    assert trimmed[:2] == pytest.approx([5, 45], abs=TOLERANCE)
    assert [line[0] for line in page["verticals"]] == pytest.approx([50, 50], abs=0.02)


def assert_rule_beside_numbers(page):
    for text, x, y in page["words"]:
        if text.isdigit():
            assert any(
                x - 10 < line < x and y0 < y - 3 < y1
                for line, y0, y1, _ in page["verticals"]
            ), text


@pytest.mark.parametrize("place", ["", "#show: columns.with(3)"])
def test_vertical_rules_continue_when_a_row_breaks(place, typeset):
    lines = r"[#range(40).map(i => [#i]).join(linebreak())]"
    pages = typeset(
        SETUP
        + f"#show: booktabs\n{place}\n#table(columns: 2, table.vline(x: 1), toprule(),"
        f" table.header([A], [B]), midrule(), [k], {lines}, midrule(), [x], [y], bottomrule())"
    )
    assert place or len(pages) > 1
    for page in pages:
        assert_rule_beside_numbers(page)
        columns = {round(x) for x, *_ in page["verticals"]}
        assert len(columns) == (3 if place else 1)


# --- Documentation -----------------------------------------------------------


@pytest.mark.parametrize("name", ["README.md", "AGENTS.md"])
def test_documented_examples_compile(name, tmp_path):
    blocks = re.findall(r"```typ\n(.*?)```", (ROOT / name).read_text(), re.DOTALL)
    assert blocks
    for block in blocks:
        body = re.sub(r'#import "@preview/tabsbook:[\d.]+".*\n', "", block)
        setup = "" if "#show: booktabs" in body else "#show: booktabs\n"
        result = run('#import "/lib.typ": *\n' + setup + body, tmp_path / "out.pdf")
        assert result.returncode == 0, result.stderr


def test_readme_comparison_shows_the_code_in_the_images():
    sources = [p.read_text() for p in (ROOT / "docs/stations").iterdir()]
    blocks = re.findall(
        r"```(?:typst|tex)\n(.*?)```", (ROOT / "README.md").read_text(), re.DOTALL
    )
    assert len(blocks) == 3
    for block in blocks:
        assert any(block in source for source in sources), block


def test_readme_comparison_has_the_measured_numbers():
    measured = json.loads((ROOT / "docs/stations/measurements.json").read_text())
    readme = (ROOT / "README.md").read_text()

    def row(label, key, form):
        names = ("latex", "tabsbook", "typst", "booktyps")
        values = [measured[name].get(key) for name in names]
        cells = ["–" if value is None else form.format(value) for value in values]
        return f"| **{label}** | {' | '.join(cells)}"

    assert row("Distance between rows", "row", "{:.1f}pt") in readme
    assert row("Height of this table", "height", "{:.1f}pt") in readme
    assert row("Rows in HTML export", "html-rows", "{}") in readme


def test_measured_numbers_are_up_to_date(typeset):
    measured = json.loads((ROOT / "docs/stations/measurements.json").read_text())
    [page] = typeset(SETUP + '#include "/docs/stations/tabsbook.typ"')
    assert page["rules"][-1][2] == pytest.approx(
        measured["tabsbook"]["height"], abs=0.06
    )


# --- Tagged PDF --------------------------------------------------------------

PLAIN_ROWS = (
    "toprule(), table.header([H], [I]), midrule(), [a], [b], [c], [d], bottomrule()"
)
UA_TABLES = {
    "rules": f"table(columns: 2, {PLAIN_ROWS})",
    "trimmed and vertical": "table(columns: 2, table.vline(x: 1), toprule(), table.header([H], [I]),"
    ' cmidrule(0, 1, trim: "r"), [a], [b], cmidrule(1, 2, trim: "l"), [c], [d], bottomrule())',
    "merged cells": "table(columns: 2, toprule(), table.header([H], [I]), midrule(),"
    " table.cell(rowspan: 2)[a], [b], [c], midrule(), table.cell(rowspan: 2)[d], [e], [f], bottomrule())",
    "column gutter": f"table(columns: 2, column-gutter: 6pt, {PLAIN_ROWS})",
    "row gutter": f"table(columns: 2, row-gutter: 6pt, {PLAIN_ROWS})",
    "no strokes": f"table(columns: 2, stroke: none, {PLAIN_ROWS})",
    "figure": f"figure(caption: [C], table(columns: 2, {PLAIN_ROWS}))",
    "small": f"text(0.7em, table(columns: 2, {PLAIN_ROWS}))",
    "nested": "table(columns: 2, toprule(), [x], table(columns: 2, table.vline(x: 1),"
    f" {PLAIN_ROWS}), midrule(), [y], [z], bottomrule())",
    "pages": "table(columns: 2, toprule(), table.header([H], [I]), midrule(),"
    " ..range(90).map(i => [#i]), midrule(), table.footer([F], [G]), bottomrule())",
}


@pytest.mark.parametrize("options", ["", ".with(..typst-spacing)"])
@pytest.mark.parametrize("table", UA_TABLES.values(), ids=UA_TABLES)
def test_exports_accessible_pdf(table, options, tmp_path):
    source = f'#set document(title: "T")\n#show: booktabs{options}\n#{table}'
    result = run(SETUP + source, tmp_path / "out.pdf", "--pdf-standard", "ua-1")
    assert result.returncode == 0, result.stderr
    assert not result.stderr


def test_tags_describe_the_table_once(tmp_path):
    source = f"#show: booktabs\n#{UA_TABLES['trimmed and vertical']}"
    assert not run(SETUP + source, tmp_path / "out.pdf").stderr
    with pdfplumber.open(tmp_path / "out.pdf") as document:
        tree = json.dumps(document.structure_tree, default=str)
    counts = {
        tag: tree.count(f'"type": "{tag}"') for tag in ("Table", "TR", "TH", "TD")
    }
    assert counts == {"Table": 1, "TR": 3, "TH": 2, "TD": 4}


def test_the_inner_of_two_scopes_counts(typeset):
    table = f"table(columns: 2, {PLAIN_ROWS})"
    [expected] = typeset(SETUP + f"#show: booktabs.with(heavy: 2pt)\n#{table}")
    [page] = typeset(
        SETUP + f"#show: booktabs\n#show: booktabs.with(heavy: 2pt)\n#{table}"
    )
    assert page["rules"] == expected["rules"]


def test_tables_in_a_table_with_a_stroked_cell_get_no_grid(typeset):
    inner = "table(columns: 1, [x], midrule(), [y])"
    [page] = typeset(
        SETUP
        + f"#show: booktabs\n#table(columns: 2, toprule(), {inner}, table.cell(stroke: red)[d])"
    )
    assert len(page["verticals"]) == 2  # of the cell


def test_wrapping_rules_after_booktabs_apply_once(typeset):
    [page] = typeset(
        SETUP + "#show: booktabs\n#show table: it => { it; [once] }\n"
        f"#table(columns: 2, {PLAIN_ROWS})"
    )
    assert [word[0] for word in page["words"]].count("once") == 1
