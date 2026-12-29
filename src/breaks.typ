// Finds where a table breaks across pages or columns, from marks that the previous round
// of layout left in the cells next to rules.

#import "common.typ": key
#import "read.typ": inner-edge

/// The rows whose cells need marks, as a page break in or between them affects a rule.
/// `boundaries` and `verticals` say where the rules are.
#let rows-to-watch(grid, verticals) = {
  let (cells, slots, groups, ncols, nrows, boundaries) = grid
  let has-gutter = grid.row-gutter.len() > 0
  let has-breaks = has-gutter or groups.any(group => group.repeat)
  let is-rule(marker) = marker.kind != "addlinespace"
  let is-trimmed(marker) = marker.at("left", default: none) != none or marker.at("right", default: none) != none

  // Between merged cells, only one that spans rows may be able to have the stroke. Then a
  // page break inside it matters.
  let merged-beside(y) = range(ncols).map(x => {
    let pair = (y - 1, y).map(y => cells.at(slots.at(key(x, y))))
    if pair.any(cell => cell.rowspan > 1) and pair.all(cell => cell.rowspan + cell.colspan > 2) {
      pair.map(cell => range(cell.y, cell.last + 1))
    }
  }).filter(rows => rows != none).flatten()

  boundaries.map(((y, markers)) => {
    let has-inner-rule = (
      0 < y and y < nrows and groups.all(group => y != inner-edge(group)) and markers.any(is-rule)
    )
    let beside = if verticals.len() > 0 and has-gutter {
      range(y - 2, y + 2) // a vertical rule reaches over the gutter for the next row
    } else if verticals.len() > 0 or (has-inner-rule and has-breaks) {
      (y - 1, y)
    } else if markers.any(is-trimmed) { (y - 1,) } else { () }
    beside + if has-inner-rule { merged-beside(y) }
  }).flatten().dedup()
}

/// `body` with the marks of a cell, which `find-breaks` looks for. `inset` is how far the
/// edges of the cell are from `body`.
#let mark-cell(body, table-id, cell, inset) = {
  let value = (table: table-id, x: cell.x, row: cell.y, last: cell.last)
  let mark(name) = [#metadata(value)#label("tabsbook:" + name)]
  place(std.left + top, dy: -inset.top, mark("from"))
  place(std.left + top, dy: 100pt - inset.top, mark("down"))
  body
  place(std.left + bottom, dy: inset.bottom, mark("to"))
}

/// Goes after a table with marks. Without an end to the search, every table would look
/// through the marks of all later ones.
#let end-mark(table-id) = [#metadata(table-id)#label("tabsbook:done")]

#let no-breaks = (broken: (), split: (), pages: (:), whole: false)

/// The marks of a table, as the positions `from` (the top of a cell), `down` (100pt below)
/// and `to` (its bottom), with what `mark-cell` says about the cell.
#let _marked-cells(table-id) = {
  let end = query(selector(label("tabsbook:done")).after(table-id)).find(mark => mark.value == table-id)
  if end == none { return () } // not laid out yet
  let find(name) = query(
    selector(label("tabsbook:" + name)).after(table-id).before(end.location()),
  ).filter(mark => mark.value.table == table-id)
  let (from, down, to) = ("from", "down", "to").map(find)
  if from.len() != down.len() or from.len() != to.len() { return () }
  from.zip(down, to).map(marks => {
    let (from, down, to) = marks.map(mark => mark.location().position())
    (..marks.at(0).value, from: from, down: down, to: to)
  })
}

/// Where the table at the location `table-id` breaks:
///
/// - `broken`: rows with a break inside.
/// - `split`: rows with a break just above.
/// - `pages`: the page each row is on first, by the row as a string.
/// - `whole`: whether there is no break from the first to the last marked cell of the first
///   column.
#let find-breaks(table-id) = {
  let cells = _marked-cells(table-id)
  if cells.len() == 0 { return no-breaks }

  // Tables can be rotated and scaled, so directions are measured along `from` to `down`.
  // In one piece, the table goes straight down.
  let is-apart(cell, point) = {
    let (from, down) = (cell.from, cell.down)
    let sideways = (down.x - from.x).pt() * (point.y - from.y).pt() - (down.y - from.y).pt() * (point.x - from.x).pt()
    from.page != point.page or calc.abs(sideways) > 100
  }
  // In the next column, a row starts further up than the end of the one before it.
  let is-further-up(cell, above) = {
    let (from, down, to) = (above.from, above.down, above.to)
    let (x, y) = ((down.x - from.x).pt(), (down.y - from.y).pt())
    let distance = x * (cell.from.x - to.x).pt() + y * (cell.from.y - to.y).pt()
    distance * 100 < -(calc.pow(x, 2) + calc.pow(y, 2))
  }

  // The rows next to a break are the first of its number that is found, as headers are
  // found again on every page, and the last above it.
  let (ending, pages, split) = ((:), (:), ())
  for cell in cells {
    let row = str(cell.row)
    if row not in pages {
      let above = ending.at(str(cell.row - 1), default: none)
      if above != none and (above.to.page != cell.from.page or is-further-up(cell, above)) { split.push(cell.row) }
      pages.insert(row, cell.from.page)
    }
    ending.insert(str(cell.last), cell)
  }
  let side = cells.filter(cell => cell.x == 0)
  (
    broken: cells.filter(cell => is-apart(cell, cell.to)).map(cell => cell.row).dedup(),
    split: split,
    pages: pages,
    whole: side.len() > 0 and not is-apart(side.first(), side.last().to),
  )
}
