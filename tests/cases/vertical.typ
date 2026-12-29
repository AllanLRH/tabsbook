#import "/lib.typ": *
#set page(width: 12cm, height: 9cm, margin: 5mm)
#set text(font: "New Computer Modern", size: 10pt)
#show: booktabs

#table(
  columns: 3,
  align: (left, right, right),
  table.vline(x: 0), table.vline(x: 1), table.vline(x: 3),
  toprule(),
  table.header([Name], [alpha], [beta]),
  midrule(),
  [one], [1.25], [2.50],
  [two], [5.25], [6.50],
  midrule(),
  [sum], [6.50], [9.00],
  bottomrule(),
)
