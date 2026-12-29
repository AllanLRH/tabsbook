#import "/lib.typ": *
#set page(width: 12cm, height: 9cm, margin: 5mm)
#set text(font: "New Computer Modern", size: 10pt)
#show: booktabs

#table(
  columns: 2,
  toprule(), addlinespace(8pt),
  table.header([Head], [Unit]),
  addlinespace(), midrule(),
  [one], [cm],
  addlinespace(),
  [two], [cm],
  addlinespace(10pt),
  [three], [cm],
  midrule(stroke: 1.5pt, above: 7pt, below: 3pt),
  [four], [cm],
  midrule(stroke: 2pt),
  [five], [cm],
  addlinespace(4pt), bottomrule(),
)
