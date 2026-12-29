// Reads a table: its markers, and the position of every cell and line.

#import "common.typ": flatten-groups, is-group, is-line, key, without

/// The settings in a marker made by `_marker` in lib.typ, or `none` for any other child.
#let marker-of(child) = {
  if child.func() != table.hline or not child.has("label") { return none }
  let name = str(child.label)
  if not name.starts-with("tabsbook:") { return none }
  let marker = json(bytes(name.slice("tabsbook:".len())))
  for (key, value) in marker {
    if value == "auto" { marker.insert(key, auto) } else if type(value) == array {
      marker.insert(key, value.at(0) * 1pt + value.at(1) * 1em)
    }
  }
  (..marker, stroke: child.fields().at("stroke", default: auto))
}

/// Whether a table has any markers.
#let has-markers(it) = flatten-groups(it.children).any(child => marker-of(child) != none)

/// The table without its markers and otherwise the same.
#let without-markers(it) = {
  let unmarked(children) = children.filter(child => marker-of(child) == none)
  let children = unmarked(it.children).map(child => {
    if not is-group(child) { return child }
    (child.func())(..without(child.fields(), "children", "label"), ..unmarked(child.children))
  })
  table(..without(it.fields(), "children", "label"), ..children)
}

/// Follows Typst's own placement (`resolve_cellgrid` in
/// typst-library/src/layout/grid/resolve.rs). See `read-grid` for what it returns.
///
/// It is one long function because a call for each cell would have to pass `slots`, and
/// Typst hashes all arguments of a call.
#let _place(children, ncols) = {
  let (cells, markers, vlines, groups, group-rows) = ((), (), (), (), ())
  let slots = (:)
  let auto-index = 0

  for (number, child) in children.enumerate() {
    let grouped = is-group(child)
    let index = auto-index
    let first-row = 0
    if grouped {
      first-row = calc.ceil(index / ncols)
      while range(ncols).any(x => key(x, first-row) in slots) { first-row += 1 }
      index = first-row * ncols
    }
    let (start, end) = (none, none)
    let had-auto = false

    for item in if grouped { child.children } else { (child,) } {
      let marker = marker-of(item)
      if marker != none {
        // Below rows that are entirely covered from above: the next cell comes after them.
        let row = calc.ceil(index / ncols)
        while range(ncols).all(x => {
          let id = slots.at(key(x, row), default: none)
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
      if is-line(item) { continue }

      let fields = if item.func() == table.cell { item.fields() } else { (:) }
      let colspan = fields.at("colspan", default: 1)
      let rowspan = fields.at("rowspan", default: 1)
      let x = fields.at("x", default: auto)
      let y = fields.at("y", default: auto)
      if x == auto and y == auto {
        had-auto = true
        while true {
          (x, y) = (calc.rem(index, ncols), calc.quo(index, ncols))
          if key(x, y) in slots { index += 1 } else if y in group-rows {
            index = (y + 1) * ncols
          } else { break }
        }
        index += if colspan == ncols { colspan * rowspan } else { colspan }
      } else if y == auto {
        y = first-row
        while key(x, y) in slots or y in group-rows { y += 1 }
      } else if x == auto {
        x = range(ncols).find(x => key(x, y) not in slots)
        // The row is full. Typst reports it when it lays out the table.
        if x == none { x = 0 }
      }

      for row in range(y, y + rowspan) {
        for column in range(x, x + colspan) { slots.insert(key(column, row), cells.len()) }
      }
      let last = y + rowspan - 1
      cells.push((x: x, y: y, last: last, colspan: colspan, rowspan: rowspan))
      start = if start == none { y } else { calc.min(start, y) }
      end = if end == none { last + 1 } else { calc.max(end, last + 1) }
    }

    if grouped {
      if start == none { (start, end, had-auto) = (first-row, first-row + 1, true) }
      group-rows += range(start, end)
      let fields = child.fields()
      groups.push((
        number: number,
        is-header: child.func() == table.header,
        start: start,
        end: end,
        repeat: fields.at("repeat", default: true),
        level: fields.at("level", default: 1),
      ))
      if had-auto { auto-index = end * ncols }
    } else { auto-index = index }
  }

  let nrows = calc.max(0, ..cells.map(cell => cell.last + 1), ..groups.map(group => group.end))
  (cells: cells, markers: markers, vlines: vlines, slots: slots, groups: groups, nrows: nrows)
}

/// How many markers come after everything else in a table.
#let _count-trailing(children) = {
  let trailing = children.rev().position(child => not is-line(child))
  if trailing == none { return 0 }
  children.slice(children.len() - trailing).filter(child => marker-of(child) != none).len()
}

/// Everything about a table that doesn't depend on its rules:
///
/// - `children`, `fill`, `inset`, `column-gutter`, `row-gutter`: as in the table.
/// - `ncols`, `nrows`: its size.
/// - `cells`: the position and size of each cell in document order, with the `last` row it
///   covers. After those of the document come the ones for empty places.
/// - `items`: what the document has for each cell. Empty places have none.
/// - `slots`: from the `key` of a position to an index into `cells`.
/// - `groups`: the headers and footers, with their rows (`end` isn't included).
/// - `vlines`: the fields of the vertical lines.
/// - `boundaries`: pairs of a row and the markers above it, `nrows` for those at the end.
#let read-grid(it) = {
  let children = it.children
  let ncols = calc.max(1, it.columns.len())
  let (cells, markers, vlines, slots, groups, nrows) = _place(children, ncols)

  // What comes last goes below everything, also cells with a `y` of their own.
  for n in range(markers.len() - _count-trailing(children), markers.len()) { markers.at(n).y = nrows }

  // Every row next to a rule needs cells to hold the space and the rule. Typst would fill
  // the empty places in the same way.
  for y in range(nrows) {
    for x in range(ncols) {
      if key(x, y) not in slots {
        slots.insert(key(x, y), cells.len())
        cells.push((x: x, y: y, last: y, colspan: 1, rowspan: 1))
      }
    }
  }

  let by-row = (:)
  for marker in markers { by-row.insert(str(marker.y), by-row.at(str(marker.y), default: ()) + (marker,)) }
  (
    children: children, fill: it.fill, inset: it.inset, column-gutter: it.column-gutter, row-gutter: it.row-gutter,
    ncols: ncols, nrows: nrows,
    cells: cells, items: flatten-groups(children).filter(child => not is-line(child)), slots: slots,
    groups: groups, vlines: vlines, boundaries: by-row.pairs().map(((y, markers)) => (int(y), markers)),
  )
}

/// The row boundary between a header or footer and the body of the table.
#let inner-edge(group) = if group.is-header { group.end } else { group.start }

/// Whether a header starts at `y` that is repeated below another one, not instead of it.
#let is-sub-header(groups, y) = groups.any(group => group.is-header and group.start == y and groups.any(other => (
  other.repeat and other.is-header and other.end < y and other.level < group.level
)))

/// The body of what the document has for a cell, and a setting of its own, such as `inset`.
#let body-of(item) = if item.func() == table.cell { item.body } else { item }
#let field-of(item, name) = if item.func() == table.cell { item.fields().at(name, default: auto) } else { auto }
