#import "/lib.typ": *
#set page(width: auto, height: auto, margin: 5mm)
#set text(font: "New Computer Modern", size: 10pt)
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
