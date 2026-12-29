// Small helpers that several files need.

/// Where a line starts that Typst shouldn't draw: to the right of all columns.
#let nowhere = 1000000

/// Block settings that draw and add nothing. `pad`, `layout` and the insides of a cell
/// are blocks to Typst, so `set block(..)` in the document would give them an inset or a
/// frame too. A figure sets `breakable` to false, which makes what is placed at the bottom
/// of a cell end up on that of the page. The table itself still doesn't break.
#let bare = (
  width: auto, height: auto, inset: 0pt, outset: 0pt, stroke: none, fill: none, radius: 0pt, clip: false,
  breakable: true,
)

#let no-inset = (left: 0pt, right: 0pt, top: 0pt, bottom: 0pt)

#let is-group(child) = child.func() in (table.header, table.footer)
#let is-line(child) = child.func() in (table.hline, table.vline)

/// The children of a table, with those of its headers and footers in their place.
#let flatten-groups(children) = children.map(child => if is-group(child) { child.children } else { child }).flatten()

/// `fields` without some of them, to make a new element from the rest.
#let without(fields, ..names) = {
  for name in names.pos() { let _ = fields.remove(name, default: none) }
  fields
}

/// The key of a table position in a dictionary.
#let key(x, y) = str(x) + "," + str(y)

/// One side of an inset given as a single value or a dictionary, else `auto`.
#let side-of(inset, side) = {
  if type(inset) != dictionary { return inset }
  let axis = if side in ("left", "right") { "x" } else { "y" }
  inset.at(side, default: inset.at(axis, default: inset.at("rest", default: auto)))
}

/// A setting of a table, such as its `inset`, as a function of the cell's column and row.
#let per-cell(setting) = if type(setting) == function { setting } else if type(setting) == array {
  (x, y) => if setting.len() > 0 { setting.at(calc.rem(x, setting.len())) } else { auto }
} else { (x, y) => setting }

/// A length or ratio, or both, without anything relative to the text size.
#let absolute(value) = {
  if value in (auto, none) { return 0% + 0pt }
  let value = value + 0% + 0pt
  value.ratio + value.length.to-absolute()
}

/// The first of several strokes, with what it leaves open filled in from the rest.
#let merge-strokes(..layers) = {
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

/// The width of the gutter after a column, for horizontal rules to cross.
#let column-gutter-after(gutters, column) = {
  if type(gutters) != array or gutters.len() == 0 { return 0pt }
  let gutter = gutters.at(calc.min(column, gutters.len() - 1))
  if gutter == auto { return 0pt }
  assert(
    type(gutter) != fraction and (gutter + 0%).ratio == 0%,
    message: "tabsbook: a rule can't be drawn across a column-gutter of " + repr(gutter) + ", use a length",
  )
  (gutter + 0% + 0pt).length.to-absolute()
}

/// The height of the gutter after a row, for vertical rules to cross. One that isn't a
/// length is left open.
#let row-gutter-after(gutters, row) = {
  let gutter = if gutters.len() == 0 { 0pt } else { gutters.at(calc.min(row, gutters.len() - 1)) }
  if type(gutter) in (length, relative) { (gutter + 0%).length.to-absolute() } else { 0pt }
}

/// Whether tables run from right to left, as Typst decides it.
#let is-rtl() = if text.dir == auto {
  text.lang in ("ar", "dv", "fa", "he", "ks", "pa", "ps", "sd", "ug", "ur", "yi")
} else { text.dir == rtl }
