#import "/lib.typ": *
#set page(width: 12cm, height: 9cm, margin: 5mm)
#set text(font: "New Computer Modern", size: 10pt)
#show: booktabs.with(
  heavy: 2pt, light: 1pt, thin: 0.6pt,
  above-rule: 5pt, below-rule: 6pt,
  cmidrule-trim: 3pt, line-space: 9pt, inset: (x: 10pt),
)

#table(
  columns: 2,
  toprule(),
  [Head], [Unit],
  cmidrule(0, 1, trim: "lr"), cmidrule(1, 2, trim: "lr"),
  [one], [cm],
  midrule(),
  [two], [cm],
  addlinespace(),
  [three], [cm],
  bottomrule(),
)
