// Makes rows with tall inline maths higher, as LaTeX does. Typst lets it stick out.

#import "read.typ": body-of, field-of

/// The inline maths in a cell, each as a function that puts something in its place with
/// the same styles, together with the maths. Boxes, nested tables and the like take care
/// of their own height.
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

/// How far inline maths sticks out of its line, above and below. Typst allows up to 0.7 of
/// the paragraph leading, and makes the line taller for the rest.
#let _overhang((wrap, maths)) = {
  let slack = measure(wrap(box(height: 0.7 * par.leading))).height
  // With no leading, the line reaches as far as the maths or the text edges, whichever is
  // more. A huge edge on one side leaves the extent on the other.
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

/// The space each row needs at its `top` and `bottom` for inline maths, on top of the
/// insets. The whole row gets it, so that its text stays on one baseline.
#let maths-space(grid, find-inset) = {
  let (top, bottom) = ((0pt,) * grid.nrows, (0pt,) * grid.nrows)
  for (id, item) in grid.items.enumerate() {
    for equation in _inline-maths(body-of(item)) {
      let cell = grid.cells.at(id)
      let inset = find-inset(field-of(item, "inset"), cell)
      let (above, below) = _overhang(equation)
      top.at(cell.y) = calc.max(top.at(cell.y), above - inset.top.length)
      bottom.at(cell.last) = calc.max(bottom.at(cell.last), below - inset.bottom.length)
    }
  }
  (top: top, bottom: bottom)
}
