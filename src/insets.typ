// The inset of each cell before anything is added for rules.

#import "common.typ": absolute, per-cell, side-of

/// LaTeX's row height (a 0.84em/0.36em strut at 10pt/12pt) seen from Typst's text box,
/// which runs from the baseline to a cap height of 0.683em, and \tabcolsep.
#let _latex-inset = (left: 6pt, right: 6pt, top: 0.157em, bottom: 0.36em)

/// A function that takes a cell's own inset (or `auto`) and its position, and returns all
/// four sides. Each side comes from the first of these that says something about it: the
/// cell, `set table.cell`, the table, the options of `booktabs`, and LaTeX.
#let inset-finder(grid, options) = {
  let table-inset = per-cell(grid.inset)
  let find(own, cell) = {
    let sides = (:)
    for side in ("left", "right", "top", "bottom") {
      let from-table = side-of(table-inset(cell.x, cell.y), side)
      // Typst's default can't be told apart from an inset of 5pt, so that counts as nothing.
      if from-table != auto and from-table + 0% + 0pt == 0% + 5pt { from-table = auto }
      let given = (side-of(own, side), side-of(table.cell.inset, side), from-table, side-of(options.inset, side))
        .find(value => value not in (auto, none))
      sides.insert(side, absolute(if given == none { _latex-inset.at(side) } else { given }))
    }
    sides
  }
  // Nearly all cells have no inset of their own, and get that of their column.
  if type(grid.inset) == function { return find }
  let of-column = range(grid.ncols).map(x => find(auto, (x: x, y: 0)))
  (own, cell) => if own == auto { of-column.at(cell.x) } else { find(own, cell) }
}
