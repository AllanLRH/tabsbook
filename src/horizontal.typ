// Horizontal rules: how much space they get, where vertical rules cut them, and whether
// Typst draws them or the cells next to them.

#import "common.typ": column-gutter-after, key, merge-strokes, per-cell, row-gutter-after
#import "read.typ": field-of, inner-edge, is-sub-header

/// Neighbouring pieces of one rule overlap by this much, so no hairline gap shows.
#let _overlap = 0.1pt

/// The rules among the markers of a boundary, with their settings filled in, their
/// thickness, and the space above and below them. `addlinespace` replaces the space of the
/// rule on its side.
#let _spacing(markers, options) = {
  let is-rule(marker) = marker.kind != "addlinespace"
  let sum(spaces) = spaces
    .map(space => if space.amount == auto { options.line-space } else { space.amount }.to-absolute())
    .sum(default: 0pt)

  let first = markers.position(is-rule)
  if first == none { return (above: sum(markers), rules: (), thickness: 0pt, below: 0pt) }
  let count = markers.filter(is-rule).len()
  let last = first + count
  let rules = markers.slice(first, last)
  assert(
    rules.all(is-rule) and (count == 1 or rules.all(rule => rule.kind == "cmidrule")),
    message: "tabsbook: two rules between the same rows ("
      + markers.map(marker => marker.kind).join(", ") + "). Only cmidrules can share a line",
  )

  rules = rules.map(rule => {
    let default = options.at(rule.kind)
    let given = if rule.stroke == auto { default.stroke } else { rule.stroke }
    let line = if given != none { merge-strokes(given, default.stroke, table.hline.stroke) }
    let or-default(side) = if rule.at(side) == auto { default.at(side) } else { rule.at(side) }.to-absolute()
    (..rule, stroke: line, above: or-default("above"), below: or-default("below"))
  })
  let (before, after) = (markers.slice(0, first), markers.slice(last))
  (
    above: if before.len() > 0 { sum(before) } else { calc.max(..rules.map(rule => rule.above)) },
    rules: rules,
    thickness: calc.max(..rules.map(rule => if rule.stroke == none { 0pt } else { rule.stroke.thickness })),
    below: if after.len() > 0 { sum(after) } else { calc.max(..rules.map(rule => rule.below)) },
  )
}

/// What is left of a rule once its space is known: the columns it covers (`end` isn't
/// included), how much to cut off at its ends, and its stroke.
#let _span(rule, options, ncols) = {
  let end = if rule.end == none { ncols } else { rule.end }
  assert(end <= ncols, message: (
    "tabsbook: cmidrule(" + str(rule.start) + ", " + str(end) + ") in a table with " + str(ncols) + " columns"
  ))
  let amount(trim) = if trim == none { 0pt } else { (if trim == auto { options.trim } else { trim }).to-absolute() }
  (
    start: rule.start,
    end: end,
    left: amount(rule.at("left", default: none)),
    right: amount(rule.at("right", default: none)),
    stroke: rule.stroke,
  )
}

/// The boundaries of the grid that have markers, each with:
///
/// - `y`: the row below it.
/// - `rules`: what `_span` says about its rules, without those that aren't to be drawn.
/// - `inside`: "header" or "footer" if the rule lies in one, with all of its space, so that
///   both are repeated on every page. Else `none`: it sits on the boundary, and the rows
///   share the space.
/// - `up` and `down`: the space from the text above and below to the middle of the rule, or
///   all of it on one side if the rule lies inside.
/// - `above` and `below`: the same without the rule's thickness.
/// - `half`: half the thickness.
/// - `is-sub`, `at-break`: whether a sub-header starts here, and whether a page does.
/// - `is-split`: whether only the cells can draw the rule, and not Typst.
#let resolve-boundaries(grid, options, breaks) = {
  let (cells, items, slots, groups, ncols, nrows) = grid
  let (broken, split) = breaks
  let repeats = groups.filter(group => group.repeat)
  let has-gutter = grid.row-gutter.len() > 0
  let table-fill = per-cell(grid.fill)
  let is-filled(y) = range(ncols).any(x => {
    let id = slots.at(key(x, y))
    let cell = cells.at(id)
    let own = if id < items.len() { field-of(items.at(id), "fill") } else { auto }
    (own, table.cell.fill, table-fill(cell.x, cell.y)).find(fill => fill != auto) not in (auto, none)
  })

  grid.boundaries.map(((y, markers)) => {
    let (above, rules, thickness, below) = _spacing(markers, options)
    let half = thickness / 2
    let is-sub = is-sub-header(groups, y)

    // One above a header that is repeated below another lies in the row before it, or it
    // would double the rule of the other. One next to a fill stays on the boundary, as the
    // fill would show on the wrong side of the rule.
    let inside = if y == 0 or y == nrows { none } else if is-sub or groups.any(g => g.is-header and g.end == y) {
      if not is-filled(y - 1) { "header" }
    } else if groups.any(g => not g.is-header and g.start == y) { if not is-filled(y) { "footer" } }
    let all = above + thickness + below
    let (up, down) = if inside == "header" { (all, 0pt) } else if inside == "footer" { (0pt, all) } else {
      (above + half, half + below)
    }

    // At a page break, a rule would double the one of the repeated header or footer. It
    // goes to the end of the page, where Typst's closing rule covers it.
    let at-break = (repeats.len() > 0 or has-gutter) and y in split
    let is-doubled = at-break and (y - 1 in broken or is-sub or repeats.any(group => not group.is-header))
    // Typst repeats the rules above and below a row that breaks on each of its pages.
    let is-repeated = repeats.len() > 0 and (y in broken or y - 1 in broken)

    (
      y: y, inside: inside, up: up, down: down, above: above, below: below, half: half,
      is-sub: is-sub, at-break: at-break,
      is-split: inside != none or at-break or is-repeated or is-sub,
      rules: if is-doubled { () } else {
        rules.filter(rule => rule.stroke != none).map(rule => _span(rule, options, ncols))
      },
    )
  })
}

/// The space that rules add at the `top` and `bottom` of each row, and `outer` above and
/// below the table.
#let rule-space(boundaries, nrows) = {
  let (top, bottom) = ((0pt,) * nrows, (0pt,) * nrows)
  let outer = (top: 0pt, bottom: 0pt)
  for boundary in boundaries {
    let (y, up, down, above, below) = boundary
    if y == 0 { outer.top += above } else { bottom.at(y - 1) += up }
    if y == nrows { outer.bottom += below } else { top.at(y) += down }
  }
  (top: top, bottom: bottom, outer: outer)
}

/// Interrupts rules where horizontal and vertical ones meet: the thinner of the two, or the
/// vertical one if they are equal or it goes no further. Returns the boundaries with their
/// rules in pieces, and the verticals with the `gaps` they leave.
#let cut-crossings(grid, options, boundaries, verticals) = {
  if verticals.len() == 0 { return (boundaries, verticals) }
  for (number, boundary) in boundaries.enumerate() {
    let y = boundary.y
    let pieces = ()
    for rule in boundary.rules {
      let cuts = ()
      for (n, vertical) in verticals.enumerate() {
        let x = vertical.x
        if x < rule.start or x > rule.end { continue }
        if (x == rule.start and rule.left > 0pt) or (x == rule.end and rule.right > 0pt) { continue }
        let (up, down) = (vertical.shown.at(y - 1), vertical.shown.at(y))
        if up and down and vertical.stroke.thickness > rule.stroke.thickness {
          cuts.push((x: x, gap: options.midrule.below.to-absolute() + vertical.stroke.thickness / 2))
          continue
        }
        if up { verticals.at(n).gaps.at(y - 1).bottom = boundary.up }
        if down { verticals.at(n).gaps.at(y).top = boundary.down }
      }
      let (from, left) = (rule.start, rule.left)
      for cut in cuts.sorted(key: cut => cut.x) {
        if cut.x > from {
          let gutter = if cut.x < grid.ncols { column-gutter-after(grid.column-gutter, cut.x - 1) } else { 0pt }
          pieces.push((..rule, start: from, end: cut.x, left: left, right: cut.gap - gutter))
        }
        (from, left) = (cut.x, cut.gap)
      }
      if from < rule.end { pieces.push((..rule, start: from, left: left)) }
    }
    boundaries.at(number).rules = pieces
  }
  (boundaries, verticals)
}

/// Decides who draws each rule. Returns `hlines`, the ones for Typst, and `segments`: for
/// each cell the pieces it draws. A segment has the `side` of the cell it is on, its
/// `offset` into the cell from there, what to cut off at the `left` and `right` (negative
/// if it sticks out), its stroke, and the `page` it is for, if not all.
///
/// `in-pieces` says that the cells draw everything.
#let place-horizontals(grid, boundaries, breaks, has-verticals, in-pieces) = {
  let (cells, slots, groups, ncols, nrows) = grid
  let has-gutter = grid.row-gutter.len() > 0

  // From the right: the cell to use at each column, if the end can be reached. Together
  // the cells are as long as the rule. `none` is for a merged cell that crosses the rule.
  let find-hosts(y, start, end, prefers-below, avoids-merged) = {
    let way = (str(end): none)
    for x in range(start, end).rev() {
      let over = if y > 0 { slots.at(key(x, y - 1)) }
      let under = if y < nrows { slots.at(key(x, y)) }
      if over == under {
        if str(x + 1) in way { way.insert(str(x), none) }
        continue
      }
      let is-merged = over != none and cells.at(over).rowspan > 1 and avoids-merged
      let host = (if prefers-below or is-merged { (under, over) } else { (over, under) }).find(id => (
        id != none and cells.at(id).x == x and str(x + cells.at(id).colspan) in way
      ))
      if host != none { way.insert(str(x), host) }
    }
    way
  }

  let hlines = ()
  let segments = cells.map(_ => ())
  for boundary in boundaries {
    let (y, inside, is-sub, at-break) = boundary
    // The strokes of cells come twice at a row gutter. Only Typst can repeat a rule between
    // a header and the gutter.
    let is-doubled = has-gutter and not has-verticals and 0 < y and y < nrows and (
      groups.all(group => not group.repeat or y != inner-edge(group))
    )
    let is-native = not (boundary.is-split or is-doubled or in-pieces)
    // The cell above goes first: at a page break, the rule stays below its row. Not if that
    // row breaks itself, as the cell may end on an earlier page, nor over a gutter, as
    // Typst draws a rule at the lower end of that.
    let prefers-below = inside == "footer" or (
      inside == none and not at-break and not is-sub and (y - 1 in breaks.broken or has-gutter)
    )
    // A merged cell may start on an earlier page, and would leave the rule there.
    let avoids-merged = inside == none or is-sub
    let gutter = if y > 0 and not at-break { row-gutter-after(grid.row-gutter, y - 1) } else { 0pt }
    // How far the rule is from the edge of the cell above and below. Next to a header or
    // footer, all of the space is in its cells. Seen from the other side, the rule is that
    // much further away, and beyond the gutter.
    let (from-above, from-below) = if inside == "header" {
      (boundary.below + boundary.half, -(boundary.below + boundary.half) - gutter)
    } else if inside == "footer" {
      (-(boundary.above + boundary.half) - gutter, boundary.above + boundary.half)
    } else { (-gutter, 0pt) }

    for (start, end, left, right, stroke) in boundary.rules {
      let is-untrimmed = left == 0pt and right == 0pt
      if is-native and is-untrimmed {
        hlines.push((y: y, start: start, end: end, stroke: stroke))
        continue
      }
      let hosts = find-hosts(y, start, end, prefers-below, avoids-merged)
      if str(start) not in hosts and is-untrimmed {
        // Only Typst can draw it. At a page break its closing rule is there already.
        if not at-break { hlines.push((y: y, start: start, end: end, stroke: stroke)) }
        continue
      }
      assert(
        str(start) in hosts,
        message: "tabsbook: cmidrule(" + str(start) + ", " + str(end)
          + ") starts or ends inside a merged cell, so it can't be drawn there",
      )
      let x = start
      while x < end {
        let host = hosts.at(str(x))
        if host == none { x += 1; continue }
        let next = x + cells.at(host).colspan
        let is-below = cells.at(host).y == y
        // At a break, a cell below would draw it under the repeated header.
        if not (at-break and is-below) {
          // Typst's own lines stick out by half their weight, so untrimmed ends do too.
          let overhang = -stroke.thickness / 2
          segments.at(host).push((
            side: if is-below { "top" } else { "bottom" },
            offset: if is-below { from-below } else { from-above },
            left: if x != start { 0pt } else if left == 0pt { overhang } else { left },
            right: if next != end {
              -column-gutter-after(grid.column-gutter, next - 1) - _overlap
            } else if right == 0pt { overhang } else { right },
            stroke: stroke,
            // Not again where the sub-header is repeated.
            page: if is-sub and is-below { breaks.pages.at(str(y), default: none) },
          ))
        }
        x = next
      }
    }
  }
  (hlines, segments)
}
