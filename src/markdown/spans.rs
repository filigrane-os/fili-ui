//! Coloured and styled text (the spans of Fili Layout: `<!--fili: color=red-->text<!--/fili-->`): how a selection gets a
//! colour or a style, what happens to the comments while the text around them is edited, and how the text is drawn (rich
//! text of the editor, HTML that is sent or printed). Positions are bytes; the QML side counts in UTF-16 units
//! ([`byte_at`], [`units_at`]).
use comrak::nodes::{AstNode, NodeValue};
use fili_layout::annotation::{SPAN_CLOSE, SPAN_OPEN, parse_items, write_span_open};
use fili_layout::style::{
    Origin, find_front_matter, link_target, overlay, read_page, valid_style_name,
};
use fili_layout::vocab::is_colour;
use fili_layout::{Context, Document, Item, Pairs, StyleDef, Styles};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::fmt::Write as _;
use std::ops::Range;

/// Put before a comment that starts a line: Markdown would read the whole line as raw HTML. A noncharacter, which no text
/// holds, taken out of what is made from the Markdown
pub const GUARD: char = '\u{FDD0}';

pub fn byte_at(text: &str, units: usize) -> usize {
    let mut n = 0;
    text.char_indices()
        .find(|(_, c)| {
            let here = n >= units;
            n += c.len_utf16();
            here
        })
        .map_or(text.len(), |(i, _)| i)
}

pub fn units_at(text: &str, byte: usize) -> usize {
    text[..byte].encode_utf16().count()
}

/// The text holds the comment of a span
pub fn any(text: &str) -> bool {
    text.contains(SPAN_OPEN) || text.contains(SPAN_CLOSE)
}

/// The text without the comments of its spans, for a list, a search or an excerpt
pub fn stripped(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut at = 0;
    for (c, _) in tokens(text) {
        out.push_str(&text[at..c.start]);
        at = c.end;
    }
    out.push_str(&text[at..]);
    out
}

#[derive(Clone, Debug)]
pub struct Span {
    pub open: Range<usize>,
    /// None: it runs to the end of the text
    pub close: Option<Range<usize>>,
    pub items: Vec<Item>,
}

impl Span {
    fn content(&self, text: &str) -> Range<usize> {
        self.open.end..self.close.as_ref().map_or(text.len(), |c| c.start)
    }
    fn covers(&self, text: &str, r: &Range<usize>) -> bool {
        let c = self.content(text);
        c.start <= r.start && r.end <= c.end
    }
    fn whole(&self, text: &str) -> Range<usize> {
        self.open.start..self.close.as_ref().map_or(text.len(), |c| c.end)
    }
}

enum Comment {
    /// None: its keys cannot be read, it opens nothing
    Open(Option<Vec<Item>>),
    Close,
}

/// The comments of the text in order, code left out
fn tokens(text: &str) -> Vec<(Range<usize>, Comment)> {
    let mut out = Vec::new();
    if !any(text) {
        return out;
    }
    let mut i = 0;
    while let Some(next) = text[i..].find(['`', '<']) {
        i += next;
        let rest = &text[i..];
        if rest.starts_with('`') {
            i += code_len(rest);
        } else if rest.starts_with(SPAN_CLOSE) {
            out.push((i..i + SPAN_CLOSE.len(), Comment::Close));
            i += SPAN_CLOSE.len();
        } else if let Some(end) = rest
            .starts_with(SPAN_OPEN)
            .then(|| rest.find("-->"))
            .flatten()
        {
            let items = parse_items(&rest[SPAN_OPEN.len()..end], 0).ok();
            out.push((i..i + end + 3, Comment::Open(items)));
            i += end + 3;
        } else {
            i += 1;
        }
    }
    out
}

/// The spans of the text of one block, outer ones first
pub fn scan(text: &str) -> Vec<Span> {
    let mut spans: Vec<Span> = Vec::new();
    let mut unclosed: Vec<usize> = Vec::new();
    for (range, comment) in tokens(text) {
        match comment {
            Comment::Open(Some(items)) => {
                unclosed.push(spans.len());
                spans.push(Span {
                    open: range,
                    close: None,
                    items,
                });
            }
            Comment::Open(None) => {}
            Comment::Close => {
                if let Some(s) = unclosed.pop() {
                    spans[s].close = Some(range);
                }
            }
        }
    }
    spans
}

/// Length of the code `text` starts with, or of its backticks when they do not close
fn code_len(text: &str) -> usize {
    let run = text.bytes().take_while(|b| *b == b'`').count();
    let mut at = run;
    while let Some(f) = text[at..].find('`') {
        at += f;
        let len = text[at..].bytes().take_while(|b| *b == b'`').count();
        at += len;
        if len == run {
            return at;
        }
    }
    run
}

/// Every comment of the spans, in order
fn comments(text: &str) -> Vec<Range<usize>> {
    let mut all: Vec<_> = scan(text)
        .into_iter()
        .flat_map(|s| std::iter::once(s.open).chain(s.close))
        .collect();
    all.sort_by_key(|c| c.start);
    all
}

/// `change` made to the part `range` of the text, but for the comments
pub fn between(text: &str, range: Range<usize>, change: impl Fn(&str) -> String) -> String {
    let mut out = String::new();
    let mut at = range.start;
    for (c, _) in tokens(text) {
        if c.end <= at || c.start >= range.end {
            continue;
        }
        let (start, end) = (c.start.max(at), c.end.min(range.end));
        out.push_str(&change(&text[at..start]));
        out.push_str(&text[start..end]);
        at = end;
    }
    out.push_str(&change(&text[at..range.end]));
    out
}

/// `range` with the marks and the comments right around it, those of a span of exactly that text
pub fn widened(
    text: &str,
    range: Range<usize>,
    marks: impl Fn(Range<usize>) -> Range<usize>,
) -> Range<usize> {
    let spans = scan(text);
    let mut range = marks(range);
    while let Some(s) = spans.iter().find(|s| s.content(text) == range) {
        range = marks(s.whole(text));
    }
    range
}

// ---- What a span looks like ---------------------------------------------------------------------------------------------

/// The colours of the theme by name and the styles of the document, `[[name, [[key, [value…]]…]]…]` with the keys of the
/// style each is based on ([`known`])
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Look {
    pub hues: BTreeMap<String, String>,
    pub styles: Vec<(String, Pairs)>,
}

/// Where the text is drawn: Qt's rich text (letters of the block in pixels), or a page or a message
#[derive(Clone, Copy)]
pub enum Target {
    Qt(u32),
    Web,
}

/// Name, colour of the text and of the background on a white page
const ON_PAPER: [(&str, &str, &str); 8] = [
    ("gray", "#59636e", "#eceff1"),
    ("red", "#c62828", "#fde2e1"),
    ("orange", "#b45309", "#feebd7"),
    ("yellow", "#8a6100", "#fff4c2"),
    ("green", "#2e7d32", "#dff3e0"),
    ("cyan", "#00796b", "#d7f2ef"),
    ("blue", "#1565c0", "#dbe9fb"),
    ("magenta", "#ad1457", "#fbe0ee"),
];

impl Look {
    pub fn from_json(json: &str) -> Look {
        serde_json::from_str(json).unwrap_or_default()
    }

    fn styles(&self) -> Styles {
        let defs = self.styles.iter().map(|(name, pairs)| {
            let def = StyleDef {
                base: None,
                pairs: pairs.clone(),
            };
            (name.clone(), def)
        });
        Styles {
            layers: vec![(Origin::Document, defs.collect())],
        }
    }

    pub fn resolve(&self, items: &[Item]) -> Pairs {
        self.styles().resolve(Context::Span, items)
    }

    fn colour(&self, value: &str, fill: bool, target: Target) -> Option<String> {
        if value == "none" || !is_colour(value) {
            return None;
        }
        if let Some(hex) = value.strip_prefix('#') {
            return Some(match target {
                // Qt wants the opacity first
                Target::Qt(_) if hex.len() == 8 => format!("#{}{}", &hex[6..], &hex[..6]),
                _ => value.to_string(),
            });
        }
        match target {
            Target::Web => ON_PAPER
                .iter()
                .find(|(name, ..)| *name == value)
                .map(|(_, text, back)| if fill { *back } else { *text }.to_string()),
            Target::Qt(_) => {
                let hue = self.hues.get(value)?;
                Some(match hue.strip_prefix('#') {
                    // The tint of FiliChip
                    Some(hex) if fill && hex.len() == 6 => format!("#3d{hex}"),
                    _ => hue.clone(),
                })
            }
        }
    }

    /// The keys of a span as CSS, "" when they change nothing
    pub fn css(&self, pairs: &Pairs, target: Target) -> String {
        let mut css = String::new();
        for (key, values) in pairs {
            let Some(value) = values.first() else {
                continue;
            };
            let _ = match key.as_str() {
                "color" | "fill" => {
                    let fill = key == "fill";
                    let name = if fill { "background-color" } else { "color" };
                    match self.colour(value, fill, target) {
                        Some(c) => write!(css, "{name}:{c};"),
                        None => Ok(()),
                    }
                }
                "font" => match value.as_str() {
                    "serif" => write!(css, "font-family:serif;"),
                    "mono" => write!(css, "font-family:'JetBrains Mono',monospace;"),
                    _ => write!(css, "font-family:sans-serif;"),
                },
                "size" => {
                    let (percent, em) = match value.as_str() {
                        "xs" => (75, "0.75"),
                        "s" => (88, "0.875"),
                        "l" => (125, "1.25"),
                        "xl" => (150, "1.5"),
                        _ => (100, "1"),
                    };
                    match target {
                        Target::Qt(px) => write!(css, "font-size:{}px;", (px * percent + 50) / 100),
                        Target::Web => write!(css, "font-size:{em}em;"),
                    }
                }
                "weight" => match value.as_str() {
                    "light" => write!(css, "font-weight:300;"),
                    "medium" => write!(css, "font-weight:500;"),
                    "bold" => write!(css, "font-weight:700;"),
                    _ => write!(css, "font-weight:400;"),
                },
                _ => Ok(()),
            };
        }
        css
    }
}

/// The look of a whole document, for what is made from it outside the editor. `sheet`: the text of a linked style sheet
pub fn look_of(markdown: &str, sheet: &dyn Fn(&str) -> Option<String>) -> Look {
    let front = find_front_matter(markdown).map_or("", |f| &markdown[f.yaml]);
    let sheets: Vec<(String, String)> = sheet_links(front)
        .into_iter()
        .filter_map(|link| sheet(&link).map(|text| (link, text)))
        .collect();
    let styles = known(front, &sheets).into_iter().map(|s| (s.name, s.keys));
    Look {
        hues: BTreeMap::new(),
        styles: styles.collect(),
    }
}

/// [`GUARD`] before each comment of a span that starts a line (after the marks of quotes and lists), so that the line is
/// read as text
pub fn guarded(markdown: &str) -> String {
    if !any(markdown) {
        return markdown.to_string();
    }
    let mut out = String::with_capacity(markdown.len() + 8);
    for line in markdown.split_inclusive('\n') {
        if let Some(at) = guard_at(line) {
            out.push_str(&line[..at]);
            out.push(GUARD);
            out.push_str(&line[at..]);
        } else {
            out.push_str(line);
        }
    }
    out
}

/// Where the guard of a line goes, if it needs one
pub fn guard_at(line: &str) -> Option<usize> {
    let text = line.trim_start_matches(|c: char| c.is_ascii_digit() || " \t>*+-.)".contains(c));
    (text.starts_with(SPAN_OPEN) || text.starts_with(SPAN_CLOSE)).then(|| line.len() - text.len())
}

/// Takes the comments of the spans out of a parsed text. The pieces of text they covered come back with their CSS: a
/// span is drawn piece by piece, so that one crossing a mark or never closed still gives sound HTML ([`wrap`])
pub fn undress<'a>(
    root: &'a AstNode<'a>,
    look: &Look,
    target: Target,
) -> Vec<(&'a AstNode<'a>, String)> {
    let nodes: Vec<_> = root.descendants().collect();
    let mut open: Vec<Pairs> = Vec::new();
    let mut dressed = Vec::new();
    for node in nodes {
        let value = &node.data.borrow().value;
        if value.block() {
            open.clear();
            continue;
        }
        match value {
            NodeValue::HtmlInline(h) if h.starts_with(SPAN_CLOSE) => {
                open.pop();
                node.detach();
            }
            NodeValue::HtmlInline(h) if h.starts_with(SPAN_OPEN) => {
                let body = h[SPAN_OPEN.len()..].trim_end_matches("-->");
                if let Ok(items) = parse_items(body, 0) {
                    let mut pairs = open.last().cloned().unwrap_or_default();
                    overlay(&mut pairs, &look.resolve(&items));
                    open.push(pairs);
                }
                node.detach();
            }
            NodeValue::Text(_) | NodeValue::Code(_) => {
                let css = open.last().map(|p| look.css(p, target)).unwrap_or_default();
                let alt = node
                    .ancestors()
                    .any(|a| matches!(a.data.borrow().value, NodeValue::Image(_)));
                if !css.is_empty() && !alt {
                    dressed.push((node, css));
                }
            }
            _ => {}
        }
    }
    dressed
}

/// Puts the pieces of [`undress`] in `<span style>` tags
pub fn wrap<'a>(arena: &'a comrak::Arena<'a>, dressed: Vec<(&'a AstNode<'a>, String)>) {
    let raw = |s: String| arena.alloc(AstNode::from(NodeValue::Raw(s)));
    for (node, css) in dressed {
        node.insert_before(raw(format!("<span style=\"{css}\">")));
        node.insert_after(raw("</span>".into()));
    }
}

/// The look of each byte of the text of a block being edited
pub enum Cover {
    Comment,
    /// The CSS of the spans over it, by its place in the list returned beside
    Text(usize),
}

/// The stretches of comments the editor hides, as UTF-16 positions: comments that touch are one. A comment that cannot be
/// read is left out, it shows to be corrected.
pub fn hidden(text: &str) -> Vec<(usize, usize)> {
    let mut out: Vec<(usize, usize)> = Vec::new();
    for c in comments(text) {
        let (a, b) = (units_at(text, c.start), units_at(text, c.end));
        match out.last_mut() {
            Some(last) if last.1 == a => last.1 = b,
            _ => out.push((a, b)),
        }
    }
    out
}

/// What covers each stretch of the text, and the CSS it refers to (0: none)
pub fn covers(text: &str, look: &Look, size: u32) -> (Vec<(Range<usize>, Cover)>, Vec<String>) {
    let mut css = vec![String::new()];
    let mut out = Vec::new();
    let spans = scan(text);
    let mut edges: Vec<(Range<usize>, Option<usize>)> = Vec::new();
    for (n, s) in spans.iter().enumerate() {
        edges.push((s.open.clone(), Some(n)));
        edges.extend(s.close.clone().map(|c| (c, None)));
    }
    edges.sort_by_key(|(r, _)| r.start);
    let mut open: Vec<Pairs> = Vec::new();
    for (n, (range, opens)) in edges.iter().enumerate() {
        match opens {
            Some(s) => {
                let mut pairs = open.last().cloned().unwrap_or_default();
                overlay(&mut pairs, &look.resolve(&spans[*s].items));
                open.push(pairs);
            }
            None => {
                open.pop();
            }
        }
        out.push((range.clone(), Cover::Comment));
        let end = edges.get(n + 1).map_or(text.len(), |(r, _)| r.start);
        if let Some(pairs) = open.last()
            && range.end < end
        {
            css.push(look.css(pairs, Target::Qt(size)));
            out.push((range.end..end, Cover::Text(css.len() - 1)));
        }
    }
    (out, css)
}

// ---- A selection gets a colour or a style --------------------------------------------------------------------------------

#[derive(Clone, Copy, Debug)]
pub enum Change<'x> {
    /// `color` or `fill` (any key of a span); None: as the text around
    Key(&'x str, Option<&'x str>),
    Style(Option<&'x str>),
}

/// The text after a change, and the selection in it
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Done {
    pub text: String,
    pub a: usize,
    pub b: usize,
}

/// Replaces parts of the text (in order, apart from each other), the positions following
fn replace(text: &str, mut parts: Vec<(Range<usize>, String)>, at: &mut [&mut usize]) -> String {
    parts.sort_by_key(|(r, _)| r.start);
    let mut out = String::with_capacity(text.len());
    let mut last = 0;
    for (r, new) in &parts {
        out.push_str(&text[last..r.start]);
        out.push_str(new);
        last = r.end;
    }
    out.push_str(&text[last..]);
    for p in at {
        let before = parts.iter().filter(|(r, _)| r.end <= **p && r.start < **p);
        let (cut, put) = before.fold((0, 0), |(c, n), (r, new)| (c + r.len(), n + new.len()));
        **p = **p - cut + put;
    }
    out
}

/// The span with other keys: its comments go when there is none left
fn with_items(span: &Span, items: &[Item]) -> Vec<(Range<usize>, String)> {
    if items.is_empty() {
        let both = std::iter::once(span.open.clone()).chain(span.close.clone());
        return both.map(|r| (r, String::new())).collect();
    }
    vec![(span.open.clone(), write_span_open(items))]
}

/// The selection without the spaces and the comments at its ends; without a selection, the innermost span at the cursor
fn tightened(text: &str, spans: &[Span], from: usize, to: usize) -> Option<Range<usize>> {
    if from == to {
        let here = spans.iter().rfind(|s| s.covers(text, &(from..to)))?;
        let r = here.content(text);
        return (!text[r.clone()].trim().is_empty()).then_some(r);
    }
    let (mut from, mut to) = (from, to);
    loop {
        let before = (from, to);
        for s in spans {
            let ends = std::iter::once(&s.open).chain(&s.close);
            for c in ends {
                if c.start < from && from < c.end {
                    from = c.end;
                }
                if c.start < to && to < c.end {
                    to = c.start;
                }
            }
            let whole = s.whole(text);
            // A comment at an end: past it, unless the whole span is there with more text beside it
            if s.open.start == from && whole.end >= to {
                from = s.open.end;
            }
            if s.open.end == to {
                to = s.open.start;
            }
            if let Some(c) = &s.close {
                if c.start == from {
                    from = c.end;
                }
                if c.end == to && whole.start <= from {
                    to = c.start;
                }
            }
        }
        if from >= to {
            return None;
        }
        let part = &text[from..to];
        from += part.len() - part.trim_start().len();
        to -= part.len() - part.trim_end().len();
        if from >= to {
            return None;
        }
        if (from, to) == before {
            return Some(from..to);
        }
    }
}

/// The parts of `range` that can each be put in a span: all of it, else what lies between the marks and spans it cuts
fn pieces(text: &str, range: &Range<usize>) -> Vec<Range<usize>> {
    let doc = Document::parse(text);
    let probe = [Item::pair("color", &["none"])];
    let mut stops = vec![range.start];
    for c in comments(text) {
        stops.extend([c.start, c.end]);
    }
    let marks = |c: char| "*_~=`[]()!".contains(c);
    let part = &text[range.clone()];
    for (i, c) in part.char_indices().filter(|(_, c)| marks(*c)) {
        stops.extend([range.start + i, range.start + i + c.len_utf8()]);
    }
    stops.push(range.end);
    stops.retain(|s| range.contains(s) || *s == range.end);
    stops.sort_unstable();
    stops.dedup();
    let mut out = Vec::new();
    let mut n = 0;
    while n + 1 < stops.len() {
        let fits = (n + 1..stops.len()).rev().find(|e| {
            let r = stops[n]..stops[*e];
            // Marks alone are not text
            text[r.clone()].contains(|c: char| !marks(c) && !c.is_whitespace())
                && doc.with_span(r, &probe).is_ok()
        });
        if let Some(e) = fits {
            let piece = &text[stops[n]..stops[e]];
            let from = stops[n] + piece.len() - piece.trim_start().len();
            out.push(from..from + piece.trim().len());
            n = e;
        } else {
            n += 1;
        }
    }
    out
}

fn has_key(items: &[Item], key: &str) -> bool {
    items
        .iter()
        .any(|i| matches!(i, Item::Pair { key: k, .. } if k == key))
}

fn without_key(items: &[Item], key: &str) -> Vec<Item> {
    let other = |i: &&Item| !matches!(i, Item::Pair { key: k, .. } if k == key);
    items.iter().filter(other).cloned().collect()
}

fn without_styles(items: &[Item]) -> Vec<Item> {
    let own = |i: &&Item| !matches!(i, Item::Style { .. });
    items.iter().filter(own).cloned().collect()
}

/// The keys as they add up through `spans`, outer ones first
fn resolved<'s>(look: &Look, spans: impl Iterator<Item = &'s Vec<Item>>) -> Pairs {
    let mut pairs = Pairs::new();
    for items in spans {
        overlay(&mut pairs, &look.resolve(items));
    }
    pairs
}

fn value_of<'p>(pairs: &'p Pairs, key: &str) -> Option<&'p str> {
    let (_, values) = pairs.iter().find(|(k, _)| k == key)?;
    values.first().map(String::as_str).filter(|v| *v != "none")
}

/// The items of a span inside the selection, so that it does not hide the change
fn inside(items: &[Item], change: Change, look: &Look) -> Vec<Item> {
    match change {
        Change::Key(key, value) => {
            let mut left = without_key(items, key);
            // Its style says the same key: the new value is written over it
            if value_of(&look.resolve(&left), key).is_some() {
                left.push(Item::pair(key, &[value.unwrap_or("none")]));
            }
            left
        }
        Change::Style(name) => {
            let mut left = without_styles(items);
            for (key, _) in name
                .map(|n| look.resolve(&[Item::style(n)]))
                .unwrap_or_default()
            {
                left = without_key(&left, &key);
            }
            left
        }
    }
}

/// Gives the selection a colour or a style, or takes it away. None when nothing there can have one (code, an address).
pub fn apply(text: &str, from: usize, to: usize, change: Change, look: &Look) -> Option<Done> {
    let spans = scan(text);
    let mut range = tightened(text, &spans, from, to)?;

    // The spans within the selection
    let within = spans.iter().filter(|s| {
        let w = s.whole(text);
        range.start <= w.start && w.end <= range.end
    });
    let parts = within.flat_map(|s| with_items(s, &inside(&s.items, change, look)));
    let mut text = replace(
        text,
        parts.collect(),
        &mut [&mut range.start, &mut range.end],
    );

    let pieces = pieces(&text, &range);
    let (mut a, mut b) = (pieces.first()?.start, pieces.last()?.end);
    // From the last: the places before stay right
    for piece in pieces.iter().rev() {
        let spans = scan(&text);
        let over: Vec<&Span> = spans.iter().filter(|s| s.covers(&text, piece)).collect();
        let (exact, around): (Vec<&Span>, Vec<&Span>) =
            over.iter().partition(|s| s.content(&text) == *piece);
        let own = exact.last();
        let mut parts = Vec::new();
        let mut put = |item: Option<Item>, left: Vec<Vec<Item>>| {
            // The innermost span of exactly this text takes the change; without one, a new span
            let mut left = left;
            let wrap = match (left.last_mut(), item) {
                (Some(items), Some(item)) => {
                    items.push(item);
                    None
                }
                (_, item) => item,
            };
            for (s, items) in exact.iter().zip(&left) {
                if *items != s.items {
                    parts.extend(with_items(s, items));
                }
            }
            if let Some(item) = wrap {
                let new = format!(
                    "{}{}{SPAN_CLOSE}",
                    write_span_open(&[item]),
                    &text[piece.clone()]
                );
                parts.push((piece.clone(), new));
            }
        };
        match change {
            Change::Key(key, value) => {
                let left: Vec<_> = exact.iter().map(|s| without_key(&s.items, key)).collect();
                let now = resolved(look, around.iter().map(|s| &s.items).chain(&left));
                let now = value_of(&now, key);
                let item = (now != value).then(|| Item::pair(key, &[value.unwrap_or("none")]));
                // A span left without anything cannot take "none": it goes, and a new one is not needed around it
                put(item, left);
            }
            Change::Style(Some(name)) => {
                let left = exact.iter().map(|s| inside(&s.items, change, look));
                put(Some(Item::style(name)), left.collect());
            }
            Change::Style(None) => {
                let styled = |s: &&&Span| s.items.iter().any(|i| matches!(i, Item::Style { .. }));
                if exact.iter().any(|s| styled(&s)) {
                    put(
                        None,
                        exact.iter().map(|s| without_styles(&s.items)).collect(),
                    );
                } else if let Some(s) = around.iter().rfind(styled) {
                    parts.extend(with_items(s, &without_styles(&s.items)));
                }
            }
        }
        let fresh = own.is_none() && parts.len() == 1 && parts[0].0 == *piece;
        let (mut start, mut end) = (piece.start, piece.end);
        let last = piece.end == b;
        if fresh {
            let shift = parts[0].1.len() - SPAN_CLOSE.len() - piece.len();
            text = replace(&text, parts, &mut []);
            (start, end) = (piece.start + shift, piece.end + shift);
            if !last {
                b += shift + SPAN_CLOSE.len();
            }
        } else {
            text = replace(&text, parts, &mut [&mut start, &mut end, &mut b]);
        }
        if last {
            b = end;
        }
        a = start;
    }
    Some(Done { text, a, b })
}

/// Takes every colour and style away from the selection: the spans of it go, and one that goes on around it is
/// overridden there.
pub fn cleared(text: &str, from: usize, to: usize, look: &Look) -> Done {
    let spans = scan(text);
    let (mut a, mut b) = (from, to);
    let mut parts = Vec::new();
    for s in &spans {
        let (whole, content) = (s.whole(text), s.content(text));
        if from <= whole.start && whole.end <= to || content == (from..to) {
            parts.extend(with_items(s, &[]));
        }
    }
    let mut done = Done {
        text: replace(text, parts, &mut [&mut a, &mut b]),
        a,
        b,
    };
    for key in ["color", "fill", "font", "size", "weight"] {
        let around = scan(&done.text);
        let range = done.a..done.b;
        let around = around.iter().filter(|s| s.covers(&done.text, &range));
        if value_of(&resolved(look, around.map(|s| &s.items)), key).is_some()
            && let Some(next) = apply(&done.text, done.a, done.b, Change::Key(key, None), look)
        {
            done = next;
        }
    }
    done
}

/// What the selection has now
#[derive(Debug, Default, PartialEq, Serialize)]
pub struct State {
    /// It can have a colour or a style
    pub ok: bool,
    /// "" none
    pub color: String,
    pub fill: String,
    pub style: String,
    /// The keys it has beside its style, for a new style made of them
    pub keys: Pairs,
}

pub fn state(text: &str, from: usize, to: usize, look: &Look) -> State {
    let spans = scan(text);
    let Some(range) = tightened(text, &spans, from, to) else {
        return State::default();
    };
    let Some(first) = pieces(text, &range).into_iter().next() else {
        return State::default();
    };
    let over: Vec<&Vec<Item>> = (spans.iter().filter(|s| s.covers(text, &first)))
        .map(|s| &s.items)
        .collect();
    let pairs = resolved(look, over.iter().copied());
    let value = |key| value_of(&pairs, key).unwrap_or_default().to_string();
    let style = over
        .iter()
        .flat_map(|i| i.iter())
        .rev()
        .find_map(|i| match i {
            Item::Style { name } => Some(name.clone()),
            Item::Pair { .. } => None,
        });
    let direct = |k: &str| over.iter().any(|items| has_key(items, k));
    let keys = pairs
        .iter()
        .filter(|(k, _)| direct(k) && !k.starts_with("x-"));
    State {
        ok: true,
        color: value("color"),
        fill: value("fill"),
        style: style.unwrap_or_default(),
        keys: keys.cloned().collect(),
    }
}

// ---- Typing, cutting and splitting around the comments -------------------------------------------------------------------

/// The text cut in two at `at`: a span going on after it is closed in the first part and opened again in the second
pub fn cut(text: &str, at: usize) -> (String, String) {
    let spans = scan(text);
    let mut at = at;
    // Never within a comment, and no empty span on either side
    loop {
        let before = at;
        for s in &spans {
            if s.open.start < at && at <= s.open.end {
                at = s.open.start;
            }
            if let Some(c) = &s.close
                && c.start <= at
                && at < c.end
            {
                at = c.end;
            }
        }
        if at == before {
            break;
        }
    }
    let open: Vec<&Span> = spans
        .iter()
        .filter(|s| s.open.end <= at && s.close.as_ref().is_none_or(|c| at <= c.start))
        .collect();
    if at >= text.len() {
        return (text.to_string(), String::new());
    }
    let mut first = text[..at].to_string();
    let mut second = String::new();
    for s in open {
        first.push_str(SPAN_CLOSE);
        second.push_str(&text[s.open.clone()]);
    }
    second.push_str(&text[at..]);
    (first, second)
}

/// Two texts put one after the other, and where the second starts: a span cut by [`cut`] is one again
pub fn joined(first: &str, second: &str) -> (String, usize) {
    let (mut head, mut tail) = (first, second);
    loop {
        let ends = scan(head);
        let ends = ends
            .iter()
            .find(|s| s.close.as_ref().is_some_and(|c| c.end == head.len()));
        let starts = scan(tail);
        let (Some(a), Some(b)) = (ends, starts.first()) else {
            break;
        };
        let (Some(close), 0) = (&a.close, b.open.start) else {
            break;
        };
        if head[a.open.clone()] != tail[b.open.clone()] {
            break;
        }
        head = &head[..close.start];
        tail = &tail[b.open.end..];
    }
    (format!("{head}{tail}"), head.len())
}

/// A pasted text without the comments that have no other half in it: they would change the text around
fn whole_spans(text: &str) -> String {
    let paired: Vec<Range<usize>> = scan(text)
        .into_iter()
        .filter_map(|s| Some([s.open, s.close?]))
        .flatten()
        .collect();
    let alone = tokens(text)
        .into_iter()
        .filter(|(r, _)| !paired.contains(r));
    replace(
        text,
        alone.map(|(r, _)| (r, String::new())).collect(),
        &mut [],
    )
}

/// `new` is `old` after some typing, a cut or a paste. A comment that lost its other half is put back, half a comment too,
/// and a span left empty goes. The text and the cursor, or None when there is nothing to mend.
pub fn mended(old: &str, new: &str) -> Option<(String, usize)> {
    let spans = scan(old);
    if spans.is_empty() && !any(new) {
        return None;
    }
    let same = |a: &mut dyn Iterator<Item = (char, char)>| -> usize {
        a.take_while(|(x, y)| x == y)
            .map(|(x, _)| x.len_utf8())
            .sum()
    };
    let mut start = same(&mut old.chars().zip(new.chars()));
    let tail = same(&mut old[start..].chars().rev().zip(new[start..].chars().rev()));
    let mut end = old.len() - tail;
    let typed = whole_spans(&new[start..new.len() - tail]);
    // Delete before a comment: the cursor passes it, or the key would never reach the text after it
    let forward = typed.is_empty()
        && comments(old)
            .iter()
            .any(|c| c.start == start && end < c.end);
    for c in comments(old) {
        if c.start < end && start < c.end && !(start <= c.start && c.end <= end) {
            start = start.min(c.start);
            end = end.max(c.end);
        }
    }
    let gone = |r: &Range<usize>| start <= r.start && r.end <= end;
    let mut back = String::new();
    let mut lost: Vec<Range<usize>> = Vec::new();
    for s in &spans {
        if let Some(c) = &s.close
            && gone(&s.open) != gone(c)
        {
            lost.push(if gone(c) { c.clone() } else { s.open.clone() });
        }
    }
    lost.sort_by_key(|r| r.start);
    for r in lost {
        back.push_str(&old[r]);
    }
    let mut text = format!("{}{typed}{back}{}", &old[..start], &old[end..]);
    let mut at = start + typed.len() + if forward { back.len() } else { 0 };
    if typed.is_empty() && start < end {
        while let Some(s) = (scan(&text).into_iter())
            .rfind(|s| s.close.as_ref().is_some_and(|c| c.start == s.open.end))
        {
            text = replace(&text, with_items(&s, &[]), &mut [&mut at]);
        }
    }
    (text != new).then_some((text, at))
}

// ---- The styles of a document -----------------------------------------------------------------------------------------------

/// A style text can have
#[derive(Debug, Serialize)]
pub struct Known {
    pub name: String,
    /// "document", "sheet" or "built-in"
    pub origin: &'static str,
    /// Its keys, those of the style it is based on included
    pub keys: Pairs,
    /// Those that change a piece of text; none: it is a style for blocks
    pub text: Pairs,
}

/// The links to style sheets of a front matter (YAML without its `---`), as names of notes
pub fn sheet_links(front: &str) -> Vec<String> {
    read_page(front)
        .0
        .styles
        .iter()
        .map(|l| link_target(l))
        .collect()
}

/// The styles of a document: its own, those of its sheets (link, text of the note), the built-in ones
pub fn known(front: &str, sheets: &[(String, String)]) -> Vec<Known> {
    let sheets = sheets.iter().map(|(link, text)| {
        let page = find_front_matter(text).map(|f| read_page(&text[f.yaml]).0);
        (link.clone(), page.unwrap_or_default())
    });
    let styles = Styles::new(&read_page(front).0, sheets.collect());
    let names = styles.names().into_iter();
    names
        .filter_map(|name| {
            let origin = match styles.lookup(&name)?.1 {
                Origin::Document => "document",
                Origin::Sheet { .. } => "sheet",
                Origin::BuiltIn => "built-in",
            };
            Some(Known {
                origin,
                keys: styles.style_pairs(&name)?,
                text: styles.resolve(Context::Span, &[Item::style(&name)]),
                name,
            })
        })
        .collect()
}

/// The front matter with a style of the document added or replaced. None when it cannot be written there.
pub fn defined(front: &str, name: &str, base: &str, pairs: Pairs) -> Option<String> {
    let def = StyleDef {
        base: (!base.is_empty()).then(|| base.to_string()),
        pairs,
    };
    let source = if front.trim().is_empty() {
        "text\n".to_string()
    } else {
        format!("---\n{}\n---\ntext\n", front.trim_end_matches('\n'))
    };
    let made = Document::parse(&source).with_style(name, Some(&def)).ok()?;
    let yaml = find_front_matter(&made)?.yaml;
    Some(made[yaml].trim_end_matches('\n').to_string())
}

/// The name a style gets from what was typed: "En retard" → "en-retard". "" when nothing can be made of it
pub fn style_name(typed: &str) -> String {
    let mut out = String::new();
    for c in typed.trim().to_lowercase().chars() {
        let plain = match c {
            'à' | 'á' | 'â' | 'ä' | 'ã' | 'å' => "a",
            'ç' => "c",
            'è' | 'é' | 'ê' | 'ë' => "e",
            'ì' | 'í' | 'î' | 'ï' => "i",
            'ñ' => "n",
            'ò' | 'ó' | 'ô' | 'ö' | 'õ' | 'ø' => "o",
            'ù' | 'ú' | 'û' | 'ü' => "u",
            'ý' | 'ÿ' => "y",
            'œ' => "oe",
            'æ' => "ae",
            'ß' => "ss",
            c if c.is_ascii_alphanumeric() => {
                out.push(c);
                continue;
            }
            _ if out.is_empty() || out.ends_with('-') => "",
            _ => "-",
        };
        out.push_str(plain);
    }
    let name = out.trim_matches('-');
    if valid_style_name(name) {
        name.to_string()
    } else {
        String::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn look() -> Look {
        let mut l = look_of(
            "---\nfili:\n  define:\n    late: { color: red, weight: bold }\n---\n",
            &|_| None,
        );
        l.hues.insert("red".into(), "#ff0000".into());
        l.hues.insert("blue".into(), "#0000ff".into());
        l
    }

    /// The change made to what is between the two `|`, the new selection marked the same way
    fn on(text: &str, change: Change) -> String {
        let from = text.find('|').unwrap();
        let to = text.rfind('|').unwrap() - 1;
        let text = text.replace('|', "");
        let to = if from > to { from } else { to };
        match apply(&text, from, to, change, &look()) {
            Some(d) => format!(
                "{}|{}|{}",
                &d.text[..d.a],
                &d.text[d.a..d.b],
                &d.text[d.b..]
            ),
            None => "refused".into(),
        }
    }
    fn red(text: &str) -> String {
        on(text, Change::Key("color", Some("red")))
    }

    #[test]
    fn a_selection_gets_a_colour() {
        for (text, want) in [
            (
                "a |late| pear",
                "a <!--fili: color=red-->|late|<!--/fili--> pear",
            ),
            // Spaces stay out
            (
                "a| late |pear",
                "a <!--fili: color=red-->|late|<!--/fili--> pear",
            ),
            ("|été| là", "<!--fili: color=red-->|été|<!--/fili--> là"),
            // The colour it had is replaced, with or without the comments in the selection
            (
                "a <!--fili: color=blue-->|late|<!--/fili-->",
                "a <!--fili: color=red-->|late|<!--/fili-->",
            ),
            (
                "a |<!--fili: color=blue-->late<!--/fili-->|",
                "a <!--fili: color=red-->|late|<!--/fili-->",
            ),
            // A background keeps its place
            (
                "<!--fili: fill=blue-->|late|<!--/fili-->",
                "<!--fili: fill=blue color=red-->|late|<!--/fili-->",
            ),
            // Part of a coloured text, and more than it
            (
                "<!--fili: color=blue-->a |late| b<!--/fili-->",
                "<!--fili: color=blue-->a <!--fili: color=red-->|late|<!--/fili--> b<!--/fili-->",
            ),
            (
                "|a <!--fili: color=blue-->late<!--/fili--> b|",
                "<!--fili: color=red-->|a late b|<!--/fili-->",
            ),
            // Already so
            (
                "<!--fili: color=red-->a |late| b<!--/fili-->",
                "<!--fili: color=red-->a |late| b<!--/fili-->",
            ),
        ] {
            assert_eq!(red(text), want, "{text}");
        }
    }

    #[test]
    fn a_selection_across_marks_is_coloured_in_pieces() {
        assert_eq!(
            red("**bo|ld** te|xt"),
            "**bo<!--fili: color=red-->|ld<!--/fili-->** <!--fili: color=red-->te|<!--/fili-->xt"
        );
        assert_eq!(
            red("<!--fili: color=blue-->late |pear<!--/fili--> tree| x"),
            "<!--fili: color=blue-->late <!--fili: color=red-->|pear<!--/fili--><!--/fili--> <!--fili: color=red-->tree|<!--/fili--> x"
        );
        assert_eq!(
            red("|**bold**|"),
            "<!--fili: color=red-->|**bold**|<!--/fili-->"
        );
        assert_eq!(red("a `co|de|` b"), "refused");
        assert_eq!(red("a [x](http://e|xam|ple.org)"), "refused");
    }

    #[test]
    fn a_colour_goes() {
        let none = Change::Key("color", None);
        assert_eq!(
            on("a <!--fili: color=red-->|late|<!--/fili--> b", none),
            "a |late| b"
        );
        assert_eq!(
            on("<!--fili: fill=blue color=red-->|late|<!--/fili-->", none),
            "<!--fili: fill=blue-->|late|<!--/fili-->"
        );
        // Part of it, or a colour that comes from a style: back to the colour of the text
        assert_eq!(
            on("<!--fili: color=red-->a |late|<!--/fili-->", none),
            "<!--fili: color=red-->a <!--fili: color=none-->|late|<!--/fili--><!--/fili-->"
        );
        assert_eq!(
            on("<!--fili: .late-->|late|<!--/fili-->", none),
            "<!--fili: .late color=none-->|late|<!--/fili-->"
        );
        assert_eq!(on("a |late| b", none), "a |late| b");
        // The cursor alone means the span it is in
        assert_eq!(
            on("a <!--fili: color=red-->la||te<!--/fili--> b", none),
            "a |late| b"
        );
    }

    #[test]
    fn a_selection_gets_a_style() {
        let late = Change::Style(Some("late"));
        assert_eq!(on("a |b|", late), "a <!--fili: .late-->|b|<!--/fili-->");
        assert_eq!(
            on(
                "<!--fili: .important fill=blue color=blue-->|b|<!--/fili-->",
                late
            ),
            "<!--fili: .late fill=blue-->|b|<!--/fili-->"
        );
        assert_eq!(
            on("<!--fili: .late-->a |b|<!--/fili-->", Change::Style(None)),
            "a |b|"
        );
        let s = state("<!--fili: .late fill=blue-->b<!--/fili-->", 28, 29, &look());
        assert_eq!(
            (s.color.as_str(), s.fill.as_str(), s.style.as_str()),
            ("red", "blue", "late")
        );
        assert_eq!(s.keys, vec![("fill".to_string(), vec!["blue".to_string()])]);
        assert!(!state("`code`", 2, 3, &look()).ok);
    }

    #[test]
    fn clearing_takes_every_look_away() {
        let text = "<!--fili: color=red-->a <!--fili: .late-->b<!--/fili--><!--/fili-->";
        assert_eq!(cleared(text, 0, text.len(), &look()).text, "a b");
        let d = cleared("<!--fili: color=red-->a b<!--/fili-->", 24, 25, &look());
        assert_eq!(
            d.text,
            "<!--fili: color=red-->a <!--fili: color=none-->b<!--/fili--><!--/fili-->"
        );
    }

    #[test]
    fn enter_closes_a_span_and_opens_it_again() {
        let t = "a <!--fili: color=red-->late pear<!--/fili--> b";
        let two = |at: &str| cut(t, t.find(at).unwrap());
        assert_eq!(
            two(" pear"),
            (
                "a <!--fili: color=red-->late<!--/fili-->".into(),
                "<!--fili: color=red--> pear<!--/fili--> b".into()
            )
        );
        for at in 0..=t.len() {
            let (a, b) = cut(t, at);
            assert_eq!(joined(&a, &b).0, t, "{at}");
        }
        assert_eq!(joined("a<!--fili: color=red-->b<!--/fili-->", "c").1, 36);
        // At its ends, no empty span
        assert_eq!(
            two("<!--/fili"),
            (
                "a <!--fili: color=red-->late pear<!--/fili-->".into(),
                " b".into()
            )
        );
        assert_eq!(
            two("late"),
            (
                "a ".into(),
                "<!--fili: color=red-->late pear<!--/fili--> b".into()
            )
        );
        let end = "<!--fili: color=red-->late<!--/fili-->";
        assert_eq!(cut(end, end.len()), (end.into(), String::new()));
    }

    #[test]
    fn half_a_span_never_stays() {
        let old = "a <!--fili: color=red-->late pear<!--/fili--> tree";
        // Typing and cutting within leave it alone
        assert_eq!(mended(old, &old.replace("late", "lates")), None);
        assert_eq!(mended("plain", "plains"), None);
        // "pear" to "tr" replaced by "x"
        let new = "a <!--fili: color=red-->late xee";
        assert_eq!(
            mended(old, new),
            Some(("a <!--fili: color=red-->late x<!--/fili-->ee".into(), 30))
        );
        // The last character of a comment deleted
        assert_eq!(
            mended(old, &old.replace("fili--> tree", "fili-- tree"))
                .unwrap()
                .0,
            old
        );
        // The start of the span deleted with the text before it
        assert_eq!(
            mended(old, " pear<!--/fili--> tree").unwrap().0,
            "<!--fili: color=red--> pear<!--/fili--> tree"
        );
        // Delete in front of it: the cursor goes in
        assert_eq!(
            mended(old, &old.replace("<!--fili:", "!--fili:")),
            Some((old.into(), 24))
        );
        // A pasted text brings no half span
        let new = old.replace("late", "a<!--/fili--> b<!--fili: .x-->c<!--/fili-->");
        assert_eq!(
            mended(old, &new).unwrap().0,
            old.replace("late", "a b<!--fili: .x-->c<!--/fili-->")
        );
        assert_eq!(mended("a", "a b<!--/fili-->"), Some(("a b".into(), 3)));
        // All its text deleted
        let new = "a <!--fili: color=red--><!--/fili--> tree";
        assert_eq!(mended(old, new), Some(("a  tree".into(), 2)));
    }

    #[test]
    fn styles_are_read_and_written() {
        let front = "title: x\nfili:\n  styles: \"[[Styles]]\"";
        assert_eq!(sheet_links(front), ["Styles"]);
        let sheet = "---\nfili:\n  define:\n    idea: { color: green }\n---\n";
        let list = known(front, &[("Styles".into(), sheet.into())]);
        let idea = list.iter().find(|s| s.name == "idea").unwrap();
        assert_eq!(idea.origin, "sheet");
        assert!(
            list.iter()
                .find(|s| s.name == "quiet")
                .unwrap()
                .text
                .is_empty()
        );

        let made = defined(
            front,
            "late",
            "important",
            vec![("fill".into(), vec!["red".into()])],
        )
        .unwrap();
        assert!(made.starts_with("title: x\n"), "{made}");
        let late = known(&made, &[])
            .into_iter()
            .find(|s| s.name == "late")
            .unwrap();
        assert_eq!(late.text.len(), 3, "{late:?}");
        let alone = defined("", "late", "", vec![("color".into(), vec!["red".into()])]).unwrap();
        assert!(alone.starts_with("fili:"), "{alone}");

        assert_eq!(style_name(" En retard ! "), "en-retard");
        assert_eq!(style_name("Été"), "ete");
        assert_eq!(style_name("42"), "");
    }

    #[test]
    fn hidden_comments_are_joined_when_they_touch() {
        assert_eq!(hidden("no colour"), []);
        let t = "é <!--fili: color=red--><!--fili: .big-->x<!--/fili--><!--/fili--> y";
        let r = hidden(t);
        let units: Vec<u16> = t.encode_utf16().collect();
        assert_eq!(r.len(), 2);
        assert_eq!(String::from_utf16_lossy(&units[r[0].1..r[1].0]), "x");
        assert_eq!((r[0].0, r[1].1), (2, units.len() - 2));
        assert_eq!(hidden("a <!--fili: color=--> b"), []);
    }

    #[test]
    fn comments_leave_plain_text() {
        assert_eq!(
            stripped("a <!--fili: .late-->b<!--/fili--> `<!--/fili-->`"),
            "a b `<!--/fili-->`"
        );
        // One line of several: the other half is elsewhere
        assert_eq!(stripped("late<!--/fili--> b"), "late b");
    }
}
