// Vertical rules. Typst draws them, except in rows where they leave space for a horizontal
// rule. There a cell beside them does.

#import "common.typ": column-gutter-after, is-rtl, key, merge-strokes, row-gutter-after
#import "read.typ": inner-edge

#let _no-gap = (top: none, bottom: none)

/// Splits the vertical lines of a table in two. The first are the rules, each with:
///
/// - `x`, `start`, `end`: the column to its right, and its rows (`end` isn't included).
/// - `stroke`.
/// - `shown`: for each row whether it is visible, as merged cells hide it. The last value is
///   an extra `false`, also for the row before the first: -1 counts from the end.
/// - `gaps`: for each row the space to leave at its `top` and `bottom`, or `none` where
///   nothing interrupts the rule. See `cut-crossings`.
///
/// The second are the lines at the far side of a gutter, which are left to Typst.
#let read-verticals(grid, options) = {
  let (vlines, slots, ncols, nrows) = grid
  let is-far(line) = line.at("position", default: start) in (end, if is-rtl() { left } else { right })
  if grid.column-gutter == () {
    // Without a gutter, both sides are the same.
    vlines = vlines.map(line => if is-far(line) { (..line, x: line.x + 1, position: start) } else { line })
  }
  let verticals = vlines.filter(line => not is-far(line)).map(line => {
    let stroke = line.at("stroke", default: options.vertical)
    let first = line.at("start", default: 0)
    let end = line.at("end", default: none)
    if end == none { end = nrows }
    let x = line.x
    (
      x: x,
      start: first,
      end: end,
      stroke: if stroke != none { merge-strokes(stroke, options.vertical, table.vline.stroke) },
      shown: range(nrows).map(y => first <= y and y < end and (
        x == 0 or x >= ncols or slots.at(key(x - 1, y)) != slots.at(key(x, y))
      )) + (false,),
      gaps: (_no-gap,) * nrows,
    )
  }).filter(rule => rule.stroke != none)
  (verticals, vlines.filter(is-far))
}

/// The cells beside a rule that draw it in the rows with a gap, or in all with `in-pieces`:
/// from the cell's index as a string to the rows it covers. They have to end where the gap
/// is, which a merged one may not. One that covers more rows takes care of them all.
#let _find-hosts(rule, rows, grid, broken, in-pieces) = {
  let (cells, slots, ncols) = grid
  let hosts = (:)
  // In a row that breaks, a cell only reaches its first page. Typst draws the line there,
  // without the space.
  for y in rows.filter(y => y not in broken and (in-pieces or rule.gaps.at(y) != _no-gap)) {
    let gap = rule.gaps.at(y)
    let host = (rule.x, rule.x - 1)
      .filter(x => 0 <= x and x < ncols)
      .map(x => slots.at(key(x, y)))
      .filter(id => {
        let cell = cells.at(id)
        (gap.top == none or cell.y == y) and (gap.bottom == none or cell.last == y) and (
          range(cell.y, cell.last + 1).all(y => y in rows)
        )
      })
      .sorted(key: id => cells.at(id).rowspan)
      .at(0, default: none)
    if host != none { hosts.insert(str(host), range(cells.at(host).y, cells.at(host).last + 1)) }
  }
  hosts
}

/// Decides who draws the vertical rules in each row. Returns `lines`, the ones for Typst,
/// and `uprights`: for each cell the pieces it draws. An upright is `at-start` or at the end
/// of the cell, across the column `gutter`, starts `top` below the cell's upper edge and
/// ends `bottom` above its lower one (beyond them if negative).
#let place-verticals(grid, verticals, breaks, in-pieces) = {
  let cells = grid.cells
  let repeats = grid.groups.filter(group => group.repeat)
  let row-gutter(y) = row-gutter-after(grid.row-gutter, y)
  let lines = ()
  let uprights = cells.map(_ => ())

  for rule in verticals {
    let (shown, gaps) = rule
    let rows = range(grid.nrows).filter(y => shown.at(y))
    let hosts = _find-hosts(rule, rows, grid, breaks.broken, in-pieces)
    let covered = hosts.values().flatten()
    let is-native(y) = shown.at(y) and y not in covered

    // How far to reach over the gutter below a row, if nothing is in the way.
    let bridge(y) = {
      if not shown.at(y) or not shown.at(y + 1) { return 0pt }
      if gaps.at(y).bottom != none or gaps.at(y + 1).top != none { return 0pt }
      if y + 1 in breaks.split or repeats.any(group => y + 1 == if group.is-header { group.start } else { group.end }) {
        return 0pt
      }
      row-gutter(y)
    }
    // How far a piece in row `y` goes beyond it towards the row `next`. Typst's lines stick
    // out by half their weight. A piece that meets one stops before that, as an overlap
    // would show in a transparent colour.
    let reach(y, next) = {
      let meets = is-native(next)
      let is-open = gaps.at(y).at(if next > y { "bottom" } else { "top" }) == none
      // Of two pieces that meet, the upper one crosses the gutter.
      let across = if next > y or meets { bridge(calc.min(y, next)) } else { 0pt }
      across - if meets and is-open { rule.stroke.thickness / 2 } else { 0pt }
    }

    // One line for all rows in a run, so that it also crosses their gutters.
    let runs = ()
    for y in rows.filter(is-native) {
      if runs.len() > 0 and runs.last().end == y and bridge(y - 1) == row-gutter(y - 1) {
        runs.last().end = y + 1
      } else {
        runs.push((x: rule.x, start: y, end: y + 1, stroke: rule.stroke))
      }
    }
    lines += runs

    let or-zero(gap) = if gap == none { 0pt } else { gap }
    for host in hosts.keys().map(int) {
      let cell = cells.at(host)
      let at-start = cell.x == rule.x
      let has-gutter = not at-start and rule.x < grid.ncols
      uprights.at(host).push((
        at-start: at-start,
        top: or-zero(gaps.at(cell.y).top) - reach(cell.y, cell.y - 1),
        bottom: or-zero(gaps.at(cell.last).bottom) - reach(cell.last, cell.last + 1),
        gutter: if has-gutter { column-gutter-after(grid.column-gutter, rule.x - 1) } else { 0pt },
        stroke: rule.stroke,
      ))
    }
  }
  (lines, uprights)
}
