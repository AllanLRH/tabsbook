// Gives cells their inset and what is drawn in them.

#import "common.typ": absolute, bare, key, no-inset, side-of
#import "read.typ": body-of, field-of

/// The block settings of the document, which `bare` takes away from what tabsbook adds.
#let block-settings() = (
  width: block.width, height: block.height, inset: block.inset, outset: block.outset,
  stroke: block.stroke, fill: block.fill, radius: block.radius, clip: block.clip,
  breakable: block.breakable,
)

/// Whether block settings change more than `breakable`, such as a frame round all blocks.
#let has-frame(settings) = settings.pairs().any(((name, value)) => (
  name != "breakable" and value not in (bare.at(name), none, (:))
))

/// Whether something is placed in the cell. It has to see the whole height of the cell.
#let _has-placed(item) = {
  let body = body-of(item)
  body.func() == place or body.fields().at("children", default: ()).any(it => it.func() == place)
}

/// What `inset` has more than `own` on each side. (Typst remembers the result for the next
/// cell with the same.)
#let _missing(inset, own) = {
  for (side, value) in inset { ((side): value - absolute(side-of(own, side))) }
}

/// The functions that give a cell its inset and rules. They are made once for each table,
/// as Typst hashes what a function captures when it is made, and its arguments in each call.
///
/// - `new-cell(id, item)`: the cell for a rebuilt table. `item` is what the document has.
/// - `dress-new(it)`: `show table.cell` rule for the cells of a rebuilt table.
/// - `dress-original(it)`: the same for those of the original table, which has other insets.
///
/// `space` is what the rows get on top of the insets from `find-inset`. `is-drawn` says for
/// each cell whether `draw(id, body, inset)` adds anything to it. `blocks` are the block
/// settings of the document, and `depth` is the `outline.depth` of the table's cells.
/// `line-height` is the least height of an empty cell, or `none`.
#let cell-functions(grid, find-inset, space, is-drawn, draw, blocks, depth, line-height) = {
  let (cells, items, slots) = grid
  let has-frame = has-frame(blocks)
  let holds-placed(id) = id < items.len() and _has-placed(items.at(id))

  let whole-inset(id, own) = {
    let cell = cells.at(id)
    let inset = find-inset(own, cell)
    inset.top += space.top.at(cell.y)
    inset.bottom += space.bottom.at(cell.last)
    inset
  }

  // A row of empty cells is as high as a line, as in LaTeX. Not one that is missing.
  let is-empty(id, body) = (
    line-height != none and body in ([], [ ]) and id < items.len() and cells.at(id).rowspan == 1
  )

  // Rules such as `show table.cell` of the `zero` package read the body of a cell, so it
  // stays as it is where possible, and what is drawn goes around the cell. `pad` keeps a
  // line of text from becoming a paragraph beside something placed, with its indent and show
  // rules, even if `padding` is zero.
  let dress(id, it, padding) = {
    let alignment = align.alignment
    let body = pad(..padding, {
      // The cell aligns its own content, but not what other rules put around it.
      set align(alignment)
      // With a frame, the body has the settings, from `new-cell`.
      set block(..if has-frame { bare } else { blocks })
      it
    })
    let result = if is-drawn.at(id) { draw(id, body, no-inset) } else { body }
    if it.align == auto { result } else { align(it.align, result) }
  }

  let new-cell(id, item) = {
    let fields = if item.func() == table.cell { item.fields() } else { (body: item) }
    let body = fields.remove("body")
    let label = fields.remove("label", default: none)
    let inset = whole-inset(id, fields.at("inset", default: auto))
    if is-empty(id, body) { body = block(..bare, height: line-height) }
    let draws-inside = is-drawn.at(id) and _has-placed(item)
    if has-frame or draws-inside { body = { set block(..blocks); body } }
    if draws-inside { body = draw(id, body, inset) }
    let result = table.cell(..fields, inset: inset, body)
    if label == none { result } else { [#result#label] }
  }

  // Tables inside the cells, and cells that other show rules make from these, also get to
  // the two rules below. The depth tells them apart. Neither may use `return` after a `set`,
  // which would drop it.
  let dress-new(it) = {
    if outline.depth != depth { return it }
    set outline(depth: depth + 1)
    let id = slots.at(key(it.x, it.y))
    set block(..bare) if is-drawn.at(id)
    if is-drawn.at(id) and not holds-placed(id) { dress(id, it, no-inset) } else { it }
  }

  let dress-original(it) = {
    if outline.depth != depth { return it }
    set outline(depth: depth + 1)
    set block(..bare)
    let id = slots.at(key(it.x, it.y))
    let own = if id < items.len() { field-of(items.at(id), "inset") } else { auto }
    let inset = whole-inset(id, own)
    if is-empty(id, it.body) { inset.top += line-height }
    if is-drawn.at(id) and holds-placed(id) {
      // Nothing may come between the cell and its body.
      let result = pad(..inset, draw(id, { set block(..blocks); it.body }, inset))
      if it.align == auto { result } else { align(it.align, result) }
    } else {
      dress(id, it, _missing(inset, it.inset))
    }
  }

  (new-cell: new-cell, dress-new: dress-new, dress-original: dress-original)
}
