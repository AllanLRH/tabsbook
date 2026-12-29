# tabsbook for coding agents

Two parts: using the package in a document, and changing the package itself.

## Using tabsbook

Complete template:

```typ
#import "@preview/tabsbook:0.1.0": *
#show: booktabs // once, before the first table; required

#figure(
  caption: [Body mass by species.],
  table(
    columns: 3,
    align: (left, right, right),
    toprule(),
    table.header([Species], [Mass (kg)], [Count]),
    midrule(),
    [Emu], [40.0], [12],
    [Wren], [0.009], [3],
    bottomrule(),
  ),
)
```

If the `@preview` import isn't found, the package is unpublished: use `@local/tabsbook:0.1.0` after `just install`.

### API

- `toprule(stroke: auto, above: auto, below: auto)`; same for `midrule` and `bottomrule`
- `cmidrule(start, end, trim: none, stroke: auto, above: auto, below: auto)`
  - `trim`: `none`, `"l"`, `"r"`, `"lr"`, a length, or `(left: .., right: ..)`
- `addlinespace()` or `addlinespace(length)`
- `booktabs.with(heavy, light, thin, vertical, above-rule, below-rule, above-top, below-bottom, cmidrule-trim, line-space, inset)`, all named
- `booktabs.with(..typst-spacing)`: Typst's taller rows, with the rule spacing scaled to match. Use it when the user wants a roomier table or Typst's usual look, not `inset: 5pt` alone

### Rules to follow

1. Call the commands as direct children of `table`, `table.header` or `table.footer`, between complete rows. Never wrap them in `[..]` or `table.cell`.
2. `cmidrule` columns are 0-based and end-exclusive. LaTeX `\cmidrule(lr){a-b}` becomes `cmidrule(a - 1, b, trim: "lr")`.
3. Put column headings in `table.header(..)`. It repeats on each page and gives accessible output.
4. Don't set `stroke` on the table: it is ignored. Don't add an `inset` to imitate LaTeX: that is the default. For Typst's row height, use `typst-spacing`.
5. Don't put two full-width rules between the same rows. It is an error.
6. A column spanned with `table.cell(colspan: n)` still needs the rest of its row: add `[]` for empty cells.
7. Avoid vertical rules. If asked for one, use `table.vline(x: 1)` as a direct child of `table`; it stops short of heavier or equal horizontal rules and breaks thinner ones.
8. Put `#show table: it => ..` rules that wrap the table before `#show: booktabs`, or they may apply twice. `#show table: set ..` works anywhere.
9. Style, from the booktabs manual: no vertical rules, no double rules, units in the heading, `0.1` rather than `.1`.

### Converting from LaTeX

| LaTeX | Typst |
|---|---|
| `\begin{tabular}{lrr}` | `table(columns: 3, align: (left, right, right), ..)` |
| `a & b & c \\` | `[a], [b], [c],` |
| `\multicolumn{2}{c}{G}` | `table.cell(colspan: 2, align: center)[G]` |
| `\multirow{2}{*}{G}` | `table.cell(rowspan: 2, align: horizon)[G]`; leave the covered cells out |
| `\specialrule{w}{a}{b}` | `midrule(stroke: w, above: a, below: b)` |
| `\setlength\heavyrulewidth{1pt}` | `#show: booktabs.with(heavy: 1pt)` |
| `\morecmidrules`, `\midrule\midrule` | Not supported |

### Errors

| Message contains | Fix |
|---|---|
| `two rules between the same rows` | Remove one, or put the missing row between them |
| `starts or ends inside a merged cell` | Change `start`/`end` to match a cell edge in the row above or below |
| `in a table with n columns` | `end` is too large; check rule 2 |
| `use a length` | Replace the `fr` or `%` `column-gutter` |
| `table (Table) may not contain table (Table)` | The table had to be rebuilt, which PDF/UA-1 doesn't allow. The README lists what causes it under "Accessible PDFs": remove that, such as a cell's `stroke` |

No error, but the table has a grid or lacks spacing: `#show: booktabs` is missing or comes after the table.

## Changing tabsbook

- `lib.typ`: the public commands. Each returns a `table.hline` whose label carries its settings as JSON.
- `src/`: the show rule that replaces them. `rebuild.typ` has the show rule itself, goes through all steps and lists what the other files do:
  - `read.typ` finds the position of every cell and marker, and `breaks.typ` the page breaks.
  - `horizontal.typ` and `vertical.typ` decide on the space, and who draws each rule: Typst or the cells.
  - `insets.typ` and `maths.typ` work out the space that cells have without rules.
  - `strokes.typ` lets Typst draw rules on the original table. `cells.typ` and `draw.typ` do the rest.
  - `common.typ` has small helpers. It imports nothing.
- Names that start with `_` are only used in their own file.
- `tests/fuzz.py`: checks on random tables.
- `tests/cases/*.tex` and `*.typ`: the same table in both languages. `tests/reference/*.json`: measurements of the LaTeX output, committed.

Run `just test` after every change, and `just compare <name>` to look at a case. After adding or changing a `.tex` file, run `just reference`. After changing spacing or `docs/`, run `just docs`, which also writes `docs/stations/measurements.json`; a test compares it with the README. Never edit the JSON by hand or loosen the tolerance to make a test pass.

After changing `src/`, also run `just fuzz`. It checks 100 random tables: against Typst's own, and for doubled rules and lost text. A failure prints the number of its case and the paths of its sources in `tests/out/fuzz/`; `just fuzz <number>` repeats that case. The number only stands for the same table as long as `tests/fuzz.py` stays the same, so keep the source, and add a small version of it to `tests/test_tabsbook.py` with the fix.

Design decisions that look odd but matter:

- **Markers are `table.hline`s.** Typst checks the table's grid before show rules run, so a marker that takes up a cell breaks valid tables.
- **Space goes into cell insets, not extra rows.** Extra rows would show up in HTML and to screen readers.
- **`_place` in `read.typ` copies Typst's cell placement.** If Typst changes it, `test_rebuilding_keeps_the_layout` should fail.
- **Rules next to a header or footer are drawn inside its cells**, so the rule and its spacing repeat on every page.
- **Tall inline maths is measured and its height added to the insets of the whole row.** Typst lets maths stick out of its line, and aligns cells by their tops. Growing one cell would move it off the row's baseline.
- **Vertical rules are drawn in the cells next to a horizontal rule**, and by Typst in all other rows. A cell can't ask for its height, so `_draw-upright` finds it from the positions of marks it places. Rows that break across pages are found the same way and left to Typst.
- **`find-breaks` finds page and column breaks** from the marks of the rows next to a rule. A rule at a break moves to the end of the page or goes, or it would double the one of the repeated header or footer. `just fuzz` is the best way to check changes here.
- **Rules are drawn around a cell by a `show table.cell` rule, not in its body.** Packages such as `zero` read the body to align numbers. Cells that contain a `place` still get them in the body. The cell or body is wrapped in a `pad`. Otherwise its text would become a paragraph, with first-line indent and `show par` rules.
- **`outline.depth` says which table a cell belongs to.** The rule above also sees the cells of nested tables, and those that other show rules make. The property is inherited, readable and of no use in a cell.
- **`show table.cell: set block(..bare)`** keeps the document's block settings away from what is drawn in cells. The body of a cell gets them back. Figures set `breakable: false`, so without this their rules end up at the bottom of the page.
- **`rebuild` measures whether a rule changes the text size of tables**, and whether that has happened yet. The rebuilt table goes through the document's `show table` rules again, and `set text(0.8em)` would count twice.
- **A rule above a sub-header (`level: 2`) belongs to the row before it.** The sub-header is repeated right below the main one, whose rule it would double. A same-level header takes the place of the first, so it keeps its rule's space.
- **Every query is bounded by the table** (`tabsbook:done`), or a document with many tables gets slow. Compare locations directly: their `repr` is the same for all.
- **The original table is laid out where possible, not a rebuilt one.** Typst tags the original before any show rule runs, so a new table would be tagged inside it. A show rule can't change the lines of the original either. So `rebuild` publishes the strokes its cells need as a "plan" (`tabsbook:plan`), and `with-plans`, around the whole document, sets them in the next round of layout. `cell-strokes` returns `none` if strokes of cells can't draw the rules; then the table is rebuilt.
- **Markers start at column `nowhere`.** Typst would let them hide the strokes of the cells on their line.
- **Everything has to settle in five rounds of layout.** That's why the first round already uses the original, and why its location identifies a table: `here()` changes with the strokes.
- **`outline.depth` is odd in a table that `rebuild` has been at**, original or new. An outer `show: booktabs` leaves it alone. In a show rule, `return it` drops the `set` rules before it, this one too.
- **No closures in loops over cells, and no big arguments for functions called there.** Typst hashes all of both each time, which made big tables four times slower. That is why `cell-functions` makes its functions once for each table, and why `_place` is one long function.
