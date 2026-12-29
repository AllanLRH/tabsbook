// The show rule behind `booktabs`: turns the markers in a table into space and rules.
//
//   read.typ        finds the position of every cell and marker
//   breaks.typ      finds page breaks, from the previous round of layout
//   horizontal.typ  decides on the space, and who draws each horizontal rule
//   vertical.typ    does the same for vertical rules
//   insets.typ, maths.typ   the space cells have without rules
//   strokes.typ     lets Typst draw rules, as strokes of the original table's cells
//   cells.typ, draw.typ     give cells their inset, and the rules that Typst can't draw

#import "common.typ": bare, is-group, is-rtl, nowhere, without
#import "read.typ": has-markers, marker-of, read-grid, without-markers
#import "breaks.typ": end-mark, find-breaks, no-breaks, rows-to-watch
#import "horizontal.typ": cut-crossings, place-horizontals, resolve-boundaries, rule-space
#import "vertical.typ": place-verticals, read-verticals
#import "insets.typ": inset-finder
#import "maths.typ": maths-space
#import "strokes.typ": cell-strokes, has-plans, plan-mark, plan-state
#import "cells.typ": block-settings, cell-functions, has-frame
#import "draw.typ": draw-around

#let _is-html() = dictionary(std).at("target", default: () => "paged")() == "html"

/// `outline.depth` counts up by one for a table and for its cells. It is inherited, readable
/// and of no use in a cell. Odd inside a table that `rebuild` has been at, even elsewhere.
#let _depth() = if outline.depth == none or outline.depth < nowhere { nowhere } else { outline.depth }

/// A new table in place of `it`, without markers. Its cells come from `new-cell`, also those
/// for empty places, and Typst draws `hlines` and `vlines`.
#let _new-table(it, grid, new-cell, hlines, vlines) = {
  let first-filler = grid.items.len()
  let fillers = grid.cells.slice(first-filler).enumerate().map(((n, cell)) => (
    y: cell.y,
    cell: new-cell(first-filler + n, table.cell(x: cell.x, y: cell.y)[]),
  ))
  let fillers-in(is-inside) = fillers.filter(filler => is-inside(filler.y)).map(filler => filler.cell)

  // The children in their original order.
  let children = ()
  let id = 0
  for (number, child) in it.children.enumerate() {
    let items = ()
    for item in if is-group(child) { child.children } else { (child,) } {
      if marker-of(item) != none or item.func() == table.vline { continue }
      if item.func() == table.hline { items.push(item); continue }
      items.push(new-cell(id, item))
      id += 1
    }
    if is-group(child) {
      let group = grid.groups.find(group => group.number == number)
      items += fillers-in(y => group.start <= y and y < group.end)
      children.push((child.func())(..without(child.fields(), "children", "label"), ..items))
    } else { children += items }
  }
  children += fillers-in(y => not grid.groups.any(group => group.start <= y and y < group.end))

  table(
    ..without(it.fields(), "children", "label", "stroke"),
    stroke: none,
    ..children,
    ..hlines.map(line => table.hline(..line)),
    ..vlines.map(line => table.vline(..line)),
  )
}

/// The table `it` without its markers and with their settings applied. `size` is the text
/// size around it, if the document's rules for tables are to change it once more.
#let _lay-out(options, it, size: none) = {
  let html = _is-html()
  let grid = read-grid(it)
  let (is-planned, base, has-own-stroke) = plan-state(it)
  let (verticals, far-lines) = read-verticals(grid, options)

  // Without strokes, or with column gutters, which those of cells don't cross, all rules are
  // drawn in the cells, if the table is on one page. Only Typst can repeat them at breaks.
  let wants-pieces = not html and (
    (has-own-stroke and it.stroke in (none, (:))) or it.column-gutter.len() > 0
  ) and (verticals.len() == 0 or it.row-gutter.len() == 0)

  let watched = rows-to-watch(grid, verticals)
  if wants-pieces { watched = (watched + (0, grid.nrows - 1)).dedup() }
  // Not `here()`, which changes with the strokes.
  let table-id = it.location()
  let breaks = if watched.len() > 0 { find-breaks(table-id) } else { no-breaks }
  let in-pieces = wants-pieces and breaks.whole

  // Who draws what.
  let boundaries = resolve-boundaries(grid, options, breaks)
  let (outer, ..space) = rule-space(boundaries, grid.nrows)
  let (boundaries, verticals) = cut-crossings(grid, options, boundaries, verticals)
  let (hlines, segments) = place-horizontals(grid, boundaries, breaks, verticals.len() > 0, in-pieces)
  let (lines, uprights) = place-verticals(grid, verticals, breaks, in-pieces)
  let vlines = far-lines + lines

  // The cells.
  let find-inset = inset-finder(grid, options)
  if not html {
    let maths = maths-space(grid, find-inset)
    for side in ("top", "bottom") { space.at(side) = space.at(side).zip(maths.at(side)).map(((a, b)) => a + b) }
  }
  let is-watched = grid.cells.map(cell => cell.y in watched or cell.last in watched)
  let is-drawn = segments.zip(uprights, is-watched).map(((segments, uprights, is-watched)) => {
    not html and (segments.len() > 0 or uprights.len() > 0 or is-watched)
  })
  let rtl = is-rtl()
  let draw(id, body, inset) = draw-around(
    body, grid.cells.at(id), inset, segments.at(id), uprights.at(id), rtl, if is-watched.at(id) { table-id },
  )
  let blocks = block-settings()
  let framed = not html and has-frame(blocks)
  let depth = _depth() + 1
  let cell-functions = cell-functions(
    grid, find-inset, space, is-drawn, draw, blocks, depth, if not html { measure[x].height },
  )

  // The original table is laid out if strokes of its cells can draw the rules, once they are
  // set. See strokes.typ.
  let strokes = if not html and not framed {
    cell-strokes(grid, hlines, vlines, breaks.broken + breaks.split.map(y => y - 1))
  }
  // Strokes from before the last change will do, or the changes take too many rounds.
  let has-strokes = is-planned and if wants-pieces {
    in-pieces and hlines.len() == 0 and vlines.len() == 0
  } else { not has-own-stroke }
  // In the first round no table has them yet. The original is in the right place already,
  // which saves the queries of the document a round.
  let is-first = not is-planned and not wants-pieces and not has-plans()

  let result = if strokes != none and (has-strokes or is-first) {
    set outline(depth: depth)
    // The document's rules for tables still change the text size of this one.
    set text(size: size) if size != none
    show table.cell: cell-functions.dress-original
    it
  } else {
    let new = _new-table(it, grid, cell-functions.new-cell, hlines, vlines)
    if html { new } else {
      set outline(depth: depth)
      show table.cell: cell-functions.dress-new
      show table.cell: set block(..bare) if framed
      new
    }
  }

  // Tables in the cells get what the document sets.
  set table(stroke: base)
  set table.vline(start: 0)
  if not html and watched.len() > 0 { result += end-mark(table-id) }
  if strokes != none { result += plan-mark(it.children, strokes, base) }
  if html or (outer.top == 0pt and outer.bottom == 0pt) { result } else {
    set block(..bare)
    pad(left: 0pt, right: 0pt, ..outer, {
      set block(..blocks)
      result
    })
  }
}

/// The text size inside a table with the settings of `it`, after the document's rules for
/// tables: how much a gutter of 1em adds to its height.
#let _size-in-table(it) = {
  let fields = without(it.fields(), "children", "label")
  let height(n) = measure(table(..fields, row-gutter: n * 1em, ..([],) * (it.columns.len() + 1))).height
  height(2) - height(1)
}

/// The show rule for tables. Lays out one that contains markers, and returns any other
/// unchanged. The latter is also what stops the show rule from recursing.
#let rebuild(options, it) = {
  // The original still has its markers when an outer `show: booktabs` gets to it.
  if calc.odd(_depth()) or not has-markers(it) { return it }
  if _is-html() { return _lay-out(options, it) }

  // The document's own rules for tables also see the result. One that sets the text size,
  // such as `show table: set text(0.8em)`, must not shrink it a second time.
  let (old, new) = (text.size, _size-in-table(it))
  if new <= 0pt or calc.abs((new - old).pt()) < 0.001 { return _lay-out(options, it) }

  // Is it still to come, or has it been applied to `it`? A copy always gets it.
  let is-to-come = measure(it) == measure(without-markers(it))
  let (size, outer) = if is-to-come { (new, old) } else { (old, old * (old / new)) }
  set text(size: size)
  context {
    let result = _lay-out(options, it, size: old)
    set text(size: outer)
    result
  }
}
