// Draws the pieces of rules that belong to a cell.

#import "breaks.typ": mark-cell

/// A line that ignores `set line(..)` in the document.
#let _line(length, angle, stroke) = line(start: (0pt, 0pt), end: none, length: length, angle: angle, stroke: stroke)

/// The pieces of horizontal rules in a cell, see `place-horizontals`. `left` and `width` are
/// the inset and the cell's width seen from its content.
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

/// A vertical line from `above` over the top of the surrounding cell's content to `below`
/// under its bottom. A cell can't ask for its own height, so it is found from the positions
/// of two marks. A third mark 100pt down gives the scale, for tables inside `scale` or
/// `rotate`.
#let _draw-upright(dx, above, below, stroke) = {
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

/// `body` with everything that is drawn in its cell. `inset` is how far the edges of the
/// cell are from `body`, and `table-id` is for the marks of a watched cell, else `none`.
#let draw-around(body, cell, inset, segments, uprights, is-rtl, table-id) = {
  // The cell's width and side insets, seen from its content. A percentage inset is relative
  // to the whole cell.
  let (left, right) = (inset.left + 0%, inset.right + 0%)
  let width = (100% + left.length + right.length) / (1 - (left.ratio + right.ratio) / 100%)
  let left = width * (left.ratio / 100%) + left.length

  // In a cell that breaks across pages, what comes before the body ends up on the first
  // page and what comes after it on the last.
  let pieces(side) = _draw-segments(segments.filter(it => it.side == side), inset, left, width, is-rtl)
  let result = {
    pieces("top")
    for piece in uprights {
      let is-left = piece.at-start != is-rtl
      let dx = if is-left { -left } else { width - left }
      if not piece.at-start { dx += if is-rtl { -piece.gutter } else { piece.gutter } }
      _draw-upright(dx, inset.top - piece.top, inset.bottom - piece.bottom, piece.stroke)
    }
    body
    pieces("bottom")
  }
  if table-id == none { result } else { mark-cell(result, table-id, cell, inset) }
}
