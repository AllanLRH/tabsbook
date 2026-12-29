// The two looks side by side, for the README image and the PDF.
#import "/lib.typ": *

#let example = table(
  columns: 3,
  align: (left, right, right),
  toprule(),
  table.header(
    [], table.cell(colspan: 2, align: center)[Morning],
    cmidrule(1, 3, trim: "lr"),
    [Station], [°C], [m/s],
  ),
  midrule(),
  [Aarhus], [4.1], [6.3],
  [Odense], [4.6], [5.2],
  [Skagen], [5.0], [9.8],
  addlinespace(),
  [Mean], [4.6], [7.1],
  bottomrule(),
)
#let look(name, ..options) = {
  show: booktabs.with(..options)
  block(below: 7pt, text(8pt, name))
  example
}

#grid(
  columns: 3,
  column-gutter: 7mm,
  look(`booktabs`),
  look(`booktabs.with(..typst-spacing)`, ..typst-spacing),
  look(`booktabs.with(inset: 5pt)`, inset: 5pt),
)
