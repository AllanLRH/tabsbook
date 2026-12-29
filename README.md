# tabsbook

Publication-quality tables for [Typst](https://typst.app), with the commands and spacing of LaTeX's [booktabs](https://ctan.org/pkg/booktabs). You write ordinary `table(..)` calls and put the rules where you want them.

![A table with grouped columns](docs/example.png)

```typ
#import "@preview/tabsbook:0.1.0": *
#show: booktabs

#table(
  columns: 5,
  align: (left, right, right, right, right),
  toprule(),
  table.header(
    [], table.cell(colspan: 2, align: center)[Morning], table.cell(colspan: 2, align: center)[Evening],
    cmidrule(1, 3, trim: "lr"), cmidrule(3, 5, trim: "lr"),
    [Station], [Temp. (°C)], [Wind (m/s)], [Temp. (°C)], [Wind (m/s)],
  ),
  midrule(),
  [Aarhus], [4.1], [6.3], [2.8], [5.0],
  [Odense], [4.6], [5.2], [3.1], [4.4],
  [Skagen], [5.0], [9.8], [4.7], [11.2],
  addlinespace(),
  [Mean], [4.6], [7.1], [3.5], [6.9],
  bottomrule(),
)
```

`#show: booktabs` is needed once, before the first table. Tables that use none of the commands are left alone.

> tabsbook is not on Typst Universe yet. Until it is, run `just install` in this repository and import `@local/tabsbook:0.1.0`.

## Compared with LaTeX, plain Typst and booktyps

The table above, set four ways:

![The same table in LaTeX booktabs, tabsbook, plain Typst and booktyps](docs/comparison.png)

| | LaTeX booktabs | tabsbook | Plain Typst | [booktyps](https://typst.app/universe/package/booktyps) 0.1.1 |
|---|---|---|---|---|
| **Rules come from** | Commands | Commands | `table.hline` | The table's structure, plus `table.hline` |
| **Space around rules** | More below than above | As LaTeX | None added | Equal, adjustable |
| **Neighbouring group rules** | Trimmed with `(lr)` | Trimmed with `trim: "lr"` | Touch | Touch |
| **Space above _Mean_** | `\addlinespace` | `addlinespace()` | `row-gutter` for each row | `row-gutter` for each row |
| **Distance between rows** | 12.0pt | 12.0pt | 16.8pt | 16.8pt |
| **Height of this table** | 92.2pt | 92.2pt | 101.0pt | 117.2pt |
| **Vertical rules** | Leave gaps | Leave gaps; the thinner rule breaks | Cross the others | The thinner rule breaks |
| **Rows in HTML export** | – | 6 | 6 | 12, half of them empty |

Sizes are for 10pt text and default settings. booktyps can be tuned to come close to LaTeX's spacing. It is the better choice if you want to write no commands.

**[docs/comparison.pdf](docs/comparison.pdf)** goes further: each Typst table laid over the LaTeX one, enlarged details, tuned booktyps, page breaks and tall content.

The tabsbook code is at the top of this page. The others:

<details>
<summary>LaTeX booktabs</summary>

```tex
\begin{tabular}{lrrrr}
  \toprule
  & \multicolumn{2}{c}{Morning} & \multicolumn{2}{c}{Evening} \\
  \cmidrule(lr){2-3} \cmidrule(lr){4-5}
  Station & Temp.\ (°C) & Wind (m/s) & Temp.\ (°C) & Wind (m/s) \\
  \midrule
  Aarhus & 4.1 & 6.3 & 2.8 & 5.0 \\
  Odense & 4.6 & 5.2 & 3.1 & 4.4 \\
  Skagen & 5.0 & 9.8 & 4.7 & 11.2 \\
  \addlinespace
  Mean & 4.6 & 7.1 & 3.5 & 6.9 \\
  \bottomrule
\end{tabular}
```

</details>

<details>
<summary>Plain Typst: weights by hand, and the two group rules run together</summary>

```typst
#table(
  columns: 5,
  align: (left, right, right, right, right),
  stroke: none,
  table.hline(stroke: 0.08em),
  table.header(
    [], table.cell(colspan: 2, align: center)[Morning], table.cell(colspan: 2, align: center)[Evening],
    table.hline(start: 1, end: 3, stroke: 0.03em), table.hline(start: 3, end: 5, stroke: 0.03em),
    [Station], [Temp. (°C)], [Wind (m/s)], [Temp. (°C)], [Wind (m/s)],
  ),
  table.hline(stroke: 0.05em),
  [Aarhus], [4.1], [6.3], [2.8], [5.0],
  [Odense], [4.6], [5.2], [3.1], [4.4],
  [Skagen], [5.0], [9.8], [4.7], [11.2],
  [Mean], [4.6], [7.1], [3.5], [6.9],
  table.hline(stroke: 0.08em),
)
```

</details>

<details>
<summary>booktyps: only the group rules are written, and they run together too</summary>

```typst
#import "@preview/booktyps:0.1.1": booktabs
#show table: booktabs

#table(
  columns: 5,
  align: (left, right, right, right, right),
  table.header(
    [], table.cell(colspan: 2, align: center)[Morning], table.cell(colspan: 2, align: center)[Evening],
    table.hline(start: 1, end: 3, stroke: 0.03em), table.hline(start: 3, end: 5, stroke: 0.03em),
    [Station], [Temp. (°C)], [Wind (m/s)], [Temp. (°C)], [Wind (m/s)],
  ),
  [Aarhus], [4.1], [6.3], [2.8], [5.0],
  [Odense], [4.6], [5.2], [3.1], [4.4],
  [Skagen], [5.0], [9.8], [4.7], [11.2],
  [Mean], [4.6], [7.1], [3.5], [6.9],
)
```

</details>

## Commands

| Command | LaTeX | Draws |
|---|---|---|
| `toprule()` | `\toprule` | Heavy rule above the table |
| `midrule()` | `\midrule` | Light rule between headings and data |
| `bottomrule()` | `\bottomrule` | Heavy rule below the table |
| `cmidrule(1, 3)` | `\cmidrule{2-3}` | Thin rule across some columns |
| `cmidrule(1, 3, trim: "lr")` | `\cmidrule(lr){2-3}` | The same, with both ends cut back |
| `addlinespace()`, `addlinespace(1em)` | `\addlinespace`, `\addlinespace[1em]` | Extra space between rows |
| `midrule(stroke: 1pt, above: 2pt, below: 3pt)` | `\specialrule{1pt}{2pt}{3pt}` | A rule with its own weight and spacing |

**Columns count from 0 and the end is not included**, as in Typst's `table.hline`. LaTeX's `{2-3}` is `1, 3`.

- **`stroke`**, **`above`** and **`below`** work on every rule. `stroke` takes a weight, a colour or both: `midrule(stroke: 1pt + red)`.
- **`trim`** takes `"l"`, `"r"` or `"lr"` for the default amount, a length for both ends, or `(left: 1em, right: 2pt)`. In right-to-left tables, left and right are swapped.
- **`cmidrule`s in a row share a line.** Trim them so that neighbours don't run together.
- **`addlinespace` next to a rule replaces** the space the rule would have had on that side.

## Changing the defaults

```typ
#show: booktabs.with(heavy: 1pt, cmidrule-trim: 0.25em, inset: (x: 8pt))
```

| Option | Default | LaTeX | Sets |
|---|---|---|---|
| `heavy` | `0.08em` | `\heavyrulewidth` | `toprule` and `bottomrule` |
| `light` | `0.05em` | `\lightrulewidth` | `midrule` |
| `thin` | `0.03em` | `\cmidrulewidth` | `cmidrule` |
| `vertical` | `0.04em` | `\arrayrulewidth` | `table.vline` without a `stroke` |
| `above-rule` | `0.172em` | `\aboverulesep` | Space above a rule |
| `below-rule` | `0.28em` | `\belowrulesep` | Space below a rule |
| `above-top` | `0pt` | `\abovetopsep` | Space above `toprule` |
| `below-bottom` | `0pt` | `\belowbottomsep` | Space below `bottomrule` |
| `cmidrule-trim` | `0.5em` | `\cmidrulekern` | Default `trim` |
| `line-space` | `0.5em` | `\defaultaddspace` | Default `addlinespace` |
| `inset` | LaTeX's | `\tabcolsep`, `\arraystretch` | Cell padding |

To colour every horizontal rule: `#set table.hline(stroke: red)`.

### LaTeX's look or Typst's

Typst sets rows 1.4 times as far apart as LaTeX. The space around rules stands out less there, so it has to grow with the rows. Pick one of two looks:

```typ
#show: booktabs                         // LaTeX's rows and rules (default)
```

```typ
#show: booktabs.with(..typst-spacing)   // Typst's rows, rules spaced to match
```

![The two looks, and Typst's rows without the matching space around rules](docs/spacing.png)

The third table shows what goes wrong with only the row height changed: the rules and the space above _Mean_ stand out less.

`typst-spacing` is an ordinary dictionary: `(inset: 5pt, above-rule: 0.24em, below-rule: 0.39em, line-space: 0.7em)`. Put your own options after it to change something: `booktabs.with(..typst-spacing, heavy: 1pt)`. For anything in between, set the same four options yourself.

An `inset` on a table or cell still wins, except that `5pt` on a table can't be told apart from Typst's default.

### Outer edges

To align the outer columns with the ends of the rules, like LaTeX's `@{}`, set their outer inset to zero:

```typ
#table(
  columns: 2,
  inset: (x, _) => (left: if x == 0 { 0pt } else { 6pt }, right: if x == 1 { 0pt } else { 6pt }),
  toprule(),
  [Emu], [40 kg],
  [Wren], [9 g],
  bottomrule(),
)
```

## Vertical rules

The booktabs manual advises never using them. If you must, use Typst's own `table.vline`:

```typ
#table(
  columns: 3,
  align: (left, right, right),
  table.vline(x: 1),
  toprule(),
  table.header([Bird], [Mass (kg)], [Count]),
  midrule(),
  [Emu], [40.0], [12],
  [Wren], [0.009], [3],
  bottomrule(),
)
```

- **Where two rules meet, the thinner one breaks.** By default a vertical rule stops short of `toprule`, `midrule` and `bottomrule`, with the same space as in LaTeX, and a `cmidrule` stops short of it.
- **To let it run through a `midrule`**, make it heavier: `table.vline(x: 1, stroke: 1pt)`. If the weights are equal, the vertical rule breaks.
- **`start`, `end` and merged cells** work as in any Typst table.

## Long tables

Tables break across pages without a `longtable`. A `midrule` right after `table.header(..)`, or right before `table.footer(..)`, is repeated with it, along with its spacing. Typst closes a table that continues on the next page with the bottom rule. A rule that falls on the page break itself gives way to that one, if the table has a header or footer to repeat.

## Differences from LaTeX

- **Rule ends:** Typst draws rules that stick out of the table by half their weight at each end (0.4pt for the default `toprule` at 10pt).
- **`cmidrule` followed by `addlinespace`:** the space is replaced, as the booktabs manual describes. LaTeX adds the two together.
- **`cmidrule`s of different weights** between the same rows line up by their centres. In LaTeX, their upper edges line up.
- **Double rules** and `\morecmidrules` are left out, on the booktabs manual's own advice. Two full rules in a row are an error.
- **The table's `stroke`** is ignored in tables that use the commands. Use the rules, `table.hline` or a cell's `stroke`.
- **Vertical rules** are only interrupted by rules that reach them. LaTeX also interrupts them at `\addlinespace` and beside a `\cmidrule`. In a row that itself splits across pages, they run up to the horizontal rules without the space.
- **Tall inline maths** makes the row taller, as in LaTeX. Beside maths of more than about two lines, text sits higher than in LaTeX. `align: horizon` centres it.
- **`em`, not `ex`:** the default spacing assumes an x-height of 0.43em, that of Computer Modern.

## Your own show rules for tables

`#show table: set text(0.8em)` and other `set` rules work anywhere. Put rules that add something to a table before `#show: booktabs`. After it, a table that has to be [rebuilt](#accessible-pdfs) gets this frame twice:

```typ
#show table: it => block(stroke: 1pt, inset: 3pt, it)
#show: booktabs
```

## Accessible PDFs

Typst tags its PDFs for screen readers. Tables that use the commands are tagged like any other table, and can be exported with `--pdf-standard ua-1`.

A few tables can't be drawn without rebuilding them. They look right, but their tags are inside those of a second table, and `ua-1` fails with "table (Table) may not contain table (Table)". These are tables with:

- a cell with its own `stroke`, or a `table.vline` with its own `start` or `end`
- a `column-gutter` or `stroke: none`, if the table breaks across pages
- a `row-gutter`, together with vertical rules or a header or footer with a fill
- a `cmidrule` that starts or ends inside merged cells both above and below it
- a rule between merged cells of which one breaks across pages

So do identical tables at different text sizes, and documents that give all blocks an inset or a frame with `set block(..)`.

## Other packages

[booktyps](https://typst.app/universe/package/booktyps) is [compared above](#compared-with-latex-plain-typst-and-booktyps). [booktabs](https://typst.app/universe/package/booktabs) has the rule commands without the spacing.

To align numbers at the decimal point, use [zero](https://typst.app/universe/package/zero) or [pillar](https://typst.app/universe/package/pillar). The rule commands work inside `ztable(..)` and `pillar.table(..)`. With dozens of zero tables that break across pages, Typst can warn that the document "did not converge".

## Development

`just` lists the commands. `just test` needs Typst and [uv](https://docs.astral.sh/uv/). `just reference` rebuilds the LaTeX measurements the tests compare with, and also needs [mise](https://mise.jdx.dev), which fetches Tectonic. `just docs` rebuilds the images and the PDF, and needs mise too. See [AGENTS.md](AGENTS.md) for how the code works.

MIT licensed. The design is Simon Fear's; no LaTeX booktabs code is used.
