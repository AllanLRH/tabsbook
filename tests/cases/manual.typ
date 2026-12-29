#import "/lib.typ": *
#set page(width: 12cm, height: 9cm, margin: 5mm)
#set text(font: "New Computer Modern", size: 10pt)
#show: booktabs

#table(
  columns: 3,
  align: (left, left, right),
  inset: (x, _) => (left: if x == 0 { 0pt } else { 6pt }, right: if x == 2 { 0pt } else { 6pt }),
  toprule(),
  table.header(
    table.cell(colspan: 2, align: center, inset: (x: 6pt))[Item], [],
    cmidrule(0, 2, trim: "r"),
    [Animal], [Description], [Price (\$)],
  ),
  midrule(),
  [Gnat], [per gram], [13.65],
  [], [each], [0.01],
  [Gnu], [stuffed], [92.50],
  [Emu], [stuffed], [33.33],
  [Armadillo], [frozen], [8.99],
  bottomrule(),
)
