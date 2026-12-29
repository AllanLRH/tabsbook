// The README image: the table in docs/stations set four ways. Built by `just docs`.
#set page(width: auto, height: auto, margin: 6mm)
#set text(font: "New Computer Modern", size: 10pt)

#let scale = 72.27 / 72 // LaTeX's 1pt is a little smaller than Typst's
#let latex(name) = context {
  let picture = image("/tests/out/" + name + ".pdf")
  image("/tests/out/" + name + ".pdf", width: measure(picture).width * scale)
}
#let panel(name, note, table) = {
  block(below: 8pt, {
    text(font: "Libertinus Serif", 11pt, strong(name))
    h(6pt)
    text(font: "Libertinus Serif", 9.5pt, luma(35%), note)
  })
  table
}

#grid(
  columns: 2,
  column-gutter: 14mm,
  row-gutter: 9mm,
  panel([LaTeX booktabs], [the reference], latex("latex")),
  panel([tabsbook], [same spacing as LaTeX], include "stations/tabsbook.typ"),
  panel([Plain Typst], [no space around rules, group rules touch], include "stations/typst.typ"),
  panel([booktyps], [taller, equal space around rules, group rules touch], include "stations/booktyps.typ"),
)
