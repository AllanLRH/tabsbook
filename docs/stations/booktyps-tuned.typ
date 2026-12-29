#import "@preview/booktyps:0.1.1": booktabs
#set table(inset: (x: 6pt, y: 2.7pt))
#show table: booktabs.with(rule-inset: (top: 0.172em, bottom: 0.279em))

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
