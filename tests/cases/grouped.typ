#import "/lib.typ": *
#set page(width: 12cm, height: 9cm, margin: 5mm)
#set text(font: "New Computer Modern", size: 10pt)
#show: booktabs

#table(
  columns: 5,
  align: (left, right, right, right, right),
  table.header(
    toprule(),
    [], table.cell(colspan: 2, align: center)[First], table.cell(colspan: 2, align: center)[Second],
    cmidrule(1, 3, trim: "lr"), cmidrule(3, 5, trim: (left: 0.75em, right: 0.25em)),
    [Name], [alpha], [beta], [alpha], [beta],
    midrule(),
  ),
  [one], [1.25], [2.50], [3.75], [4.00],
  [two], [5.25], [6.50], [7.75], [8.00],
  cmidrule(1, 4, stroke: 1pt),
  [sum], [6.50], [9.00], [11.50], [12.00],
  cmidrule(4, 5, trim: "l"),
  [max], [5.25], [6.50], [7.75], [8.00],
  bottomrule(),
)
