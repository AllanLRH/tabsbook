// docs/comparison.pdf. Built by `just docs`, which also makes the LaTeX tables.
#import "/lib.typ": *
#import "@preview/booktyps:0.1.1" as booktyps

#set document(title: "tabsbook compared", author: "Allan L. R. Hansen")
#set page(paper: "a4", margin: (x: 20mm, y: 18mm), numbering: "1")
#set text(font: "New Computer Modern", size: 10pt, lang: "en")
#set par(justify: true)
#set heading(numbering: "1.1")
#show heading: set block(above: 1.6em, below: 0.9em)
#show link: set text(blue.darken(30%))
#show raw.where(block: true): it => block(
  width: 100%, fill: luma(96%), inset: 7pt, radius: 2pt, text(size: 7.2pt, it),
)
#show table: set par(justify: false)
#show figure: set block(above: 1.6em, below: 1.6em)
#show figure.where(kind: table): set figure.caption(position: top)

// Written by docs/measure.py.
#let measured = json("stations/measurements.json")
#let one-decimal(value) = { let text = str(value); if "." in text { text } else { text + ".0" } }
#let red-ink = red
#let latex(name) = context {
  // LaTeX's 1pt is a little smaller than Typst's.
  let path = "/tests/out/" + name + ".pdf"
  image(path, width: measure(image(path)).width * 72.27 / 72)
}
#let code(name, lang: "typ") = raw(
  read("stations/" + name).replace("/lib.typ", "@preview/tabsbook:0.1.0").trim(), lang: lang, block: true,
)
// The table on top of LaTeX's in red, with the middle of both top rules aligned.
#let overlay(table) = block({
  place(top + left, dy: -0.4pt, latex("latex-red"))
  table
})
#let label-above(name, body) = block(breakable: false, { block(below: 6pt, strong(name)); body })

#align(center)[
  #text(17pt, strong[tabsbook compared])

  The same tables in LaTeX booktabs, tabsbook, plain Typst and booktyps
]
#v(1em)

This document goes with the #link("https://github.com/typst/typst")[Typst] package tabsbook 0.1.0. It was made with Typst #sys.version, booktyps 0.1.1 and Tectonic 0.17.0. All tables are real output: the Typst ones are set by this document, and the LaTeX ones are included as PDF. The text is 10pt Computer Modern throughout.

In short:

- *tabsbook* has LaTeX's commands and matches its spacing.
- *Plain Typst* can draw every rule, but adds no space around them and can't cut their ends.
- *booktyps* needs the least typing. Its spacing differs from LaTeX's until you tune it, and it can't trim rules.

= One table, four ways

Small rules under _Morning_ and _Evening_ group the columns, and extra space sets the mean apart. The two groups are where the four differ most.

#label-above[LaTeX booktabs][
  #latex("latex")
  #code("latex.tex", lang: "tex")
]

#label-above[tabsbook][
  #include "stations/tabsbook.typ"
  #code("tabsbook.typ")
  The commands go where LaTeX has them. Columns count from 0 and the end is not included, so `\cmidrule(lr){2-3}` is `cmidrule(1, 3, trim: "lr")`.
]

#label-above[Plain Typst][
  #include "stations/typst.typ"
  #code("typst.typ")
  The weights are those of booktabs, but have to be written out each time. The two group rules touch and look like one. The rules get no space of their own, and _Mean_ is not set apart (see @between).
]

#label-above[booktyps][
  #include "stations/booktyps.typ"
  #code("booktyps.typ")
  The top, header and bottom rules come from the table's structure, so only the group rules are written. They touch here too: booktyps has no setting for trimming. Its own grouped-header example puts an empty column between the groups instead.
]

= On top of LaTeX

Each Typst table in black, over the LaTeX one in #text(red-ink)[red]. Where red shows, they differ.

#label-above[tabsbook][#overlay(include "stations/tabsbook.typ")]
#v(8mm)
#label-above[Plain Typst][#overlay(include "stations/typst.typ")]
#v(8mm)
#label-above[booktyps, default settings][#overlay(include "stations/booktyps.typ")]
#v(8mm)
#label-above[booktyps, tuned to LaTeX's spacing][#overlay(include "stations/booktyps-tuned.typ")]

The last one uses the settings from booktyps' own example of the booktabs manual's table:

```typ
#set table(inset: (x: 6pt, y: 2.7pt))
#show table: booktabs.with(rule-inset: (top: 0.172em, bottom: 0.279em))
```

That brings it close. What remains is mostly the untrimmed rules and the missing space above _Mean_.

#show: booktabs

#figure(
  caption: [Measurements of the tables above, in Typst points. Distances to text are from its baseline.],
  table(
    columns: 6,
    align: (left, right, right, right, right, right),
    toprule(),
    table.header(
      [], [], [], table.cell(colspan: 2, align: center)[Around the `midrule`], [],
      cmidrule(3, 5, trim: "lr"),
      [], [Height], [Row to row], [Text to rule], [Rule to text], [_Skagen_ to _Mean_],
    ),
    midrule(),
    ..(
      ([LaTeX booktabs], "latex"),
      ([tabsbook], "tabsbook"),
      ([Plain Typst], "typst"),
      ([booktyps], "booktyps"),
      ([booktyps, tuned], "booktyps-tuned"),
    ).map(((name, key)) => (
      name, ..("height", "row", "above-midrule", "below-midrule", "mean").map(what => one-decimal(measured.at(key).at(what))),
    )).flatten(),
    bottomrule(),
  ),
)

Plain Typst's rows are #calc.round(100 * (measured.typst.row / measured.latex.row - 1))% further apart than LaTeX's. Space around a rule only stands out when rows are close together, which is why tabsbook changes the row height too. If you prefer Typst's rows, the `typst-spacing` preset scales the space around rules by the same factor, so that the proportions stay LaTeX's. The table on the right has only the row height changed:

#include "spacing.typ"

#pagebreak(weak: true)
= Rules under groups

The place where the two groups meet, three times as large:

// `middle` is where the two groups meet, measured from the left of the table.
#let zoom(middle, table) = layout(size => box(width: 100%, height: 41mm, clip: true, place(
  dx: size.width / 2 - 3 * middle, dy: 1mm,
  scale(300%, origin: top + left, box(width: 120mm, table)),
)))
#block(breakable: false, grid(
  columns: (1fr, 1fr),
  gutter: 6mm,
  ..(
    ([LaTeX booktabs], 170pt, latex("latex")),
    ([tabsbook], 170pt, include "stations/tabsbook.typ"),
    ([Plain Typst], 164pt, include "stations/typst.typ"),
    ([booktyps], 164pt, include "stations/booktyps.typ"),
  ).map(((name, middle, table)) => label-above(name, zoom(middle, table)))
))

`trim` follows LaTeX's `(l)`, `(r)` and `(lr)`, and takes lengths as well:

#let trims = table(
  columns: 4,
  toprule(),
  [`none`], [`"r"`], [`"lr"`], [`(left: 1em)`],
  cmidrule(0, 1), cmidrule(1, 2, trim: "r"), cmidrule(2, 3, trim: "lr"), cmidrule(3, 4, trim: (left: 1em)),
  [no trim], [right end], [both ends], [own length],
  bottomrule(),
)
#align(center, trims)

= Space between rows <between>

LaTeX's `\addlinespace` is `addlinespace()` in tabsbook. The others have no command for it, but a `row-gutter` does the same. It needs an entry for every row up to the gap, so it has to be changed when rows are added above.

#let data = ([Emu], [40], [Wren], [1], [Sum], [41])
#grid(
  columns: (1fr, 1fr, 1fr),
  gutter: 5mm,
  label-above[tabsbook][
    #table(columns: 2, toprule(), table.header([Bird], [kg]), midrule(), ..data.slice(0, 4), addlinespace(), ..data.slice(4), bottomrule())
    ```typ
    [Wren], [1],
    addlinespace(),
    [Sum], [41],
    ```
  ],
  label-above[Plain Typst][
    #table(columns: 2, stroke: none, row-gutter: (0pt, 0pt, 5pt, 0pt), table.hline(stroke: 0.08em), table.header([Bird], [kg]), table.hline(stroke: 0.05em), ..data, table.hline(stroke: 0.08em))
    ```typ
    row-gutter:
      (0pt, 0pt, 5pt, 0pt),
    ```
  ],
  label-above[booktyps][
    #[
      #show table: booktyps.booktabs
      #table(columns: 2, row-gutter: (0pt, 0pt, 5pt, 0pt), table.header([Bird], [kg]), ..data)
    ]
    ```typ
    row-gutter:
      (0pt, 0pt, 5pt, 0pt),
    ```
  ],
)

#pagebreak(weak: true)
= Vertical rules

The booktabs manual advises never to use them. If you do, use Typst's `table.vline`. LaTeX interrupts it at every horizontal rule, and tabsbook does the same with the same space:

#grid(
  columns: (1fr, 1fr, 1fr, 1fr),
  gutter: 5mm,
  label-above[LaTeX booktabs][#latex("vertical-rule")],
  label-above[tabsbook][
    #table(columns: 2, table.vline(x: 1), toprule(), table.header([Bird], [kg]), midrule(), ..data, bottomrule())
  ],
  label-above[Plain Typst][
    #table(columns: 2, stroke: none, table.vline(x: 1, stroke: 0.04em), table.hline(stroke: 0.08em), table.header([Bird], [kg]), table.hline(stroke: 0.05em), ..data, table.hline(stroke: 0.08em))
  ],
  label-above[booktyps][
    #show table: booktyps.booktabs
    #table(columns: 2, table.vline(x: 1), table.header([Bird], [kg]), ..data)
  ],
)

In tabsbook and booktyps, a vertical rule that is heavier than the horizontal one runs through and breaks that instead. Here it is 1.2pt:

#grid(
  columns: (1fr, 1fr, 1fr, 1fr),
  gutter: 5mm,
  [],
  label-above[tabsbook][
    #table(columns: 2, table.vline(x: 1, stroke: 1.2pt), toprule(), table.header([Bird], [kg]), midrule(), ..data, bottomrule())
  ],
  label-above[Plain Typst][
    #table(columns: 2, stroke: none, table.vline(x: 1, stroke: 1.2pt), table.hline(stroke: 0.08em), table.header([Bird], [kg]), table.hline(stroke: 0.05em), ..data, table.hline(stroke: 0.08em))
  ],
  label-above[booktyps][
    #show table: booktyps.booktabs
    #table(columns: 2, table.vline(x: 1, stroke: 1.2pt), table.header([Bird], [kg]), ..data)
  ],
)

= Long tables

All three Typst versions break across pages, repeat the header with its rule, and close each part with the bottom rule. LaTeX needs the `longtable` package for this. Here a tabsbook table runs through three columns:

#block(height: 32mm, breakable: false, columns(3, table(
  columns: 2,
  align: (left, right),
  toprule(),
  table.header([Number], [Square]),
  midrule(),
  ..range(1, 13).map(n => ([#n], [#(n * n)])).flatten(),
  bottomrule(),
)))

= Tall content

LaTeX makes a row taller when its content is. Typst gives inline maths only the height of a line of text and lets the rest stick out, which low rows have no space for. tabsbook therefore measures inline maths and makes the whole row taller where LaTeX would.

#let fractions = ([gyp], $display(a/b)$, [yes], $display(c/d)$, [no], $x_i^2$)
#grid(
  columns: (1fr, 1fr, 1fr, 1fr),
  gutter: 5mm,
  label-above[LaTeX booktabs][#latex("fractions")],
  label-above[tabsbook][
    #table(columns: 2, toprule(), table.header([Name], [Value]), midrule(), ..fractions, bottomrule())
  ],
  label-above[Plain Typst][
    #table(columns: 2, stroke: none, table.hline(stroke: 0.08em), table.header([Name], [Value]), table.hline(stroke: 0.05em), ..fractions, table.hline(stroke: 0.08em))
  ],
  label-above[booktyps][
    #show table: booktyps.booktabs
    #table(columns: 2, table.header([Name], [Value]), ..fractions)
  ],
)

As in LaTeX, neighbouring fractions then just touch. Put `addlinespace()` between the rows for more air. In maths taller than about two lines, such as a column vector, the text beside it sits higher than in LaTeX. `align: horizon` centres it.

#pagebreak(weak: true)
= HTML

Typst's HTML export is experimental. The table in section 1 has #measured.tabsbook.html-rows rows:

#figure(
  caption: [Rows and cells in the exported HTML],
  table(
    columns: 3,
    align: (left, right, right),
    toprule(),
    table.header([], [`<tr>`], [`<th>` and `<td>`]),
    midrule(),
    ..(([tabsbook], "tabsbook"), ([Plain Typst], "typst"), ([booktyps], "booktyps")).map(((name, key)) => (
      name, ..("html-rows", "html-cells").map(what => str(measured.at(key).at(what))),
    )).flatten(),
    bottomrule(),
  ),
)

booktyps makes its space out of extra rows, which are exported as empty ones that a screen reader may announce. tabsbook puts the space inside the cells. None of them exports the rules themselves, so style those with CSS.

= Feature by feature

#figure(
  caption: [What each one offers],
  table(
    columns: (auto, 1fr, 1fr, 1fr, 1fr),
    align: left,
    toprule(),
    table.header([], [LaTeX booktabs], [tabsbook], [Plain Typst], [booktyps]),
    midrule(),
    [Rules], [Commands], [Commands], [`table.hline`], [From structure, plus `table.hline`],
    [Setup], [`\usepackage`], [Import and `#show`], [None], [Import and `#show`],
    addlinespace(),
    [Space around rules], [More below], [As LaTeX], [None added], [Equal, adjustable],
    [Row height], [LaTeX's], [LaTeX's], [Typst's], [Typst's],
    [Rows fit tall inline maths], [Yes], [Yes], [Partly], [Partly],
    [Trimmed rules], [Yes], [Yes], [No], [No],
    [Extra space between rows], [`\addlinespace`], [`addlinespace`], [`row-gutter`], [`row-gutter`],
    addlinespace(),
    [Vertical rules], [Leave gaps], [Thinner one breaks], [Cross], [Thinner one breaks],
    [Page breaks], [`longtable`], [Yes], [Yes], [Yes],
    [Two rules in a row], [Drawn], [Error], [Last one drawn], [First one drawn],
    bottomrule(),
  ),
)

= Which one to use

- *tabsbook:* you know booktabs, are converting LaTeX tables, or want grouped columns with separate rules.
- *Plain Typst:* the table is small, or you want no packages.
- *booktyps:* you want the look without writing commands.
