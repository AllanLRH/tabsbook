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
