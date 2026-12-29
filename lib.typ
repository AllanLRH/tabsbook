// tabsbook: the commands, spacing and defaults of LaTeX's booktabs for Typst.
//
// This file has all that a document uses. The rule commands return markers, and
// `booktabs` sets up the show rule that replaces them. It adds space to the insets
// of the cells next to a rule, not rows or columns, so a table keeps its structure
// (also in HTML). How it does that starts in src/rebuild.typ.

#import "src/common.typ": nowhere
#import "src/rebuild.typ": rebuild
#import "src/strokes.typ": with-plans

// A marker is a labelled `table.hline`, since anything else would take up a cell.
// The label carries what a hline has no field for, with lengths as (pt, em).
#let _marker(kind, stroke: auto, start: 0, end: none, lengths: (:)) = {
  let data = (kind: kind, start: start, end: end)
  for (name, value) in lengths {
    data.insert(name, if type(value) == length { (value.abs.pt(), value.em) } else {
      assert(value in (auto, none), message: "tabsbook: " + kind + " " + name + " must be a length, got " + repr(value))
      if value == auto { "auto" }
    })
  }
  let stroke = if stroke == auto { (:) } else { (stroke: stroke) }
  // Typst would draw the line too, so it starts to the right of all columns.
  [#table.hline(start: nowhere, ..stroke)#label("tabsbook:" + json.encode(data, pretty: false))]
}

/// Rule above the table, LaTeX's `\toprule`.
///
/// - stroke (auto, none, stroke): Weight, colour or both. `auto` is the document default.
/// - above (auto, length): Space above the rule. `auto` is the document default.
/// - below (auto, length): Space below the rule. `auto` is the document default.
#let toprule(stroke: auto, above: auto, below: auto) = {
  _marker("toprule", stroke: stroke, lengths: (above: above, below: below))
}

/// Rule between the column headings and the data, LaTeX's `\midrule`.
/// Takes the same arguments as `toprule`.
#let midrule(stroke: auto, above: auto, below: auto) = {
  _marker("midrule", stroke: stroke, lengths: (above: above, below: below))
}

/// Rule below the table, LaTeX's `\bottomrule`.
/// Takes the same arguments as `toprule`.
#let bottomrule(stroke: auto, above: auto, below: auto) = {
  _marker("bottomrule", stroke: stroke, lengths: (above: above, below: below))
}

/// Rule across some of the columns, LaTeX's `\cmidrule`. Several in a row share
/// one line.
///
/// - start (int): First column, counted from 0.
/// - end (int): Column to stop before. LaTeX's `{1-2}` is `0, 2`.
/// - trim (none, str, length, dictionary): How much to cut off the ends. `"l"`,
///   `"r"` and `"lr"` cut the default amount, a length cuts both ends, and
///   `(left: .., right: ..)` sets each end (`auto` is the default amount).
/// - stroke, above, below: As for `toprule`.
#let cmidrule(start, end, trim: none, stroke: auto, above: auto, below: auto) = {
  assert(
    type(start) == int and type(end) == int and 0 <= start and start < end,
    message: "tabsbook: cmidrule(start, end) needs 0 <= start < end, got "
      + repr(start) + ", " + repr(end) + " (columns count from 0 and `end` is not included)",
  )
  let ends = if trim == none {
    (:)
  } else if type(trim) == str and trim.match(regex("^[lr]+$")) != none {
    (left: if "l" in trim { auto }, right: if "r" in trim { auto })
  } else if type(trim) == length {
    (left: trim, right: trim)
  } else if type(trim) == dictionary and trim.keys().all(key => key in ("left", "right")) {
    trim
  } else {
    panic("tabsbook: cmidrule trim must be none, \"l\", \"r\", \"lr\", a length or (left: .., right: ..), got " + repr(trim))
  }
  _marker(
    "cmidrule",
    start: start,
    end: end,
    stroke: stroke,
    lengths: (
      left: ends.at("left", default: none),
      right: ends.at("right", default: none),
      above: above,
      below: below,
    ),
  )
}

/// Extra space between two rows, LaTeX's `\addlinespace`. Next to a rule it
/// replaces the space the rule would have had on that side.
///
/// - amount (auto, length): `auto` is the document default.
#let addlinespace(..amount) = {
  let args = amount.pos()
  assert(
    args.len() <= 1 and amount.named().len() == 0 and args.all(a => a == auto or type(a) == length),
    message: "tabsbook: addlinespace takes at most one length",
  )
  _marker("addlinespace", stroke: none, lengths: (amount: args.at(0, default: auto)))
}

/// Typst's own cell padding, for `#show: booktabs.with(..typst-spacing)`. The rows
/// are 1.4 times as far apart as LaTeX's, so the space around rules is too. With
/// LaTeX's it would hardly stand out.
#let typst-spacing = (inset: 5pt, above-rule: 0.24em, below-rule: 0.39em, line-space: 0.7em)

/// Set up the document: `#show: booktabs`, or `#show: booktabs.with(..)` to
/// change defaults. Tables without any of the commands are left alone.
///
/// - heavy (none, stroke): Stroke of `toprule` and `bottomrule`, `\heavyrulewidth`.
/// - light (none, stroke): Stroke of `midrule`, `\lightrulewidth`.
/// - thin (none, stroke): Stroke of `cmidrule`, `\cmidrulewidth`.
/// - vertical (none, stroke): Stroke of a `table.vline` without its own, `\arrayrulewidth`.
/// - above-rule (length): Space above a rule, `\aboverulesep` (0.4ex).
/// - below-rule (length): Space below a rule, `\belowrulesep` (0.65ex).
/// - above-top (length): Space above `toprule`, `\abovetopsep`.
/// - below-bottom (length): Space below `bottomrule`, `\belowbottomsep`.
/// - cmidrule-trim (length): Default trim of `cmidrule`, `\cmidrulekern`.
/// - line-space (length): Default of `addlinespace`, `\defaultaddspace`.
/// - inset (relative, dictionary): Cell padding, replacing Typst's 5pt. Sides left
///   out keep LaTeX's row height and column gap. A table or cell with its own
///   inset keeps that.
#let booktabs(
  heavy: 0.08em,
  light: 0.05em,
  thin: 0.03em,
  vertical: 0.04em,
  above-rule: 0.172em,
  below-rule: 0.28em,
  above-top: 0pt,
  below-bottom: 0pt,
  cmidrule-trim: 0.5em,
  line-space: 0.5em,
  inset: (:),
  body,
) = {
  show table: it => rebuild((
    toprule: (stroke: heavy, above: above-top, below: below-rule),
    midrule: (stroke: light, above: above-rule, below: below-rule),
    bottomrule: (stroke: heavy, above: above-rule, below: below-bottom),
    cmidrule: (stroke: thin, above: above-rule, below: below-rule),
    vertical: vertical,
    trim: cmidrule-trim,
    line-space: line-space,
    inset: inset,
  ), it)
  show: with-plans
  body
}
