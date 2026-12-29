// The show rule behind `booktabs`. Three passes over a table with markers:
//   1. `_read` finds the position of every cell and marker.
//   2. `rebuild` turns the markers into extra inset and drawn rules.
//   3. `rebuild` emits the children again, in their original order.

// LaTeX's row height (a 0.84em/0.36em strut at 10pt/12pt) seen from Typst's text
// box, which runs from the baseline to a cap height of 0.683em, and \tabcolsep.
#let _latex-inset = (left: 6pt, right: 6pt, top: 0.157em, bottom: 0.36em)

// Neighbouring pieces of one rule overlap by this much, so no hairline gap shows.
#let _overlap = 0.1pt

// Where lines start that Typst shouldn't draw.
#let _nowhere = 1000000

#let _html() = dictionary(std).at("target", default: () => "paged")() == "html"

// `outline.depth` counts up by one for a table and for its cells. It is inherited, readable
// and of no use in a cell. Odd inside a table that `rebuild` has been at, even elsewhere.
#let _depth() = if outline.depth == none or outline.depth < _nowhere { _nowhere } else { outline.depth }

#let _is-group(child) = child.func() in (table.header, table.footer)

/// The settings in a marker made by `_marker` in lib.typ, or `none` for any
/// other child.
#let _marker-of(child) = {
  if child.func() != table.hline or not child.has("label") { return none }
  let name = str(child.label)
  if not name.starts-with("tabsbook:") { return none }
  let marker = json(bytes(name.slice("tabsbook:".len())))
  for (key, value) in marker {
    if value == "auto" { marker.insert(key, auto) } else if type(value) == array {
      marker.insert(key, value.at(0) * 1pt + value.at(1) * 1em)
    }
  }
  let fields = child.fields()
  (..marker, stroke: fields.at("stroke", default: auto))
}

#let _key(x, y) = str(x) + "," + str(y)

/// Positions of all cells and markers, following Typst's own placement
/// (`resolve_cellgrid` in typst-library/src/layout/grid/resolve.rs).
///
/// Returns `cells`, `markers` and vertical lines (`vlines`) in document order, `slots` from "x,y" to an
/// index into `cells`, the `groups` (header or footer, with first and last + 1
/// row, or `none`) by child index, and the number of rows.
#let _read(children, ncols) = {
  let cells = ()
  let markers = ()
  let vlines = ()
  let slots = (:)
  let groups = ()
  let group-rows = ()
  let auto-index = 0

  for (number, child) in children.enumerate() {
    let grouped = _is-group(child)
    let index = auto-index
    let first-row = 0
    if grouped {
      first-row = calc.ceil(index / ncols)
      while range(ncols).any(x => _key(x, first-row) in slots) { first-row += 1 }
      index = first-row * ncols
    }
    let (start, end) = (none, none)
    let had-auto = false

    for item in if grouped { child.children } else { (child,) } {
      let marker = _marker-of(item)
      if marker != none {
        // Below rows that are entirely covered from above: the next cell comes after them.
        let row = calc.ceil(index / ncols)
        while range(ncols).all(x => {
          let id = slots.at(_key(x, row), default: none)
          id != none and cells.at(id).y < row
        }) { row += 1 }
        markers.push((..marker, y: row))
        continue
      }
      if item.func() == table.vline {
        // Without an `x`, Typst puts it after the last cell.
        let after-last = if index == 0 { 0 } else { calc.rem(index - 1, ncols) + 1 }
        let fields = item.fields()
        let x = fields.at("x", default: auto)
        vlines.push((..fields, x: if x == auto { after-last } else { x }))
      }
      if item.func() in (table.hline, table.vline) { continue }

      let fields = if item.func() == table.cell { item.fields() } else { (:) }
      let colspan = fields.at("colspan", default: 1)
      let rowspan = fields.at("rowspan", default: 1)
      let x = fields.at("x", default: auto)
      let y = fields.at("y", default: auto)
      if x == auto and y == auto {
        had-auto = true
        while true {
          (x, y) = (calc.rem(index, ncols), calc.quo(index, ncols))
          if _key(x, y) in slots { index += 1 } else if y in group-rows {
            index = (y + 1) * ncols
          } else { break }
        }
        index += if colspan == ncols { colspan * rowspan } else { colspan }
      } else if y == auto {
        y = first-row
        while _key(x, y) in slots or y in group-rows { y += 1 }
      } else if x == auto {
        x = range(ncols).find(x => _key(x, y) not in slots)
        // The row is full. Typst reports it when it lays out the rebuilt table.
        if x == none { x = 0 }
      }

      for row in range(y, y + rowspan) {
        for column in range(x, x + colspan) { slots.insert(_key(column, row), cells.len()) }
      }
      cells.push((x: x, y: y, colspan: colspan, rowspan: rowspan, fill: fields.at("fill", default: auto)))
      start = if start == none { y } else { calc.min(start, y) }
      end = if end == none { y + rowspan } else { calc.max(end, y + rowspan) }
    }

    if grouped {
      if start == none { (start, end, had-auto) = (first-row, first-row + 1, true) }
      group-rows += range(start, end)
      groups.push((number: number, header: child.func() == table.header, start: start, end: end))
      if had-auto { auto-index = end * ncols }
    } else { auto-index = index }
  }

  let ends = cells.map(cell => cell.y + cell.rowspan) + groups.map(group => group.end)
  let nrows = calc.max(0, ..ends)
  // What comes last goes below everything, also cells with a `y` of their own.
  let trailing = children.rev().position(child => child.func() not in (table.hline, table.vline))
  if trailing != none {
    let count = children.slice(children.len() - trailing).filter(child => _marker-of(child) != none).len()
    for n in range(markers.len() - count, markers.len()) { markers.at(n).y = nrows }
  }
  (cells: cells, markers: markers, vlines: vlines, slots: slots, groups: groups, nrows: nrows)
}

/// The first of several strokes, with what it leaves open filled in from the rest.
#let _merge-strokes(..layers) = {
  let layers = layers.pos().filter(layer => layer not in (auto, none)).map(stroke)
  let pick(get) = layers.map(get).find(value => value != auto)
  let picked = (
    paint: pick(s => s.paint),
    thickness: pick(s => s.thickness),
    cap: pick(s => s.cap),
    dash: pick(s => s.dash),
  )
  picked.thickness = if picked.thickness == none { 1pt } else { picked.thickness.to-absolute() }
  // Nothing may stay open, or `set line(..)` in the document would fill it in.
  if picked.paint == none { picked.paint = black }
  if picked.cap == none { picked.cap = "butt" }
  stroke(picked)
}

/// One side of an inset given as a single value or a dictionary, else `auto`.
#let _side(inset, side) = {
  if type(inset) != dictionary { return inset }
  let axis = if side in ("left", "right") { "x" } else { "y" }
  inset.at(side, default: inset.at(axis, default: inset.at("rest", default: auto)))
}

/// `inset` as a function of the cell's column and row.
#let _per-cell(inset) = if type(inset) == function { inset } else if type(inset) == array {
  (x, y) => if inset.len() > 0 { inset.at(calc.rem(x, inset.len())) } else { auto }
} else { (x, y) => inset }

/// The width of the gutter after a column.
#let _gutter-after(gutters, column) = {
  if type(gutters) != array or gutters.len() == 0 { return 0pt }
  let gutter = gutters.at(calc.min(column, gutters.len() - 1))
  if gutter == auto { return 0pt }
  assert(
    type(gutter) != fraction and (gutter + 0%).ratio == 0%,
    message: "tabsbook: a rule can't be drawn across a column-gutter of " + repr(gutter) + ", use a length",
  )
  (gutter + 0% + 0pt).length.to-absolute()
}

/// The height of the gutter after a row, for vertical rules to bridge. One that
/// isn't a length is left open.
#let _row-gutter-after(gutters, row) = {
  let gutter = if gutters.len() == 0 { 0pt } else { gutters.at(calc.min(row, gutters.len() - 1)) }
  if type(gutter) in (length, relative) { (gutter + 0%).length.to-absolute() } else { 0pt }
}

/// Whether tables run from right to left, as Typst decides it.
#let _is-rtl() = if text.dir == auto {
  text.lang in ("ar", "dv", "fa", "he", "ks", "pa", "ps", "sd", "ug", "ur", "yi")
} else { text.dir == rtl }

/// A line that ignores `set line(..)` in the document.
#let _line(length, angle, stroke) = line(start: (0pt, 0pt), end: none, length: length, angle: angle, stroke: stroke)

// `pad`, `layout` and the insides of a cell are blocks to Typst, so `set block(..)`
// in the document would give them an inset or a frame too. A figure sets `breakable`
// to false, which makes what is placed at the bottom of a cell end up on that of the
// page. The table itself still doesn't break.
#let _bare = (
  width: auto, height: auto, inset: 0pt, outset: 0pt, stroke: none, fill: none, radius: 0pt, clip: false,
  breakable: true,
)

/// Space above a set of markers sharing a boundary, their rules, their
/// thickness, and the space below. `addlinespace` replaces the rule's space on
/// its side.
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
    let line = if given != none { _merge-strokes(given, default.stroke, table.hline.stroke) }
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

/// The inline maths in a cell, each as a function that puts something in its place
/// with the same styles, together with the maths. Boxes, nested tables and the
/// like take care of their own height.
#let _inline-maths(body, wrap: it => it) = {
  if type(body) != content { return () }
  let kind = body.func()
  if kind == math.equation { return if body.block { () } else { ((wrap: wrap, maths: body),) } }
  if kind == ([a] + [b]).func() { return body.children.map(_inline-maths.with(wrap: wrap)).flatten() }
  // Something with styles, such as `text(red)[..]`.
  if body.has("child") { return _inline-maths(body.child, wrap: it => wrap(kind(it, body.styles))) }
  if kind in (strong, emph, underline, overline, strike, highlight, smallcaps, link, std.align) {
    return _inline-maths(body.body, wrap: wrap)
  }
  ()
}

/// How far inline maths sticks out of its line, above and below. Typst allows up
/// to 0.7 of the paragraph leading, and makes the line taller for the rest.
#let _overhang((wrap, maths)) = {
  let slack = measure(wrap(box(height: 0.7 * par.leading))).height
  // With no leading, the line reaches as far as the maths or the text edges,
  // whichever is more. A huge edge on one side leaves the extent on the other.
  let far = 1000pt
  let extent(top-edge, bottom-edge) = measure({
    set par(leading: 0pt)
    set text(top-edge: top-edge, bottom-edge: bottom-edge)
    wrap(maths)
  }).height - far
  let above = extent(0pt, -far) - measure(wrap[x]).height
  let below = extent(far, 0pt)
  (above, below).map(length => calc.clamp(length.pt(), 0, slack.pt()) * 1pt)
}

/// A vertical line from `above` over the top of the surrounding cell's content to
/// `below` under its bottom. A cell can't ask for its own height, so it is found
/// from the positions of two marks. A third mark 100pt down gives the scale, for
/// tables inside `scale` or `rotate`.
#let _upright(dx, above, below, stroke) = {
  place(std.left + top, dx: dx, dy: -above, context {
    let find(name) = query(selector(label(name)).after(here())).first().location().position()
    let (start, mark, end) = (here().position(), find("tabsbook:mark"), find("tabsbook:end"))
    if start.page == end.page and start.page == mark.page {
      let distance(to) = calc.sqrt(calc.pow((to.x - start.x).pt(), 2) + calc.pow((to.y - start.y).pt(), 2))
      _line(100pt * distance(end) / distance(mark), 90deg, stroke)
    }
  })
  place(std.left + top, dx: dx, dy: 100pt - above, [#metadata(none)#label("tabsbook:mark")])
  place(std.left + bottom, dx: dx, dy: below, [#metadata(none)#label("tabsbook:end")])
}

/// Where a table breaks across pages or columns, found from the marks `_mark-row`
/// places in its cells: inside the rows in `broken`, and just above those in
/// `split`. `pages` has the page each row is on first. `whole` says whether the first
/// column has no break at all, if its first and last cell are watched. `table-id` is the location of the table.
#let _breaks(table-id) = {
  let nothing = (broken: (), split: (), pages: (:), whole: false)
  // Without an end to the search, every table would look through all later ones.
  let end = query(selector(label("tabsbook:done")).after(table-id)).find(mark => mark.value == table-id)
  if end == none { return nothing } // not laid out yet
  let find(name) = query(
    selector(label("tabsbook:" + name)).after(table-id).before(end.location()),
  ).filter(mark => mark.value.table == table-id)
  let (from, down, to) = ("from", "down", "to").map(find)
  if from.len() != down.len() or from.len() != to.len() { return nothing }

  let cells = from.zip(down, to).map(marks => {
    let (from, down, to) = marks.map(mark => mark.location().position())
    (..marks.at(0).value, from: from, down: down, to: to)
  })
  // In one piece, the table goes straight down, also if rotated.
  let is-apart(cell, point) = {
    let (from, down) = (cell.from, cell.down)
    let sideways = (down.x - from.x).pt() * (point.y - from.y).pt() - (down.y - from.y).pt() * (point.x - from.x).pt()
    from.page != point.page or calc.abs(sideways) > 100
  }
  // A row next to a break is the first of its number that is found, as headers are
  // found again on every page, and the last above it.
  let (ending, pages, split) = ((:), (:), ())
  for cell in cells {
    let above = ending.at(str(cell.row - 1), default: none)
    if str(cell.row) not in pages and above != none {
      let (from, down, to) = (above.from, above.down, above.to)
      // In the next column, a row starts further up than it should. `down` is
      // 100pt below `from`.
      let distance = (down.x - from.x).pt() * (cell.from.x - to.x).pt() + (down.y - from.y).pt() * (cell.from.y - to.y).pt()
      let scale = calc.pow((down.x - from.x).pt(), 2) + calc.pow((down.y - from.y).pt(), 2)
      if to.page != cell.from.page or distance * 100 < -scale {
        split.push(cell.row)
      }
    }
    if str(cell.row) not in pages { pages.insert(str(cell.row), cell.from.page) }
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

#let _mark-row(body, table-id, cell, inset) = {
  let value = (
    table: table-id,
    x: cell.x,
    row: cell.y,
    last: cell.y + cell.rowspan - 1,
  )
  let mark(name) = [#metadata(value)#label("tabsbook:" + name)]
  place(std.left + top, dy: -inset.top, mark("from"))
  place(std.left + top, dy: 100pt - inset.top, mark("down"))
  body
  place(std.left + bottom, dy: inset.bottom, mark("to"))
}

/// The pieces of horizontal rules in a cell. `left` and `width` are the inset and
/// the cell's width seen from its content. (Not a closure in `rebuild`: Typst would
/// hash everything it captures for every cell.)
#let _draw-segments(segments, inset, left, width, is-rtl) = for segment in segments {
  if is-rtl { (segment.left, segment.right) = (segment.right, segment.left) }
  place(
    std.left + if segment.side == "top" { top } else { bottom },
    dx: segment.left - left,
    dy: if segment.side == "top" { segment.offset - inset.top } else { inset.bottom - segment.offset },
    // A trim can be longer than the cell, which only shows once it is laid out.
    layout(size => {
      if size.width.pt() == calc.inf { return } // only measured, as in `rotate(reflow: true)`
      let length = width.ratio * size.width + width.length - segment.left - segment.right
      if length <= 0pt { return }
      let piece = _line(length, 0deg, segment.stroke)
      if segment.page == none { piece } else { context if here().page() == segment.page { piece } }
    }),
  )
}

/// A length or ratio without anything relative to the text size.
#let _absolute(value) = {
  if value in (auto, none) { return 0% + 0pt }
  let value = value + 0% + 0pt
  value.ratio + value.length.to-absolute()
}

/// What `inset` has more than `own` on each side. (Typst remembers the result for the
/// next cell with the same.)
#let _missing(inset, own) = {
  for (side, value) in inset { ((side): value - _absolute(_side(own, side))) }
}

/// The strokes of the cells that make up `hlines` and `vlines`, by position and side.
/// Returns `none` if they can't, or if the table already has strokes that would show.
/// `apart` has the rows with a page break in them or right below.
#let _cell-strokes(it, items, cells, slots, ncols, nrows, hlines, vlines, apart) = {
  let sets(name, item) = item.fields().at(name, default: none) not in (none, auto)
  let lines = it.children.map(child => if _is-group(child) { child.children } else { child }).flatten()
  if table.cell.stroke not in ((:), none, auto) or items.any(sets.with("stroke")) { return none }
  // `with-plans` moves the start of vertical rules, but not one they set themselves.
  if lines.any(line => line.func() == table.vline and (sets("start", line) or sets("end", line))) { return none }
  // The strokes of cells stop at column gutters, and come twice at row gutters.
  if (vlines.len() > 0 or hlines.any(line => line.y not in (0, nrows))) and it.row-gutter.len() > 0 { return none }

  // No closures in the loops: Typst would hash all cells for each of them.
  let sides = cells.map(_ => (:))
  for line in hlines {
    let x = line.start
    let end = if line.end == none { ncols } else { line.end }
    while x < end {
      let over = if line.y > 0 { slots.at(_key(x, line.y - 1)) }
      let under = if line.y < nrows { slots.at(_key(x, line.y)) }
      if over == under { x += 1; continue } // a merged cell crosses it
      let hosts = ()
      for (id, side) in ((over, "bottom"), (under, "top")) {
        if id == none { continue }
        let cell = cells.at(id)
        if cell.x == x and x + cell.colspan <= end { hosts.push((id, side, cell.rowspan, cell.colspan)) }
      }
      if hosts.len() == 0 { return none }
      // Typst repeats the strokes of a merged cell on every page the cell is on.
      let single = hosts.filter(host => host.at(2) == 1)
      if single.len() > 0 { hosts = single } else { hosts = hosts.slice(0, 1) }
      let host = cells.at(hosts.at(0).at(0))
      if host.rowspan > 1 and apart.any(y => host.y <= y and y < host.y + host.rowspan) { return none }
      for (id, side, ..) in hosts { sides.at(id).insert(side, line.stroke) }
      x += calc.min(..hosts.map(host => host.at(3)))
    }
  }
  for line in vlines {
    if line.at("position", default: start) != start { return none }
    let y = line.start
    while y < line.end {
      let host = none
      for (x, side) in ((line.x, "left"), (line.x - 1, "right")) {
        if host != none or x < 0 or x >= ncols { continue }
        let id = slots.at(_key(x, y))
        let cell = cells.at(id)
        if cell.y == y and y + cell.rowspan <= line.end { host = (id, side, cell.rowspan) }
      }
      if host == none { return none }
      let (id, side, rowspan) = host
      sides.at(id).insert(side, line.stroke)
      y += rowspan
    }
  }
  let strokes = (:)
  for (cell, sides) in cells.zip(sides) {
    if sides.len() > 0 { strokes.insert(_key(cell.x, cell.y), sides) }
  }
  strokes
}

/// The planned strokes as the `stroke` of a table. Without a position, it returns what
/// the document sets.
#let _planned(plan) = (x, y) => if x == none { plan.base } else { plan.strokes.at(_key(x, y), default: (:)) }

/// Give the tables in `body` the strokes that `rebuild` found for them. This has to be
/// done from outside, before Typst lays out the lines of a table.
#let with-plans(body) = context {
  let plans = ()
  let seen = ()
  for plan in query(label("tabsbook:plan")).map(plan => plan.value) {
    // `in` first: a closure for each pair of tables is slow.
    if plan.children not in seen {
      seen.push(plan.children)
      plans.push(plan)
      continue
    }
    let known = plans.position(other => other.children == plan.children)
    if plans.at(known) != plan { plans.at(known).strokes = none } // the same table at another text size
  }
  // One rule for all tables with the same strokes. Many rules slow down everything.
  let rules = ()
  for (children, ..plan) in plans.filter(plan => plan.strokes != none) {
    let selector = table.where(children: children)
    let same = rules.position(rule => rule.plan == plan)
    if same == none { rules.push((plan: plan, selectors: (selector,))) } else {
      rules.at(same).selectors.push(selector)
    }
  }
  rules.fold(body, (body, rule) => {
    // Typst tries each rule on every element. `table` first, as it stops at what fails.
    let tables = selector(table).and(selector.or(..rule.selectors))
    show tables: set table(stroke: _planned(rule.plan))
    show tables: set table.vline(start: _nowhere)
    body
  })
}

/// The table `it` without its markers and with their settings applied. `size` is the
/// text size around it, if the rules are for another one.
#let _rebuild(options, it, size: none) = {
  let children = it.children
  let ncols = calc.max(1, it.columns.len())
  let (cells, markers, vlines, slots, groups, nrows) = _read(children, ncols)

  // Fill empty slots, so that every row next to a rule has cells to hold the
  // space and the rule. Typst would do the same when laying out the table.
  let fillers = ()
  for y in range(nrows) {
    for x in range(ncols) {
      if _key(x, y) not in slots {
        slots.insert(_key(x, y), cells.len())
        cells.push((x: x, y: y, colspan: 1, rowspan: 1, fill: auto))
        fillers.push((x: x, y: y))
      }
    }
  }

  let extra-top = (0pt,) * nrows
  let extra-bottom = (0pt,) * nrows
  let outer = (top: 0pt, bottom: 0pt)
  let segments = cells.map(_ => ())
  let hlines = ()

  // Vertical rules: `is-shown(rule.x, rule.start, rule.end, y)` says whether one is visible in a row, where
  // merged cells hide it. `gaps` holds the space it leaves at the top and bottom
  // of each row, or `none` where nothing interrupts it. One at the far side of a
  // gutter is left to Typst.
  let is-rtl = _is-rtl()
  let far-side(line) = line.at("position", default: start) in (end, if is-rtl { left } else { right })
  if it.column-gutter == () {
    vlines = vlines.map(line => if far-side(line) { (..line, x: line.x + 1, position: start) } else { line })
  }
  let (native, vrules) = (vlines.filter(far-side), vlines.filter(line => not far-side(line)))
  vrules = vrules.map(line => {
    let stroke = line.at("stroke", default: options.vertical)
    let last = line.at("end", default: none)
    (
      x: line.x,
      start: line.at("start", default: 0),
      end: if last == none { nrows } else { last },
      stroke: if stroke != none { _merge-strokes(stroke, options.vertical, table.vline.stroke) },
      gaps: ((top: none, bottom: none),) * nrows,
    )
  }).filter(rule => rule.stroke != none)
  // `rule.gaps` is long, and Typst hashes all arguments. So only what is needed.
  let is-shown(x, start, end, y) = {
    start <= y and y < end and (x == 0 or x >= ncols or slots.at(_key(x - 1, y)) != slots.at(_key(x, y)))
  }

  let by-row = (:)
  for marker in markers {
    let y = str(marker.y)
    by-row.insert(y, by-row.at(y, default: ()) + (marker,))
  }
  let table-fill = _per-cell(it.fill)
  let is-filled(y) = range(ncols).any(x => {
    let cell = cells.at(slots.at(_key(x, y)))
    (cell.fill, table.cell.fill, table-fill(cell.x, cell.y)).find(fill => fill != auto) not in (auto, none)
  })

  // Rows that break across pages need care next to vertical and trimmed rules. So
  // do page breaks at a rule, next to a header or footer that is repeated there.
  let repeats = groups.filter(group => children.at(group.number).fields().at("repeat", default: true))
  // Whether a header starts at `y` that is repeated below another one, not instead of it.
  let level(group) = children.at(group.number).fields().at("level", default: 1)
  let is-sub-header(y) = groups.any(group => group.header and group.start == y and repeats.any(other => (
    other.header and other.end < y and level(other) < level(group)
  )))
  let has-breaks = repeats.len() > 0 or it.row-gutter.len() > 0
  let is-trimmed(marker) = marker.at("left", default: none) != none or marker.at("right", default: none) != none
  let watched = by-row.pairs().map(((y, markers)) => {
    let is-inner = 0 < int(y) and int(y) < nrows and groups.all(group => (
      int(y) != if group.header { group.end } else { group.start }
    ))
    let is-rule(marker) = marker.kind != "addlinespace"
    // Between merged cells, only one that spans rows may be able to have the stroke. Then a
    // page break inside it matters.
    let beside-merged = if is-inner and markers.any(is-rule) {
      range(ncols).map(x => {
        let pair = (int(y) - 1, int(y)).map(y => cells.at(slots.at(_key(x, y))))
        if pair.any(cell => cell.rowspan > 1) and pair.all(cell => cell.rowspan + cell.colspan > 2) { pair.map(cell => range(cell.y, cell.y + cell.rowspan)) }
      }).filter(rows => rows != none).flatten()
    } else { () }
    // Over a gutter, vertical rules reach for the next row, which has to be there.
    beside-merged + if vrules.len() > 0 and it.row-gutter.len() > 0 { range(int(y) - 2, int(y) + 2) } else if (
      vrules.len() > 0 or (is-inner and has-breaks and markers.any(is-rule))
    ) { (int(y) - 1, int(y)) } else if markers.any(is-trimmed) { (int(y) - 1,) } else { () }
  }).flatten().dedup()
  // Not `here()`, which changes with the strokes.
  let table-id = it.location()
  // `with-plans` has been at the table. If that didn't set its strokes, it has its own.
  let is-planned = table.vline.start == _nowhere
  let base = if is-planned { (table.stroke)(none, none) } else { table.stroke }
  let has-own-stroke = is-planned and it.stroke != table.stroke
  // Without strokes, or with column gutters, which those of cells don't cross, all rules
  // are drawn in the cells. Only Typst can repeat them at page breaks.
  let wants-pieces = not _html() and (
    (has-own-stroke and it.stroke in (none, (:))) or it.column-gutter.len() > 0
  ) and (vrules.len() == 0 or it.row-gutter.len() == 0)
  if wants-pieces { watched = (watched + (0, nrows - 1)).dedup() }
  let (broken, split, pages, whole) = if watched.len() > 0 { _breaks(table-id) } else {
    (broken: (), split: (), pages: (:), whole: false)
  }
  let in-pieces = wants-pieces and whole

  for (y, markers) in by-row {
    let y = int(y)
    let (above, rules, thickness, below) = _spacing(markers, options)
    let half = thickness / 2

    // A rule after a header or before a footer lies inside it, together with all
    // of its space, so that both are repeated on every page. Any other rule sits
    // on the boundary, with the space shared between the rows. So does one next to a
    // header or footer with a fill, which would show on the wrong side of the rule.
    // One above a header that is repeated below another lies in the row before it, or it
    // would double the rule of the other.
    let is-above-sub = is-sub-header(y)
    let inside = if y == 0 or y == nrows { none } else if is-above-sub or groups.any(g => g.header and g.end == y) {
      if not is-filled(y - 1) { "header" }
    } else if groups.any(g => not g.header and g.start == y) { if not is-filled(y) { "footer" } }
    if inside == "header" { extra-bottom.at(y - 1) += above + thickness + below } else if inside == "footer" {
      extra-top.at(y) += above + thickness + below
    } else {
      if y == 0 { outer.top += above } else { extra-bottom.at(y - 1) += above + half }
      if y == nrows { outer.bottom += below } else { extra-top.at(y) += half + below }
    }

    // At a page break, a rule would double the one of the repeated header or footer.
    // It goes to the end of the page, where Typst's closing rule covers it.
    let at-break = has-breaks and y in split
    if at-break and (y - 1 in broken or is-above-sub or repeats.any(group => not group.header)) { rules = () }

    // Typst repeats the rules above and below a row that breaks on each of its pages.
    let is-repeated = repeats.len() > 0 and (y in broken or y - 1 in broken)

    let pieces = ()
    for rule in rules.filter(rule => rule.stroke != none) {
      let start = rule.start
      let end = if rule.end == none { ncols } else { rule.end }
      assert(end <= ncols, message: "tabsbook: cmidrule(" + str(start) + ", " + str(end) + ") in a table with " + str(ncols) + " columns")
      let amount(trim) = if trim == none { 0pt } else if trim == auto { options.trim.to-absolute() } else { trim.to-absolute() }
      let left = amount(rule.at("left", default: none))
      let right = amount(rule.at("right", default: none))

      // Where the rule meets a vertical one, the thinner of the two is interrupted,
      // or the vertical one if they are equal or it goes no further.
      let cuts = ()
      for (n, vrule) in vrules.enumerate() {
        let x = vrule.x
        if x < start or x > end or (x == start and left > 0pt) or (x == end and right > 0pt) { continue }
        let (up, down) = (is-shown(vrule.x, vrule.start, vrule.end, y - 1), is-shown(vrule.x, vrule.start, vrule.end, y))
        if up and down and vrule.stroke.thickness > rule.stroke.thickness {
          cuts.push((x: x, gap: options.midrule.below.to-absolute() + vrule.stroke.thickness / 2))
          continue
        }
        let (over, under) = if inside == "header" { (above + thickness + below, 0pt) } else if inside == "footer" {
          (0pt, above + thickness + below)
        } else { (above + half, half + below) }
        if up { vrules.at(n).gaps.at(y - 1).bottom = over }
        if down { vrules.at(n).gaps.at(y).top = under }
      }
      let (from, trim) = (start, left)
      for cut in cuts.sorted(key: cut => cut.x) {
        if cut.x > from {
          let gutter = if cut.x < ncols { _gutter-after(it.column-gutter, cut.x - 1) } else { 0pt }
          pieces.push((..rule, start: from, end: cut.x, left: trim, right: cut.gap - gutter))
        }
        (from, trim) = (cut.x, cut.gap)
      }
      if from < end { pieces.push((..rule, start: from, end: end, left: trim, right: right)) }
    }

    for (start, end, left, right, ..rule) in pieces {
      // The strokes of cells come twice at a row gutter.
      let has-gutter = it.row-gutter.len() > 0 and vrules.len() == 0 and 0 < y and y < nrows and (
        // Only Typst can repeat one between a header and the gutter.
        repeats.all(group => y != if group.header { group.end } else { group.start })
      )
      if inside == none and left == 0pt and right == 0pt and not at-break and not is-repeated and not is-above-sub and not has-gutter and not in-pieces {
        hlines.push((y: y, start: start, end: end, stroke: rule.stroke))
        continue
      }

      let gutter = if y > 0 and not at-break { _row-gutter-after(it.row-gutter, y - 1) } else { 0pt }
      // Drawn in pieces, in cells that together are as long as the rule. The cell
      // above goes first: at a page break, the rule stays below its row. Not if that
      // row breaks itself, as the cell may end on an earlier page, nor over a gutter,
      // as Typst draws a rule at the lower end of that.
      let under-first = inside == "footer" or (
        inside == none and not at-break and not is-above-sub and (y - 1 in broken or it.row-gutter.len() > 0)
      )
      // From the right: the cell to use at each column, if the end can be reached.
      let way = (str(end): none)
      for x in range(start, end).rev() {
        let over = if y > 0 { slots.at(_key(x, y - 1)) }
        let under = if y < nrows { slots.at(_key(x, y)) }
        if over == under { // a merged cell crosses the rule
          if str(x + 1) in way { way.insert(str(x), none) }
          continue
        }
        // A merged cell may start on an earlier page, and would leave the rule there.
        let is-tall = over != none and cells.at(over).rowspan > 1 and (inside == none or is-above-sub)
        let host = (if under-first or is-tall { (under, over) } else { (over, under) }).find(id => (
          id != none and cells.at(id).x == x and str(x + cells.at(id).colspan) in way
        ))
        if host != none { way.insert(str(x), host) }
      }
      if str(start) not in way and left == 0pt and right == 0pt {
        // Only Typst can draw it. At a page break its closing rule is there already.
        if not at-break { hlines.push((y: y, start: start, end: end, stroke: rule.stroke)) }
        continue
      }
      assert(
        str(start) in way,
        message: "tabsbook: cmidrule(" + str(start) + ", " + str(end)
          + ") starts or ends inside a merged cell, so it can't be drawn there",
      )
      let x = start
      while x < end {
        let host = way.at(str(x))
        if host == none { x += 1; continue }
        let next = x + cells.at(host).colspan
        let is-under = cells.at(host).y == y
        if at-break and is-under { x = next; continue } // would be below the repeated header
        // Next to a header or footer, all of the space is in its cells. Seen from the
        // other side, the rule is that much further away, and beyond the gutter.
        let offset = if inside == "header" { below + half } else if inside == "footer" { above + half } else { 0pt }
        // Typst's own lines stick out by half their weight, so untrimmed ends do too.
        let overhang = -rule.stroke.thickness / 2
        segments.at(host).push((
          side: if is-under { "top" } else { "bottom" },
          offset: if inside == none { if is-under { 0pt } else { -gutter } } else if is-under == (inside == "footer") {
            offset
          } else { -offset - gutter },
          left: if x != start { 0pt } else if left == 0pt { overhang } else { left },
          right: if next != end { -_gutter-after(it.column-gutter, next - 1) - _overlap } else if right == 0pt {
            overhang
          } else { right },
          stroke: rule.stroke,
          // Not again where the sub-header is repeated.
          page: if is-above-sub and is-under { pages.at(str(y), default: none) },
        ))
        x = next
      }
    }
  }

  let table-inset = _per-cell(it.inset)
  // The first of these that says something about the side. Typst's default of 5pt
  // can't be told apart from nothing, so for the table it counts as nothing.
  let find-inset(own, cell, side) = {
    let from-table = _side(table-inset(cell.x, cell.y), side)
    if from-table != auto and from-table + 0% + 0pt == 0% + 5pt { from-table = auto }
    let value = (_side(own, side), _side(table.cell.inset, side), from-table, _side(options.inset, side))
      .find(value => value not in (auto, none))
    if value == none { value = _latex-inset.at(side) }
    let value = value + 0% + 0pt
    value.ratio + value.length.to-absolute()
  }

  // Nearly all cells have no inset of their own, and get that of their column.
  let of-column = if type(it.inset) != function {
    range(ncols).map(x => {
      let sides = (:)
      for side in ("left", "right", "top", "bottom") { sides.insert(side, find-inset(auto, (x: x, y: 0), side)) }
      sides
    })
  }
  let inset-of(own, cell, side) = if own == auto and of-column != none { of-column.at(cell.x).at(side) } else {
    find-inset(own, cell, side)
  }

  // Rows where a vertical rule has to leave space get a piece drawn in the cell
  // beside it. Typst draws it in the other rows.
  let or-zero(gap) = if gap == none { 0pt } else { gap }
  let uprights = cells.map(_ => ())
  let no-gap = (top: none, bottom: none)
  // In a row that breaks, a cell only reaches its first page. Typst draws the line
  // there too, without the space.
  for (number, rule) in vrules.enumerate() {
    // How far to reach over the gutter to the next row, if nothing is in the way.
    let bridge(y) = if y < 0 or y + 1 >= nrows or not is-shown(rule.x, rule.start, rule.end, y) or not is-shown(rule.x, rule.start, rule.end, y + 1) { 0pt } else if (
      y + 1 in split or repeats.any(group => y + 1 == if group.header { group.start } else { group.end })
    ) { 0pt } else if (
      rule.gaps.at(y).bottom != none or rule.gaps.at(y + 1).top != none
    ) { 0pt } else { _row-gutter-after(it.row-gutter, y) }
    let rows = range(rule.start, calc.min(rule.end, nrows)).filter(y => is-shown(rule.x, rule.start, rule.end, y))
    // The cells to draw in. They have to end where the space is, which a merged one
    // may not. One that covers more rows takes care of them all.
    let hosts = (:)
    for y in rows.filter(y => y not in broken and (in-pieces or rule.gaps.at(y) != no-gap)) {
      let gap = rule.gaps.at(y)
      let host = (rule.x, rule.x - 1)
        .filter(x => 0 <= x and x < ncols)
        .map(x => slots.at(_key(x, y)))
        .filter(id => {
          let cell = cells.at(id)
          let end = cell.y + cell.rowspan
          (gap.top == none or cell.y == y) and (gap.bottom == none or end == y + 1) and (
            range(cell.y, end).all(y => y in rows)
          )
        })
        .sorted(key: id => cells.at(id).rowspan)
        .at(0, default: none)
      if host != none { hosts.insert(str(host), range(cells.at(host).y, cells.at(host).y + cells.at(host).rowspan)) }
    }
    let covered = hosts.values().flatten()
    let is-native(y) = y not in covered
    // Typst's lines stick out by half their weight. A piece that meets one stops
    // before that, as an overlap would show in a transparent colour.
    let reach(y, next) = {
      let meets = 0 <= next and next < nrows and is-shown(rule.x, rule.start, rule.end, next) and is-native(next)
      let open = if next > y { rule.gaps.at(y).bottom } else { rule.gaps.at(y).top } == none
      // Of two pieces that meet, the upper one crosses the gutter.
      let across = if next > y or meets { bridge(calc.min(y, next)) } else { 0pt }
      across - if meets and open { rule.stroke.thickness / 2 } else { 0pt }
    }
    for y in rows.filter(is-native) {
      // One line for all rows in a run, so that it also crosses their gutters.
      let last = if native.len() > 0 { native.last() }
      if last != none and last.at("run", default: none) == number and last.end == y and bridge(y - 1) == (
        _row-gutter-after(it.row-gutter, y - 1)
      ) { native.last().end = y + 1 } else {
        native.push((run: number, x: rule.x, start: y, end: y + 1, stroke: rule.stroke))
      }
    }
    for host in hosts.keys().map(int) {
      let cell = cells.at(host)
      let last = cell.y + cell.rowspan - 1
      uprights.at(host).push((
        at-start: cell.x == rule.x,
        top: or-zero(rule.gaps.at(cell.y).top) - reach(cell.y, cell.y - 1),
        bottom: or-zero(rule.gaps.at(last).bottom) - reach(last, last + 1),
        gutter: if cell.x == rule.x or rule.x >= ncols { 0pt } else { _gutter-after(it.column-gutter, rule.x - 1) },
        stroke: rule.stroke,
      ))
    }
  }

  let block-settings = (
    width: block.width, height: block.height, inset: block.inset, outset: block.outset,
    stroke: block.stroke, fill: block.fill, radius: block.radius, clip: block.clip,
    breakable: block.breakable,
  )
  let html = _html()
  let has-frame = not html and ("width", "height", "inset", "outset", "stroke", "fill", "radius", "clip").any(name => (
    block-settings.at(name) not in (_bare.at(name), none, (:))
  ))

  // Make rows with tall inline maths higher, as LaTeX does. The whole row gets the
  // space, so that its text stays on one baseline.
  if not html {
    let maths-top = extra-top.map(_ => 0pt)
    let maths-bottom = maths-top
    let items = children.map(child => if _is-group(child) { child.children } else { child }).flatten()
    for (id, item) in items.filter(item => item.func() not in (table.hline, table.vline)).enumerate() {
      let cell = cells.at(id)
      let is-cell = item.func() == table.cell
      let own = if is-cell { item.fields().at("inset", default: auto) } else { auto }
      let last = cell.y + cell.rowspan - 1
      for equation in _inline-maths(if is-cell { item.body } else { item }) {
        let (above, below) = _overhang(equation)
        let missing(length, side) = length - (0% + inset-of(own, cell, side)).length
        maths-top.at(cell.y) = calc.max(maths-top.at(cell.y), missing(above, "top"))
        maths-bottom.at(last) = calc.max(maths-bottom.at(last), missing(below, "bottom"))
      }
    }
    extra-top = extra-top.zip(maths-top).map(((a, b)) => a + b)
    extra-bottom = extra-bottom.zip(maths-bottom).map(((a, b)) => a + b)
  }

  // A row of empty cells is as high as a line, as in LaTeX. Not one that is missing.
  let line-height = if not html { measure[x].height }
  let first-filler = cells.len() - fillers.len()

  let has-placed(item) = {
    let body = if item.func() == table.cell { item.body } else { item }
    body.func() == place or body.fields().at("children", default: ()).any(it => it.func() == place)
  }
  let is-marked-row(cell) = cell.y in watched or cell.y + cell.rowspan - 1 in watched
  let drawn-cells = cells.zip(segments, uprights).map(((cell, segments, uprights)) => {
    not html and (segments.len() > 0 or uprights.len() > 0 or is-marked-row(cell))
  })
  // Keeps a line of text from becoming a paragraph beside something placed, with its
  // indent and show rules.
  let alone = pad.with(left: 0pt, right: 0pt, top: 0pt, bottom: 0pt)
  // Add what is drawn in a cell to `body`, which lies `inset` inside the cell.
  let surround(id, inset, body) = {
    let cell = cells.at(id)
    // The cell's width and side insets, seen from its content. A percentage inset
    // is relative to the whole cell.
    let (left, right) = (inset.left + 0%, inset.right + 0%)
    let width = (100% + left.length + right.length) / (1 - (left.ratio + right.ratio) / 100%)
    let left = width * (left.ratio / 100%) + left.length
    // In a cell that breaks across pages, what comes before the body ends up on the
    // first page and what comes after it on the last.
    let pieces(side) = _draw-segments(segments.at(id).filter(it => it.side == side), inset, left, width, is-rtl)
    let result = pieces("top")
    for piece in uprights.at(id) {
      let dx = if is-rtl { if piece.at-start { width - left } else { -left - piece.gutter } } else if piece.at-start {
        -left
      } else { width - left + piece.gutter }
      result += _upright(dx, inset.top - piece.top, inset.bottom - piece.bottom, piece.stroke)
    }
    result += body + pieces("bottom")
    if is-marked-row(cell) { _mark-row(result, table-id, cell, inset) } else { result }
  }

  let is-empty(id, body) = body in ([], [ ]) and not html and id < first-filler and cells.at(id).rowspan == 1
  let whole-inset(id, own) = {
    let cell = cells.at(id)
    let inset = (:)
    if own == auto and of-column != none { inset = of-column.at(cell.x) } else {
      for side in ("left", "right", "top", "bottom") { inset.insert(side, inset-of(own, cell, side)) }
    }
    inset.top += extra-top.at(cell.y)
    inset.bottom += extra-bottom.at(cell.y + cell.rowspan - 1)
    inset
  }

  let emit(id, item) = {
    let cell = cells.at(id)
    let fields = if item.func() == table.cell { item.fields() } else { (body: item) }
    let body = fields.remove("body")
    if is-empty(id, body) { body = block(.._bare, height: line-height) }
    let label = fields.remove("label", default: none)
    let inset = whole-inset(id, fields.at("inset", default: auto))

    // The body stays as it is where possible: rules such as `show table.cell` of the
    // `zero` package read it. What is drawn goes around the cell, see `draw` below. But
    // something placed in the cell has to see the whole height of the cell.
    let draws-inside = drawn-cells.at(id) and has-placed(item)
    if has-frame or draws-inside { body = { set block(..block-settings); body } }
    if draws-inside { body = surround(id, inset, if has-placed(item) { body } else { alone(body) }) }
    let result = table.cell(..fields, inset: inset, body)
    if label == none { result } else { [#result#label] }
  }

  // Tables inside the cells, and cells that other show rules make from these, also get
  // to the rules for cells below. The depth tells them apart.
  let depth = _depth() + 1
  let drawn = (:)
  let all-items = children.map(child => if _is-group(child) { child.children } else { child }).flatten()
  all-items = all-items.filter(item => item.func() not in (table.hline, table.vline))
  for (id, cell) in cells.enumerate() {
    if drawn-cells.at(id) { drawn.insert(_key(cell.x, cell.y), id) }
  }
  let draw(it) = {
    if outline.depth != depth { return it }
    set outline(depth: depth + 1)
    let id = drawn.at(_key(it.x, it.y), default: none)
    let alignment = align.alignment
    // Not `return`, which would drop the `set` rules.
    set block(.._bare) if id != none
    if id == none or (id < all-items.len() and has-placed(all-items.at(id))) { it } else {
      let body = alone({
        // The cell aligns its own content, but not what other rules put around it.
        set align(alignment)
        // With a frame, the body has the settings.
        set block(..if has-frame { _bare } else { block-settings })
        it
      })
      let result = surround(id, (left: 0pt, right: 0pt, top: 0pt, bottom: 0pt), body)
      if it.align == auto { result } else { align(it.align, result) }
    }
  }

  // The same for a cell of the original table, which has its own inset already.
  let fit(it) = {
    if outline.depth != depth { return it }
    set outline(depth: depth + 1)
    let id = slots.at(_key(it.x, it.y))
    let own = if id < all-items.len() and all-items.at(id).func() == table.cell {
      all-items.at(id).fields().at("inset", default: auto)
    } else { auto }
    let inset = whole-inset(id, own)
    if is-empty(id, it.body) { inset.top += line-height }
    let zero = (left: 0pt, right: 0pt, top: 0pt, bottom: 0pt)
    let alignment = align.alignment
    let result = if drawn-cells.at(id) and id < all-items.len() and has-placed(all-items.at(id)) {
      // It has to see the whole height of the cell, so nothing may come between.
      set block(.._bare)
      pad(..inset, surround(id, inset, { set block(..block-settings); it.body }))
    } else {
      let missing = _missing(inset, it.inset)
      set block(.._bare)
      let body = pad(..missing, {
        set align(alignment)
        set block(..block-settings)
        it
      })
      if drawn-cells.at(id) { surround(id, zero, body) } else { body }
    }
    if it.align == auto { result } else { align(it.align, result) }
  }
  let finish(result, strokes, base) = {
    // Tables in the cells get what the document sets.
    set table(stroke: base)
    set table.vline(start: 0)
    if not html and watched.len() > 0 { result += [#metadata(table-id)#label("tabsbook:done")] }
    if strokes != none { result += [#metadata((children: children, strokes: strokes, base: base))#label("tabsbook:plan")] }
    if html or (outer.top == 0pt and outer.bottom == 0pt) { result } else {
      set block(.._bare)
      pad(left: 0pt, right: 0pt, ..outer, {
        set block(..block-settings)
        result
      })
    }
  }

  // Typst tags the original table in a PDF, whatever this returns. So the original is what
  // gets laid out, once `with-plans` has given it the strokes. What it can't have that way
  // needs a new table.
  let strokes = if html or has-frame { none } else {
    _cell-strokes(it, all-items, cells, slots, ncols, nrows, hlines, native, broken + split.map(y => y - 1))
  }
  // Strokes from before the last change will do, or the changes take too many rounds.
  let has-strokes = if wants-pieces { in-pieces and hlines.len() == 0 and native.len() == 0 } else { not has-own-stroke }
  // In the first round no table has them yet. The original is in the right place already,
  // which saves the queries of the document a round.
  let is-first = not is-planned and not wants-pieces and query(label("tabsbook:plan")).len() == 0
  if strokes != none and (is-first or (is-planned and has-strokes)) {
    let result = {
      set outline(depth: depth)
      // The document's rules for tables still change the text size of this one.
      set text(size: size) if size != none
      show table.cell: fit
      it
    }
    return finish(result, strokes, base)
  }

  // The children again, in order. Markers go and cells get their new inset.
  let id = 0

  let filler-cells = fillers.enumerate().map(((n, at)) => (y: at.y, cell: emit(first-filler + n, table.cell(..at)[])))
  let rebuilt = ()
  for (number, child) in children.enumerate() {
    let group = groups.find(group => group.number == number)
    let items = ()
    for item in if group != none { child.children } else { (child,) } {
      if _marker-of(item) != none { continue }
      if item.func() == table.vline { continue }
      if item.func() == table.hline { items.push(item); continue }
      items.push(emit(id, item))
      id += 1
    }
    if group == none { rebuilt += items; continue }
    let within(y) = group.start <= y and y < group.end
    items += filler-cells.filter(filler => within(filler.y)).map(filler => filler.cell)
    let fields = child.fields()
    for name in ("children", "label") { let _ = fields.remove(name, default: none) }
    rebuilt.push((child.func())(..fields, ..items))
  }
  let in-group(y) = groups.any(group => group.start <= y and y < group.end)
  rebuilt += filler-cells.filter(filler => not in-group(filler.y)).map(filler => filler.cell)

  let fields = it.fields()
  for name in ("children", "label", "stroke") { let _ = fields.remove(name, default: none) }
  let result = table(..fields, stroke: none, ..rebuilt, ..hlines.map(line => table.hline(..line)), ..native.map(line => {
    let _ = line.remove("run", default: none)
    table.vline(..line)
  }))
  if not html {
    result = {
      set outline(depth: depth)
      show table.cell: draw
      show table.cell: set block(.._bare) if has-frame
      result
    }
  }
  finish(result, strokes, base)
}

/// Rebuild a table that contains markers, and return any other table unchanged.
/// The latter is also what stops the show rule from recursing.
#let rebuild(options, it) = {
  let is-marker(child) = _marker-of(child) != none
  let is-marked(child) = if _is-group(child) { child.children.any(is-marker) } else { is-marker(child) }
  // The original still has its markers when an outer `show: booktabs` gets to it.
  if calc.odd(_depth()) or not it.children.any(is-marked) { return it }
  if _html() { return _rebuild(options, it) }

  // The document's own rules for tables also see the new one. One that sets the text
  // size, such as `show table: set text(0.8em)`, must not shrink it a second time. How
  // much a gutter of 1em adds to a table with the same settings shows the size.
  let fields = it.fields()
  for name in ("children", "label") { let _ = fields.remove(name, default: none) }
  let height(n) = measure(table(..fields, row-gutter: n * 1em, ..([],) * (it.columns.len() + 1))).height
  let (old, new) = (text.size, height(2) - height(1))
  if new <= 0pt or calc.abs((new - old).pt()) < 0.001 { return _rebuild(options, it) }

  // Is it still to come, or has it been applied to `it`? A copy always gets it.
  let copy = table(..fields, ..it.children.filter(child => not is-marker(child)).map(child => {
    if not is-marked(child) { return child }
    let fields = child.fields()
    for name in ("children", "label") { let _ = fields.remove(name, default: none) }
    (child.func())(..fields, ..child.children.filter(item => not is-marker(item)))
  }))
  let (size, outer) = if measure(it) == measure(copy) { (new, old) } else { (old, old * (old / new)) }
  set text(size: size)
  context {
    let result = _rebuild(options, it, size: old)
    set text(size: outer)
    result
  }
}
