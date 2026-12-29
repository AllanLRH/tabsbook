// Lets Typst draw rules on the original table, as strokes of its cells.
//
// Typst tags the original table in a PDF, whatever a show rule returns, so that is what has
// to be laid out. But a show rule can't change the lines of the table it gets. So `rebuild`
// publishes a plan with the strokes, and `with-plans`, around the whole document, sets them
// in the next round of layout.

#import "common.typ": flatten-groups, key, nowhere

#let _plan-label = label("tabsbook:plan")

/// The strokes of the cells that make up `hlines` and `vlines`, by position and side.
/// Returns `none` if they can't, or if the table already has strokes that would show.
/// `apart` has the rows with a page break in them or right below.
#let cell-strokes(grid, hlines, vlines, apart) = {
  let (cells, slots, ncols, nrows) = grid
  let is-set(value) = value not in (none, auto)
  let sets-stroke(item) = is-set(item.fields().at("stroke", default: none))
  if table.cell.stroke not in ((:), none, auto) or grid.items.any(sets-stroke) { return none }
  // `with-plans` moves the start of vertical rules, but not one they set themselves.
  if grid.vlines.any(line => is-set(line.at("start", default: none)) or is-set(line.at("end", default: none))) {
    return none
  }
  // The strokes of cells stop at column gutters, and come twice at row gutters.
  let has-inner = vlines.len() > 0 or hlines.any(line => line.y not in (0, nrows))
  if has-inner and grid.row-gutter.len() > 0 { return none }

  // No closures in the loops: Typst would hash all cells for each of them.
  let sides = cells.map(_ => (:))
  for line in hlines {
    let x = line.start
    while x < line.end {
      let over = if line.y > 0 { slots.at(key(x, line.y - 1)) }
      let under = if line.y < nrows { slots.at(key(x, line.y)) }
      if over == under { x += 1; continue } // a merged cell crosses it
      let hosts = ()
      for (id, side) in ((over, "bottom"), (under, "top")) {
        if id == none { continue }
        let cell = cells.at(id)
        if cell.x == x and x + cell.colspan <= line.end { hosts.push((id: id, side: side, ..cell)) }
      }
      if hosts.len() == 0 { return none }
      // Typst repeats the strokes of a merged cell on every page the cell is on.
      let single = hosts.filter(host => host.rowspan == 1)
      if single.len() > 0 { hosts = single } else { hosts = hosts.slice(0, 1) }
      let host = hosts.at(0)
      if host.rowspan > 1 and apart.any(y => host.y <= y and y <= host.last) { return none }
      for host in hosts { sides.at(host.id).insert(host.side, line.stroke) }
      x += calc.min(..hosts.map(host => host.colspan))
    }
  }
  for line in vlines {
    if line.at("position", default: start) != start { return none }
    let y = line.start
    while y < line.end {
      let host = none
      for (x, side) in ((line.x, "left"), (line.x - 1, "right")) {
        if host != none or x < 0 or x >= ncols { continue }
        let id = slots.at(key(x, y))
        let cell = cells.at(id)
        if cell.y == y and cell.last < line.end { host = (id: id, side: side, last: cell.last) }
      }
      if host == none { return none }
      sides.at(host.id).insert(host.side, line.stroke)
      y = host.last + 1
    }
  }

  let strokes = (:)
  for (cell, sides) in cells.zip(sides) {
    if sides.len() > 0 { strokes.insert(key(cell.x, cell.y), sides) }
  }
  strokes
}

/// Goes next to a table to publish its plan: its children, which `with-plans` knows it by,
/// the strokes of its cells, and the `base` stroke that the document sets for tables.
#let plan-mark(children, strokes, base) = {
  [#metadata((children: children, strokes: strokes, base: base))#_plan-label]
}

/// Whether any table has published a plan yet.
#let has-plans() = query(_plan-label).len() > 0

/// The planned strokes as the `stroke` of a table. Without a position, it returns the base.
#let _planned(plan) = (x, y) => if x == none { plan.base } else { plan.strokes.at(key(x, y), default: (:)) }

/// What `with-plans` has done to the table `it`, for use in its show rule: whether it
/// `is-planned`, the `base` stroke that the document sets, and whether the table
/// `has-own-stroke` instead of the planned one.
#let plan-state(it) = {
  let is-planned = table.vline.start == nowhere
  (
    is-planned: is-planned,
    base: if is-planned { (table.stroke)(none, none) } else { table.stroke },
    has-own-stroke: is-planned and it.stroke != table.stroke,
  )
}

/// Gives the tables in `body` the strokes of their plans. This has to be done from outside,
/// before Typst lays out the lines of a table.
#let with-plans(body) = context {
  let plans = ()
  let seen = ()
  for plan in query(_plan-label).map(mark => mark.value) {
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
    show tables: set table.vline(start: nowhere)
    body
  })
}
