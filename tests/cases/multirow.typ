#import "/lib.typ": *
#set page(width: 12cm, height: 9cm, margin: 5mm)
#set text(font: "New Computer Modern", size: 10pt)
#show: booktabs

#table(
  columns: 3,
  align: (left, left, right),
  toprule(),
  table.header([Kind], [Name], [Mass]),
  midrule(),
  table.cell(rowspan: 2)[], [emu], [40],
  cmidrule(1, 3, trim: "l"),
  [wren], [1],
  midrule(),
  [fish], [cod], [12],
  bottomrule(),
)
