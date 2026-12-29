// A note as a list of blocks, read from and written back to Markdown with the conventions of Obsidian (front matter,
// task lists, callouts `> [!type]`, `[[wikilinks]]`). The scanner works line by line and keeps the exact source of
// every block (`raw`): a block the user did not touch is written back byte for byte, so opening and saving a note never
// rewrites it. Only edited blocks (`dirty`) are rendered from their fields.
//
// Kinds: front (front matter, kept as source), heading, para, bullet, number, todo, quote, callout, code, rule, table (kept
// as source). Every block ends with a newline; `blanks` counts the empty lines after it (-1: chosen when written).
use super::regions::{self, annotation};
use super::spans::{self, Look, Target};
use serde::{Deserialize, Serialize};
use std::fmt::Write as _;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Block {
    pub kind: String,
    /// Inline Markdown of the block (several lines for a paragraph with hard breaks, a quote, code)
    pub text: String,
    /// Heading level 1-6
    pub level: u32,
    /// Leading whitespace of a list item, as written (tabs or spaces)
    pub indent: String,
    /// Nesting depth of a list item, for the display
    pub depth: u32,
    /// "-", "*", "+" for a bullet or a todo; "." or ")" after the number of a numbered item
    pub marker: String,
    pub number: u32,
    pub checked: bool,
    /// Info string of a code fence, type of a callout
    pub lang: String,
    /// Fence of a code block (three backticks or more, "~~~~")
    pub fence: String,
    /// Title of a callout, with its fold sign ("-" or "+") kept in `fold`
    pub title: String,
    pub fold: String,
    pub blanks: i32,
    /// Exact source (content lines, without the blank lines after)
    pub raw: String,
    pub dirty: bool,
    /// The region in columns the block is in (0: none), the keys of its `begin` and the column, from 0
    pub region: i32,
    pub keys: String,
    pub col: u32,
    /// The comments of regions before the block, as written ([`regions`])
    pub pre: String,
    /// The annotations of the block ([`super::frames`]), a line each. Those of a table are in its text
    pub above: String,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Doc {
    /// Blank lines before the first block
    pub lead: String,
    pub blocks: Vec<Block>,
    /// The file ends without a newline
    pub no_final_newline: bool,
    /// The comments of regions after the last block, as read; empty when a region was left open
    pub tail: Option<String>,
}

fn is_blank(l: &str) -> bool {
    l.trim().is_empty()
}

fn leading_ws(l: &str) -> &str {
    &l[..l.len() - l.trim_start().len()]
}

fn width(ws: &str) -> usize {
    ws.chars().map(|c| if c == '\t' { 4 } else { 1 }).sum()
}

fn heading(l: &str) -> Option<(u32, &str)> {
    if width(leading_ws(l)) > 3 {
        return None;
    }
    let t = l.trim_start();
    let n = t.chars().take_while(|&c| c == '#').count();
    if !(1..=6).contains(&n) {
        return None;
    }
    let level = u32::try_from(n).ok()?;
    let rest = &t[n..];
    if rest.is_empty() {
        Some((level, ""))
    } else if let Some(r) = rest.strip_prefix(' ').or_else(|| rest.strip_prefix('\t')) {
        Some((level, r))
    } else {
        None
    }
}

fn rule(l: &str) -> bool {
    if width(leading_ws(l)) > 3 {
        return false;
    }
    let s: String = l.chars().filter(|c| !c.is_whitespace()).collect();
    s.len() >= 3 && ['-', '*', '_'].iter().any(|&m| s.chars().all(|c| c == m))
}

fn fence(l: &str) -> Option<(String, &str)> {
    if width(leading_ws(l)) > 3 {
        return None;
    }
    let t = l.trim_start();
    let c = t.chars().next()?;
    if c != '`' && c != '~' {
        return None;
    }
    let n = t.chars().take_while(|&x| x == c).count();
    let info = t[n..].trim();
    if n < 3 || (c == '`' && info.contains('`')) {
        return None;
    }
    Some((t[..n].to_string(), info))
}

struct Item<'a> {
    indent: &'a str,
    marker: String,
    number: u32,
    todo: Option<bool>,
    text: &'a str,
    /// Column where the text starts (continuation lines are indented to it)
    content: usize,
}

fn list_item(l: &str) -> Option<Item<'_>> {
    let indent = leading_ws(l);
    let t = &l[indent.len()..];
    let (marker, number, after) = if let Some(c) = t.chars().next().filter(|c| "-*+".contains(*c)) {
        (c.to_string(), 0, &t[1..])
    } else {
        let digits = t.chars().take_while(char::is_ascii_digit).count();
        if digits == 0 || digits > 9 {
            return None;
        }
        let sep = t[digits..]
            .chars()
            .next()
            .filter(|c| *c == '.' || *c == ')')?;
        (sep.to_string(), t[..digits].parse().ok()?, &t[digits + 1..])
    };
    let rest = if after.is_empty() {
        after
    } else {
        after
            .strip_prefix(' ')
            .or_else(|| after.strip_prefix('\t'))?
    };
    let mut content = width(indent) + (t.len() - after.len()) + usize::from(!after.is_empty());
    let mut text = rest;
    let mut todo = None;
    if number == 0 {
        for (mark, checked) in [("[ ]", false), ("[x]", true), ("[X]", true)] {
            if let Some(r) = rest.strip_prefix(mark)
                && (r.is_empty() || r.starts_with(' '))
            {
                todo = Some(checked);
                text = r.strip_prefix(' ').unwrap_or(r);
                content += rest.len() - text.len();
            }
        }
    }
    Some(Item {
        indent,
        marker,
        number,
        todo,
        text,
        content,
    })
}

fn table_delimiter(l: &str) -> bool {
    let t = l.trim();
    t.contains('-') && t.contains('|') | t.contains(':') && t.chars().all(|c| "|-: \t".contains(c))
}

fn table_start(lines: &[&str], i: usize) -> bool {
    lines.get(i).is_some_and(|l| l.contains('|'))
        && lines.get(i + 1).is_some_and(|n| table_delimiter(n))
}

/// The first line of the block the annotations starting at `i` are for: none at the end of the note or of a region
fn annotated(lines: &[&str], i: usize) -> Option<usize> {
    if !annotation(lines[i]) {
        return None;
    }
    let at = i + lines[i..]
        .iter()
        .position(|l| !is_blank(l) && !annotation(l))?;
    (!regions::bound(lines[at])).then_some(at)
}

/// A line that ends a paragraph and starts another block
fn starts_block(l: &str) -> bool {
    annotation(l)
        || regions::bound(l)
        || heading(l).is_some()
        || fence(l).is_some()
        || l.trim_start().starts_with('>')
        || (rule(l) && !l.trim().chars().all(|c| c == '-'))
        || list_item(l).is_some_and(|i| !i.text.is_empty() || i.todo.is_some())
}

/// Blank lines after a block: empty ones are counted; up to the last one made of spaces, they stay in the source of the
/// block (they would be lost otherwise)
fn take_gap(lines: &[&str], i: &mut usize, b: &mut Block) {
    let gap_start = *i;
    while *i < lines.len() && is_blank(lines[*i]) {
        *i += 1;
    }
    let gap = &lines[gap_start..*i];
    let kept = gap.iter().rposition(|l| !l.is_empty()).map_or(0, |p| p + 1);
    for l in &gap[..kept] {
        b.raw.push('\n');
        b.raw.push_str(l);
    }
    b.blanks = i32::try_from(gap.len() - kept).unwrap_or(i32::MAX);
}

/// Splits a note into blocks
// One pass over the lines, a branch per kind of block; b, f, i, l, w are the usual block/fence/index/line/width
#[allow(clippy::too_many_lines, clippy::many_single_char_names)]
pub fn parse(src: &str) -> Doc {
    let mut doc = Doc {
        no_final_newline: !src.is_empty() && !src.ends_with('\n'),
        ..Doc::default()
    };
    let lines: Vec<&str> = src.lines().collect();
    let mut i = 0;
    while i < lines.len() && is_blank(lines[i]) {
        doc.lead.push_str(lines[i]);
        doc.lead.push('\n');
        i += 1;
    }
    // Front matter: only on the first line
    if i == 0 && lines.first() == Some(&"---")
        && let Some(end) = lines
            .iter()
            .skip(1)
            .position(|l| *l == "---" || *l == "...")
        {
            let body = &lines[1..=end];
            let mut b = Block {
                kind: "front".into(),
                text: body.join("\n"),
                raw: lines[..end + 2].join("\n"),
                ..Block::default()
            };
            i = end + 2;
            take_gap(&lines, &mut i, &mut b);
            doc.blocks.push(b);
        }
    // Indentation of the open list items, to give each nested item its depth
    let mut stack: Vec<usize> = Vec::new();
    let mut placer = regions::Placer::default();
    let mut pre = String::new();
    while i < lines.len() {
        if let Some(mark) = placer.reader.read(lines[i]) {
            placer.mark(mark);
            stack.clear();
            loop {
                pre.push_str(lines[i]);
                pre.push('\n');
                i += 1;
                if i >= lines.len() || !is_blank(lines[i]) {
                    break;
                }
            }
            continue;
        }
        let start = i;
        let mut b = Block::default();
        if let Some(at) = annotated(&lines, i) {
            i = at;
            // The annotations of a table (merged cells, backgrounds of the grid) are part of its text
            if !(table_start(&lines, at) && !starts_block(lines[at])) {
                let notes = lines[start..at].iter().map(|l| l.trim());
                b.above = notes
                    .filter(|l| !l.is_empty())
                    .collect::<Vec<_>>()
                    .join("\n");
            }
        }
        let at = i;
        let l = lines[at];
        if list_item(l).is_none() {
            stack.clear();
        }
        if let Some((level, text)) = heading(l) {
            b.kind = "heading".into();
            b.level = level;
            b.text = text.trim_end().to_string();
            i += 1;
        } else if let Some((f, info)) = fence(l) {
            b.kind = "code".into();
            b.fence = f;
            b.lang = info.to_string();
            i += 1;
            let body_start = i;
            let c = b.fence.chars().next().unwrap_or('`');
            while i < lines.len()
                && !fence(lines[i]).is_some_and(|(g, info)| {
                    g.starts_with(c) && g.len() >= b.fence.len() && info.is_empty()
                })
            {
                i += 1;
            }
            b.text = lines[body_start..i].join("\n");
            i = (i + 1).min(lines.len());
        } else if rule(l) {
            b.kind = "rule".into();
            i += 1;
        } else if l.trim_start().starts_with('>') {
            while i < lines.len() && lines[i].trim_start().starts_with('>') {
                i += 1;
            }
            let body: Vec<&str> = lines[at..i]
                .iter()
                .map(|x| {
                    let x = x.trim_start().strip_prefix('>').unwrap_or(x);
                    x.strip_prefix(' ').unwrap_or(x)
                })
                .collect();
            let first = body[0];
            if let Some(rest) = first.strip_prefix("[!")
                && let Some(end) = rest.find(']')
            {
                b.kind = "callout".into();
                b.lang = rest[..end].to_string();
                let after = &rest[end + 1..];
                let fold = after.chars().next().filter(|c| *c == '-' || *c == '+');
                b.fold = fold.map(String::from).unwrap_or_default();
                b.title = after[fold.map_or(0, |_| 1)..].trim().to_string();
                b.text = body[1..].join("\n");
            } else {
                b.kind = "quote".into();
                b.text = body.join("\n");
            }
        } else if let Some(item) = list_item(l) {
            let w = width(item.indent);
            while stack.last().is_some_and(|&top| top > w) {
                stack.pop();
            }
            if stack.last() != Some(&w) {
                stack.push(w);
            }
            b.depth = u32::try_from(stack.len() - 1).unwrap_or(u32::MAX);
            b.kind = match (item.number, item.todo) {
                (_, Some(_)) => "todo",
                (0, None) => "bullet",
                _ => "number",
            }
            .into();
            b.indent = item.indent.to_string();
            b.marker.clone_from(&item.marker);
            b.number = item.number;
            b.checked = item.todo == Some(true);
            let mut text = vec![item.text.to_string()];
            i += 1;
            // Continuation lines: indented to the text, or lazy (not starting another block)
            while i < lines.len() && !is_blank(lines[i]) {
                let n = lines[i];
                let ws = width(leading_ws(n));
                if list_item(n).is_some()
                    || annotated(&lines, i).is_some_and(|k| list_item(lines[k]).is_some())
                    || (ws < item.content && starts_block(n))
                {
                    break;
                }
                let strip = leading_ws(n)
                    .char_indices()
                    .scan(0, |col, (k, c)| {
                        *col += if c == '\t' { 4 } else { 1 };
                        Some((k + c.len_utf8(), *col))
                    })
                    .take_while(|(_, col)| *col <= item.content)
                    .last()
                    .map_or(0, |(k, _)| k);
                text.push(n[strip..].to_string());
                i += 1;
            }
            b.text = text.join("\n");
        } else if table_start(&lines, i) {
            b.kind = "table".into();
            while i < lines.len() && !is_blank(lines[i]) && lines[i].contains('|') {
                i += 1;
            }
            b.text = lines[start..i].join("\n");
        } else {
            b.kind = "para".into();
            i += 1;
            while !regions::bound(l)
                && i < lines.len()
                && !is_blank(lines[i])
                && !starts_block(lines[i])
            {
                // Setext heading underline: the paragraph is kept as source (table-like), rare in Obsidian notes
                if lines[i].trim().chars().all(|c| c == '=' || c == '-') {
                    b.kind = "table".into();
                    i += 1;
                    break;
                }
                i += 1;
            }
            b.text = lines[at..i].join("\n");
        }
        b.raw = lines[start..i].join("\n");
        placer.put(&mut b);
        b.pre = std::mem::take(&mut pre);
        take_gap(&lines, &mut i, &mut b);
        doc.blocks.push(b);
    }
    if !pre.is_empty() || placer.reader.inside() {
        doc.tail = Some(pre);
    }
    doc
}

fn is_list(kind: &str) -> bool {
    matches!(kind, "bullet" | "number" | "todo")
}

/// Markdown of one block from its fields, without the newline at the end
pub fn render(b: &Block) -> String {
    let own = render_own(b);
    if b.above.is_empty() || own.is_empty() {
        return own;
    }
    let indent = if is_list(&b.kind) {
        b.indent.as_str()
    } else {
        ""
    };
    let mut out = String::new();
    for line in b.above.lines() {
        out.push_str(indent);
        out.push_str(line);
        out.push('\n');
    }
    out + &own
}

fn render_own(b: &Block) -> String {
    let prefixed = |text: &str, first: &str, rest: &str| -> String {
        text.split('\n')
            .enumerate()
            .map(|(k, l)| {
                let p = if k == 0 { first } else { rest };
                if l.is_empty() {
                    p.trim_end().to_string()
                } else {
                    format!("{p}{l}")
                }
            })
            .collect::<Vec<_>>()
            .join("\n")
    };
    match b.kind.as_str() {
        "heading" => {
            let hashes = "#".repeat(b.level.clamp(1, 6) as usize);
            format!("{hashes} {}", b.text.replace('\n', " "))
                .trim_end()
                .to_string()
        }
        "bullet" | "todo" | "number" => {
            let marker = if b.kind == "number" {
                format!(
                    "{}{}",
                    b.number.max(1),
                    if b.marker == ")" { ")" } else { "." }
                )
            } else if ["-", "*", "+"].contains(&b.marker.as_str()) {
                b.marker.clone()
            } else {
                "-".into()
            };
            let check = match (b.kind.as_str(), b.checked) {
                ("todo", true) => "[x] ",
                ("todo", false) => "[ ] ",
                _ => "",
            };
            let first = format!("{}{marker} {check}", b.indent);
            let rest = format!("{}{}", b.indent, " ".repeat(marker.chars().count() + 1));
            let out = prefixed(&b.text, &first, &rest);
            if b.text.is_empty() {
                first.trim_end().to_string()
            } else {
                out
            }
        }
        "quote" => prefixed(&b.text, "> ", "> "),
        "callout" => {
            let head = format!("> [!{}]{} {}", b.lang, b.fold, b.title)
                .trim_end()
                .to_string();
            if b.text.is_empty() {
                head
            } else {
                format!("{head}\n{}", prefixed(&b.text, "> ", "> "))
            }
        }
        "code" => {
            let fence = if b.fence.is_empty() { "```" } else { &b.fence };
            // A body that holds the fence would close it early: a longer fence
            let mut fence = fence.to_string();
            while b
                .text
                .lines()
                .any(|l| l.trim_start().starts_with(fence.as_str()))
            {
                fence.push(fence.chars().next().unwrap_or('`'));
            }
            if b.text.is_empty() {
                format!("{fence}{}\n{fence}", b.lang)
            } else {
                format!("{fence}{}\n{}\n{fence}", b.lang, b.text)
            }
        }
        "rule" => "---".into(),
        "front" => format!("---\n{}\n---", b.text),
        // table, para: the text is the source
        _ => b.text.clone(),
    }
}

/// Writes the note back. Untouched blocks give their source back as it was.
pub fn write(doc: &Doc) -> String {
    let mut out = doc.lead.clone();
    let blocks: Vec<&Block> = (0..doc.blocks.len())
        .filter(|&k| !regions::stands_empty(&doc.blocks, k))
        .map(|k| &doc.blocks[k])
        .collect();
    let n = blocks.len();
    // The source of each block and the comments before it
    let parts: Vec<(String, String)> = (0..n)
        .map(|k| {
            let (b, prev) = (blocks[k], k.checked_sub(1).map(|p| blocks[p]));
            if !b.dirty && !b.raw.is_empty() {
                let own = b.region > 0 && regions::without_break(&b.raw).is_some();
                if let Some(pre) = regions::between(prev, b, own) {
                    return (pre, b.raw.clone());
                }
            }
            (regions::between(prev, b, false).unwrap_or_default(), render(b))
        })
        .collect();
    for (k, b) in blocks.iter().enumerate() {
        out.push_str(&parts[k].0);
        out.push_str(&parts[k].1);
        out.push('\n');
        if k + 1 < n {
            let marks = parts[k + 1].0.as_str();
            // Marks that were not read there: the blank lines after the block were for something else
            let made = !marks.is_empty() && marks != blocks[k + 1].pre;
            let blanks = if b.blanks >= 0 && !(made && b.blanks == 0) {
                b.blanks
            } else if !marks.is_empty() {
                // The end of a region follows its last block, a beginning and a break stand apart
                i32::from(b.region <= 0 || b.region == blocks[k + 1].region)
            } else {
                // New block: list items stay together, everything else is separated by an empty line
                i32::from(!(is_list(&b.kind) && is_list(&blocks[k + 1].kind)))
            };
            // Two paragraphs, or a paragraph and a lazy line, must not run into each other
            let blanks = if blanks == 0 && marks.is_empty() && joins(b, blocks[k + 1]) {
                1
            } else {
                blanks
            };
            for _ in 0..blanks {
                out.push('\n');
            }
        } else if b.blanks > 0 {
            for _ in 0..b.blanks {
                out.push('\n');
            }
        }
    }
    out.push_str(&regions::after(blocks.last().copied(), doc.tail.as_deref()));
    if doc.no_final_newline && out.ends_with('\n') {
        out.pop();
    }
    out
}

/// The next block would be read as a continuation of this one without an empty line between them
fn joins(b: &Block, next: &Block) -> bool {
    if !next.above.is_empty() {
        return false;
    }
    match (b.kind.as_str(), next.kind.as_str()) {
        // An annotation is a comment on its own line: it ends the paragraph before it
        (_, "para" | "table")
            if next.text.lines().next().is_some_and(|l| annotation(l) || regions::bound(l))
                || regions::bound(&b.text) =>
        {
            false
        }
        ("para" | "table", "para" | "table") => true,
        (k, "para") if is_list(k) => true,
        ("quote" | "callout", "para") => true,
        _ => false,
    }
}

/// A selection of the text of a block rewritten: `how` is "clear" (without its marks and links, those around it too),
/// "case:upper", "case:lower" or "case:title" (the address of a link keeps its letters). `a`, `b` and the returned
/// selection count UTF-16 units, as a Qt text field does.
pub fn rewrite(text: &str, a: usize, b: usize, how: &str, look: &Look) -> (String, usize, usize) {
    let mut text = text.to_string();
    let (mut from, mut to) = (spans::byte_at(&text, a), spans::byte_at(&text, b));
    let made = if how == "clear" {
        let marks = |r: std::ops::Range<usize>| {
            let before = text[..r.start].trim_end_matches(['*', '_', '~', '=', '`', '[']);
            let after = text[r.end..].trim_start_matches(['*', '_', '~', '=', '`', ']']);
            before.len()..text.len() - after.len()
        };
        let wide = spans::widened(&text, from..to, marks);
        let done = spans::cleared(&text, wide.start, wide.end, look);
        (text, from, to) = (done.text, done.a, done.b);
        if text[..to].ends_with(']') && text[to..].starts_with('(') {
            to += text[to..].find(')').map_or(0, |end| end + 1);
        }
        clear_marks(&text[from..to])
    } else {
        spans::between(&text, from..to, |part| {
            let mut out = String::new();
            let mut rest = part;
            while let Some(link) = rest.find("](") {
                let end = rest[link..].find(')').map_or(rest.len(), |e| link + e + 1);
                out.push_str(&recase(&rest[..link], how));
                out.push_str(&rest[link..end]);
                rest = &rest[end..];
            }
            out.push_str(&recase(rest, how));
            out
        })
    };
    let start = spans::units_at(&text, from);
    let end = start + made.encode_utf16().count();
    (
        format!("{}{made}{}", &text[..from], &text[to..]),
        start,
        end,
    )
}

fn recase(s: &str, how: &str) -> String {
    match how {
        "case:upper" => s.to_uppercase(),
        "case:lower" => s.to_lowercase(),
        "case:title" => {
            let mut first = true;
            s.to_lowercase()
                .chars()
                .map(|c| {
                    if c.is_whitespace() || c == '-' {
                        first = true;
                    } else if first && c.is_alphanumeric() {
                        first = false;
                        return c.to_uppercase().collect();
                    }
                    c.to_string()
                })
                .collect()
        }
        _ => s.to_string(),
    }
}

/// Without emphasis, strike, highlight, code and web links; `[[wikilinks]]` and the `_` inside a word stay
fn clear_marks(s: &str) -> String {
    let mut s = s.to_string();
    let mut from = 0;
    while let Some(mid) = s[from..].find("](").map(|i| from + i) {
        let open = s[..mid].rfind('[');
        let end = s[mid..].find(')').map(|i| mid + i);
        match (open, end) {
            (Some(open), Some(end)) => {
                s.replace_range(mid..=end, "");
                s.remove(open);
                from = mid - 1;
            }
            _ => from = mid + 2,
        }
    }
    for mark in ["**", "~~", "==", "`", "*"] {
        s = s.replace(mark, "");
    }
    let chars: Vec<char> = s.chars().collect();
    let word = |i: Option<usize>| {
        i.and_then(|i| chars.get(i))
            .is_some_and(|c| c.is_alphanumeric())
    };
    let mut out = String::new();
    let mut i = 0;
    while i < chars.len() {
        if chars[i] != '_' {
            out.push(chars[i]);
            i += 1;
            continue;
        }
        let end = i + chars[i..].iter().take_while(|&&c| c == '_').count();
        if word(i.checked_sub(1)) && word(Some(end)) {
            out.extend(&chars[i..end]);
        }
        i = end;
    }
    out
}

/// Inline Markdown of a block as the rich text a Qt Text item shows (the subset of HTML it knows): emphasis, strike, code,
/// links and `[[wikilinks]]`, `==highlight==`, `#tags` in the accent colour, coloured and styled text (`size`: pixels of the
/// letters). Hard breaks as Obsidian shows them.
pub fn inline_html(text: &str, accent: &str, days: bool, look: &Look, size: u32) -> String {
    let o = inline_options();
    let (escaped, _) = escape_block_marker(text);
    // comrak drops `file:` addresses; the editor gives them their name back when clicked
    let escaped = escaped.replace("](file:", "](localfile:");
    let arena = comrak::Arena::new();
    let root = comrak::parse_document(&arena, &spans::guarded(&escaped), &o);
    spans::wrap(&arena, spans::undress(root, look, Target::Qt(size)));
    let mut html = String::new();
    // Writing to a String does not fail
    let _ = comrak::format_html(root, &o, &mut html);
    let html = html.replace(spans::GUARD, "");
    let html = html
        .trim_end()
        .trim_start_matches("<p>")
        .trim_end_matches("</p>")
        .replace("</p>\n<p>", "<br><br>");
    let html = html
        .replace("<del>", "<s>")
        .replace("</del>", "</s>")
        .replace("<mark>", "<span style=\"background-color:#55ffd166\">")
        .replace("</mark>", "</span>");
    // A mention (`[@Name](mailto:…)`) opens the person, an ordinary address its application. A mail written as
    // `message://…` loses the slashes: Qt reads what follows them as a host name and the address as empty
    let html = mentions(&html).replace("<a href=\"message://", "<a href=\"message:");
    tags(&html, accent, days)
}

fn mentions(html: &str) -> String {
    let mut parts = html.split("<a href=\"");
    let mut out = parts.next().unwrap_or("").to_string();
    for part in parts {
        out.push_str("<a href=\"");
        let mention = (part.starts_with("mailto:") || part.starts_with("tel:"))
            && part.split_once("\">").is_some_and(|(_, label)| {
                // The name may be coloured
                let coloured = label.strip_prefix("<span ").and_then(|l| l.split_once('>'));
                coloured.map_or(label, |(_, name)| name).starts_with('@')
            });
        if mention {
            out.push_str("person:");
        }
        out.push_str(part);
    }
    out
}

/// "2026-12-03" at the start of `chars`, not part of a longer word
fn day_at(chars: &[char]) -> bool {
    if chars.len() < 10 {
        return false;
    }
    let shape = chars[..10].iter().enumerate().all(|(i, c)| {
        if i == 4 || i == 7 {
            *c == '-'
        } else {
            c.is_ascii_digit()
        }
    });
    let two =
        |i: usize| chars[i].to_digit(10).unwrap_or(0) * 10 + chars[i + 1].to_digit(10).unwrap_or(0);
    shape
        && (1..=12).contains(&two(5))
        && (1..=31).contains(&two(8))
        && !chars
            .get(10)
            .is_some_and(|c| c.is_alphanumeric() || *c == '-')
}

fn inline_options() -> comrak::Options<'static> {
    let mut o = comrak::Options::default();
    o.extension.strikethrough = true;
    o.extension.autolink = true;
    o.extension.wikilinks_title_after_pipe = true;
    o.extension.highlight = true;
    o.render.hardbreaks = true;
    o
}

/// The text of a block is never a block itself: a leading marker ("# ", "- ", "1. ", "> "…) is escaped with a backslash.
/// Gives the escaped text and the byte offset in the first line where the backslash was put.
fn escape_block_marker(text: &str) -> (String, Option<usize>) {
    let first = text.lines().next().unwrap_or("");
    match list_item(first) {
        Some(item) if item.number > 0 => {
            let at = item.indent.len() + item.number.to_string().len();
            (format!("{}\\{}", &text[..at], &text[at..]), Some(at))
        }
        _ if heading(first).is_some()
            || fence(first).is_some()
            || first.trim_start().starts_with('>')
            || rule(first)
            || list_item(first).is_some() =>
        {
            let at = leading_ws(first).len();
            (format!("{}\\{}", &text[..at], &text[at..]), Some(at))
        }
        _ => (text.to_string(), None),
    }
}

// One flag per look a character can have, combined freely
#[allow(clippy::struct_excessive_bools)]
#[derive(Clone, Copy, Default, PartialEq)]
struct Style {
    bold: bool,
    italic: bool,
    strike: bool,
    code: bool,
    link: bool,
    mark: bool,
    marker: bool,
    tag: bool,
    /// The comment of a span
    comment: bool,
    /// The look of the spans over it, by its place in their list (0: none)
    look: usize,
}

/// Inline Markdown of the block being edited as rich text that keeps every character where it is (one character of the
/// rich text for one of the source, a paragraph per line): emphasis, strike, code, links show as they will look, their
/// marks (`**`, `_`, backticks, brackets) stay, greyed; the comments around coloured text too, small. The cursor positions of the `TextEdit` are those of the source.
// One walk of the inline tree then one of the characters; s, e, k, n, o are start/end/index/node/options
#[allow(clippy::too_many_lines, clippy::many_single_char_names)]
pub fn highlight(text: &str, accent: &str, muted: &str, look: &Look, size: u32) -> String {
    use comrak::nodes::NodeValue as V;
    let (escaped, shift) = escape_block_marker(text);
    // What is put in each line to be read as it is shown: the byte column and the length (never two in a line)
    let mut added: Vec<Option<(usize, usize)>> = escaped
        .split('\n')
        .map(|l| spans::guard_at(l).map(|c| (c, spans::GUARD.len_utf8())))
        .collect();
    if let Some(k) = shift {
        added[0] = Some((k, 1));
    }
    let src = spans::guarded(&escaped);
    let starts: Vec<usize> = std::iter::once(0)
        .chain(text.match_indices('\n').map(|(i, _)| i + 1))
        .collect();
    let mut st = vec![Style::default(); text.len()];
    let arena = comrak::Arena::new();
    let mut o = inline_options();
    o.render.sourcepos = true;
    let root = comrak::parse_document(&arena, &src, &o);
    // Byte offset in `text` of a 1-based line and byte column of `src`
    let at = |line: usize, col: usize| -> Option<usize> {
        let mut c = col.checked_sub(1)?;
        if let Some((k, len)) = added.get(line - 1).copied().flatten() {
            if (k..k + len).contains(&c) {
                return None;
            }
            if c > k {
                c -= len;
            }
        }
        Some(starts.get(line.checked_sub(1)?)? + c)
    };
    let range = |n: &comrak::nodes::AstNode| -> Option<(usize, usize)> {
        let sp = n.data().sourcepos;
        let s = at(sp.start.line, sp.start.column)
            .or_else(|| at(sp.start.line, sp.start.column + 1))
            .or_else(|| at(sp.start.line, sp.start.column + spans::GUARD.len_utf8()))?;
        let mut e = at(sp.end.line, sp.end.column)? + 1;
        while e < text.len() && !text.is_char_boundary(e) {
            e += 1;
        }
        (s < e && e <= text.len()).then_some((s, e))
    };
    for n in root.descendants() {
        // Matched in place: cloning the value would copy the text of every node, on every key press
        let set: fn(&mut Style) = match &n.data().value {
            V::Strong(_) => |s| s.bold = true,
            V::Emph(_) => |s| s.italic = true,
            V::Strikethrough(_) => |s| s.strike = true,
            V::Highlight => |s| s.mark = true,
            V::Link(_) | V::WikiLink(_) | V::Image(_) => |s| s.link = true,
            V::Code(_) => |s| s.code = true,
            _ => continue,
        };
        let Some((s, e)) = range(n) else { continue };
        for x in &mut st[s..e] {
            set(x);
        }
        if matches!(n.data().value, V::Code(_)) {
            // The backticks around the code
            let ticks = text[s..e].chars().take_while(|c| *c == '`').count();
            for k in (s..s + ticks).chain(e - ticks.min(e - s)..e) {
                st[k].marker = true;
            }
            continue;
        }
        // Marks: what the node covers that none of its children does
        let mut covered = vec![false; e - s];
        for c in n.children() {
            if let Some((cs, ce)) = range(c) {
                for k in cs.max(s)..ce.min(e) {
                    covered[k - s] = true;
                }
            }
        }
        for (k, cov) in covered.iter().enumerate() {
            if !cov && text.as_bytes()[s + k] != b'\n' {
                st[s + k].marker = true;
            }
        }
    }
    // #tags outside code
    let b = text.as_bytes();
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'#' && !st[i].code && (i == 0 || b[i - 1].is_ascii_whitespace()) {
            let len = text[i + 1..]
                .chars()
                .take_while(|c| c.is_alphanumeric() || matches!(c, '_' | '-' | '/'))
                .map(char::len_utf8)
                .sum::<usize>();
            if len > 0 && !text[i + 1..i + 1 + len].chars().all(|c| c.is_ascii_digit()) {
                for x in &mut st[i..i + 1 + len] {
                    x.tag = true;
                }
                i += 1 + len;
                continue;
            }
        }
        i += 1;
    }
    let (covers, looks) = spans::covers(text, look, size);
    for (r, cover) in covers {
        for x in &mut st[r] {
            match cover {
                spans::Cover::Comment => x.comment = true,
                spans::Cover::Text(n) => x.look = n,
            }
        }
    }
    let css = |s: &Style| -> String {
        if s.comment {
            return "font-family:'Fili Hidden';font-size:1px;".to_string();
        }
        let mut c = looks[s.look].clone();
        let coloured = c.starts_with("color:") || c.contains(";color:");
        if s.bold {
            c.push_str("font-weight:600;");
        }
        if s.italic {
            c.push_str("font-style:italic;");
        }
        if s.strike {
            c.push_str("text-decoration:line-through;");
        }
        if s.code {
            c.push_str("font-family:'JetBrains Mono',monospace;");
        }
        if s.mark {
            c.push_str("background-color:#55ffd166;");
        }
        if s.marker {
            let _ = write!(c, "color:{muted};");
        } else if (s.link || s.tag) && !coloured {
            let _ = write!(c, "color:{accent};");
        }
        c
    };
    let mut out = String::new();
    for (n, line) in text.split('\n').enumerate() {
        let base = starts[n];
        out.push_str(
            "<p style=\"margin:0px; -qt-block-indent:0; text-indent:0px; white-space:pre-wrap\">",
        );
        let mut run = String::new();
        let mut cur: Option<Style> = None;
        let flush = |out: &mut String, run: &mut String, cur: &Option<Style>| {
            if run.is_empty() {
                return;
            }
            let c = cur.map(|s| css(&s)).unwrap_or_default();
            if c.is_empty() {
                out.push_str(run);
            } else {
                let _ = write!(out, "<span style=\"{c}\">{run}</span>");
            }
            run.clear();
        };
        for (k, ch) in line.char_indices() {
            let s = st[base + k];
            if cur != Some(s) {
                flush(&mut out, &mut run, &cur);
                cur = Some(s);
            }
            match ch {
                '&' => run.push_str("&amp;"),
                '<' => run.push_str("&lt;"),
                '>' => run.push_str("&gt;"),
                c => run.push(c),
            }
        }
        flush(&mut out, &mut run, &cur);
        out.push_str("</p>");
    }
    out
}

/// `#tag` outside markup and code, in the accent colour
fn tags(html: &str, accent: &str, days: bool) -> String {
    let mut out = String::with_capacity(html.len());
    let (mut in_tag, mut in_code, mut in_link) = (false, 0, false);
    let chars: Vec<char> = html.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        if c == '<' {
            in_tag = true;
            let rest: String = chars[i..chars.len().min(i + 7)].iter().collect();
            if rest.starts_with("<a ") {
                in_link = true;
            } else if rest.starts_with("</a>") {
                in_link = false;
            }
            if rest.starts_with("<code") {
                in_code += 1;
            } else if rest.starts_with("</code") {
                in_code -= 1;
            }
        }
        let starts_word = i == 0 || chars[i - 1].is_whitespace() || chars[i - 1] == '>';
        if !in_tag && in_code == 0 && c == '#' && starts_word {
            let len = chars[i + 1..]
                .iter()
                .take_while(|c| c.is_alphanumeric() || matches!(c, '_' | '-' | '/'))
                .count();
            if len > 0 && !chars[i + 1..i + 1 + len].iter().all(char::is_ascii_digit) {
                let tag: String = chars[i..i + 1 + len].iter().collect();
                let _ = write!(out, "<span style=\"color:{accent}\">{tag}</span>");
                i += 1 + len;
                continue;
            }
        }
        // A day opens Agenda
        if days
            && !in_tag
            && !in_link
            && in_code == 0
            && (starts_word || chars[i - 1] == '(')
            && day_at(&chars[i..])
        {
            let day: String = chars[i..i + 10].iter().collect();
            let _ = write!(out, "<a href=\"date:{day}\">{day}</a>");
            i += 10;
            continue;
        }
        if c == '>' {
            in_tag = false;
        }
        out.push(c);
        i += 1;
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn look() -> Look {
        Look::from_json(r##"{"hues":{"red":"#ff0000"},"styles":[["big",[["size",["xl"]],["weight",["bold"]]]]]}"##)
    }

    #[test]
    fn columns_are_read_and_written_back() {
        let places = |t: &str| {
            parse(t)
                .blocks
                .iter()
                .map(|b| format!("{}{}:{}", b.region, b.col, b.text))
                .collect::<Vec<_>>()
        };
        let two = "a\n\n<!-- fili: begin columns=2 gap=l -->\nb\n\n<!-- fili: break=column -->\n- c\n<!-- fili: end -->\nd\n";
        assert_eq!(places(two), ["00:a", "10:b", "11:c", "00:d"]);
        for t in [
            two,
            // Blank lines around the comments, no blank line, no newline at the end, no end at all
            "<!-- fili: begin columns=2 -->\n\n  \nb\n<!-- fili: break=column -->\n\nc\n\n\n<!-- fili: end -->",
            "<!-- fili: begin columns=3 -->\nb\n\n<!-- fili: break=column -->\nc\n",
            // Empty columns, too many breaks, an empty region, one after another
            "<!-- fili: begin columns=2 -->\n<!-- fili: break=column -->\nc\n<!-- fili: end -->\n",
            "<!-- fili: begin columns=2 -->\na\n<!-- fili: break=column -->\nb\n<!-- fili: break=column -->\nc\n<!-- fili: end -->\n",
            "<!-- fili: begin columns=2 -->\n<!-- fili: end -->\n",
            "<!-- fili: begin columns=2 -->\na\n<!-- fili: end -->\n<!-- fili: begin columns=2 -->\nb\n<!-- fili: end -->\n\nc\n",
            // A break among other keys, a region in another, one without columns, an end alone
            "<!-- fili: begin columns=2 -->\na\n\n<!-- fili: break=column float=right -->\n![[p.png]]\n<!-- fili: end -->\n",
            "<!-- fili: begin fill=red -->\n<!-- fili: begin columns=2 -->\na\n<!-- fili: begin columns=2 -->\nb\n<!-- fili: break=column -->\n<!-- fili: end -->\nc\n<!-- fili: end -->\nd\n<!-- fili: end -->\n",
            "a\n<!-- fili: end -->\nb\n<!-- fili: break=column -->\nc\n",
            "```\n<!-- fili: begin columns=2 -->\n```\n",
            "<!-- fili: begin columns=2 -->\na\n\n<!-- fili: fill=red -->\n\n<!-- fili: break=column -->\n- b\n<!-- fili: end -->\n",
        ] {
            assert_eq!(write(&parse(t)), t, "{t:?}");
        }
        assert_eq!(
            places("<!-- fili: begin columns=2 -->\n<!-- fili: break=column -->\nc\n"),
            ["11:c"]
        );
        let own = parse(
            "<!-- fili: begin columns=2 -->\na\n\n<!-- fili: break=column float=right -->\n![[p]]\n",
        );
        assert_eq!(
            (own.blocks[1].col, own.blocks[1].text.as_str()),
            (1, "![[p]]")
        );
        assert_eq!(own.blocks[1].above, "<!-- fili: float=right -->");
        // A break after an annotation, before anything
        let own = parse(
            "<!-- fili: begin columns=2 -->\na\n\n<!-- fili: fill=red -->\n<!-- fili: break=column -->\n# b\n",
        );
        assert_eq!(
            (own.blocks[1].col, own.blocks[1].above.as_str()),
            (1, "<!-- fili: fill=red -->")
        );
    }

    #[test]
    fn the_annotations_of_a_block_are_apart() {
        let read = |t: &str| {
            let d = parse(t);
            assert_eq!(write(&d), t, "{t:?}");
            d.blocks
        };
        let kinds = |b: &[Block]| {
            b.iter()
                .map(|b| format!("{}:{}:{}", b.kind, b.text, b.above.matches("fili").count()))
                .collect::<Vec<_>>()
        };
        let t = "a\n<!-- fili: .boxed -->\n\n  <!-- fili: width=wide -->\n## b\n\n<!-- fili: fill=red -->\n```\nc\n```\n<!-- fili: fill=red -->\n> q\n> r\n<!-- fili: text=center -->\nd\ne\n<!-- fili: radius=s -->\n---\n<!-- fili: fill=red -->\nT\n===\n";
        assert_eq!(
            kinds(&read(t)),
            [
                "para:a:0",
                "heading:b:2",
                "code:c:1",
                "quote:q\nr:1",
                "para:d\ne:1",
                "rule::1",
                "table:T\n===:1"
            ]
        );
        assert_eq!(
            read(t)[1].above,
            "<!-- fili: .boxed -->\n<!-- fili: width=wide -->"
        );
        // Above a list, or an item, nested too; a piece of an item is its text
        let t = "<!-- fili: .boxed -->\n- a\n  <!-- fili: fill=red -->\n  - b\n    <!-- not ours -->\n<!-- fili: fill=blue -->\n- c\n";
        assert_eq!(
            kinds(&read(t)),
            ["bullet:a:1", "bullet:b\n<!-- not ours -->:1", "bullet:c:1"]
        );
        assert_eq!(read(t)[1].depth, 1);
        // Above nothing, it is only a line
        assert_eq!(
            kinds(&read("a\n\n<!-- fili: fill=red -->\n")),
            ["para:a:0", "para:<!-- fili: fill=red -->:0"]
        );
        assert_eq!(
            kinds(&read("<!-- fili: fill=red -->\n<!-- fili: end -->\n")).len(),
            2
        );

        // Changed, they are written above the block, at the place of the item
        let mut d = parse(t);
        for b in &mut d.blocks {
            b.dirty = true;
        }
        assert_eq!(write(&d), t);
        d.blocks[0].above.clear();
        d.blocks[2].kind = "para".into();
        d.blocks[2].blanks = 0;
        assert_eq!(
            write(&d),
            "- a\n  <!-- fili: fill=red -->\n  - b\n    <!-- not ours -->\n<!-- fili: fill=blue -->\nc\n"
        );
        d.blocks[2].text.clear();
        assert!(!write(&d).contains("blue"));
    }

    #[test]
    fn columns_made_in_the_editor_are_written() {
        let block = |text: &str, region, col| Block {
            kind: "para".into(),
            text: text.into(),
            blanks: -1,
            dirty: true,
            region,
            col,
            keys: if region > 0 { "columns=2".into() } else { String::new() },
            ..Block::default()
        };
        let made = |blocks: Vec<Block>| write(&Doc { blocks, ..Doc::default() });
        let text = "a\n\n<!-- fili: begin columns=2 -->\nb\n\n<!-- fili: break=column -->\nc\n<!-- fili: end -->\n\nd\n";
        assert_eq!(made(vec![block("a", 0, 0), block("b", 7, 0), block("c", 7, 1), block("d", 0, 0)]), text);
        // An empty column is not lost when another has something, and keeps nothing alive alone
        assert_eq!(
            made(vec![block("", 7, 0), block("c", 7, 1)]),
            "<!-- fili: begin columns=2 -->\n<!-- fili: break=column -->\nc\n<!-- fili: end -->\n"
        );
        assert_eq!(made(vec![block("a", 0, 0), block("", 7, 0), block("", 7, 1)]), "a\n");

        // Moved out, the comments no longer say the truth: written anew, the text untouched
        let mut d = parse(text);
        d.blocks[2].region = 0;
        d.blocks[2].col = 0;
        d.blocks[2].keys.clear();
        d.blocks[1].region = 0;
        d.blocks[1].keys.clear();
        assert_eq!(write(&d), "a\n\nb\n\nc\n\nd\n");
        // A break of its own goes with the column
        let mut d = parse("<!-- fili: begin columns=2 -->\na\n\n<!-- fili: break=column float=right -->\n![[p]]\n<!-- fili: end -->\n");
        d.blocks[1].col = 0;
        assert!(!write(&d).contains("break"));
    }

    #[test]
    fn coloured_text_shows_its_colour() {
        let html = |t: &str| inline_html(t, "#a", false, &look(), 14);
        assert_eq!(
            html("<!--fili: color=red-->a **b**<!--/fili--> c"),
            "<span style=\"color:#ff0000;\">a </span><strong><span style=\"color:#ff0000;\">b</span></strong> c"
        );
        let h = html("x\n<!--fili: .big fill=#11223344-->y<!--/fili-->");
        assert!(h.contains("background-color:#44112233;font-size:21px;font-weight:700;\">y</span>"), "{h}");
        let h = html("<!--fili: color=red-->[@Ann](mailto:a@b.c) #tag");
        assert!(h.contains("href=\"person:mailto:a@b.c\""), "{h}");
        assert!(!h.contains(spans::GUARD) && !h.contains("raw HTML"), "{h}");

        for t in [
            "<!--fili: color=red-->é **b** <!--fili: .big-->c<!--/fili--><!--/fili--> d",
            "a\n<!--fili: color=red-->**b**<!--/fili-->",
            "# <!--fili: color=red-->b",
        ] {
            assert_eq!(plain(&highlight(t, "#a", "#m", &look(), 14)), t, "{t:?}");
        }
        let h = highlight("a\n<!--fili: color=red-->**b** [c](u)<!--/fili-->", "#a", "#m", &look(), 14);
        assert!(h.contains("font-family:'Fili Hidden';font-size:1px;\">&lt;!--fili: color=red--&gt;</span>"), "{h}");
        assert!(h.contains("color:#ff0000;font-weight:600;color:#m;\">**</span>"), "{h}");
        assert!(h.contains("color:#ff0000;font-weight:600;\">b</span>"), "{h}");
        assert!(h.contains("color:#ff0000;\">c</span>"), "{h}");
    }

    #[test]
    fn colours_are_cleared_and_kept_by_a_change_of_case() {
        let t = "<!--fili: color=red-->**late**<!--/fili--> b";
        let at = t.find("late").unwrap();
        assert_eq!(rewrite(t, at, at + 4, "clear", &look()), ("late b".into(), 0, 4));
        let (upper, ..) = rewrite(t, 5, t.len(), "case:upper", &look());
        assert_eq!(upper, "<!--fili: color=red-->**LATE**<!--/fili--> B");
    }

    const NOTE: &str = "---\ntags: [a, b]\naliases:\n  - X\n---\n\n# Title\n\nSome *text* with [[Link|alias]] and #tag.\nA hard break line.\n\n## Tasks\n- [ ] first\n- [x] done\n  - nested bullet\n    continued\n1. one\n2) two\n\n> [!warning]- Careful\n> body line\n>\n> second\n\n> a quote\n\n```rust\nfn main() {}\n```\n\n---\n\n| a | b |\n|---|:-:|\n| 1 | 2 |\n\nText\n===\n\n   \n\nend";

    #[test]
    fn unchanged_note_is_written_back_byte_for_byte() {
        for src in [
            NOTE,
            "",
            "\n\n",
            "a\n",
            "a",
            "\n\n# h\n\n\n\npara\n",
            "- a\n\n- b\n",
            "~~~\nx\n```\n~~~\n",
            "```\nunclosed\n",
            "text\n- item\n",
            "* a\n+ b\n\t- tab\n",
        ] {
            assert_eq!(write(&parse(src)), src, "{src:?}");
        }
    }

    #[test]
    fn blocks_have_their_kinds_and_fields() {
        let d = parse(NOTE);
        let kinds: Vec<&str> = d.blocks.iter().map(|b| b.kind.as_str()).collect();
        assert_eq!(
            kinds,
            [
                "front", "heading", "para", "heading", "todo", "todo", "bullet", "number",
                "number", "callout", "quote", "code", "rule", "table", "table", "para"
            ]
        );
        let b = &d.blocks;
        assert_eq!(b[1].level, 1);
        assert_eq!(b[1].text, "Title");
        assert_eq!(
            b[2].text,
            "Some *text* with [[Link|alias]] and #tag.\nA hard break line."
        );
        assert!(!b[4].checked && b[5].checked);
        assert_eq!(b[6].depth, 1);
        assert_eq!(b[6].text, "nested bullet\ncontinued");
        assert_eq!((b[8].number, b[8].marker.as_str()), (2, ")"));
        assert_eq!(
            (b[9].lang.as_str(), b[9].fold.as_str(), b[9].title.as_str()),
            ("warning", "-", "Careful")
        );
        assert_eq!(b[9].text, "body line\n\nsecond");
        assert_eq!(
            (b[11].lang.as_str(), b[11].text.as_str()),
            ("rust", "fn main() {}")
        );
    }

    #[test]
    fn edited_blocks_are_rendered_from_their_fields() {
        let mut d = parse(NOTE);
        for b in &mut d.blocks {
            b.dirty = true;
        }
        // Rendering every block from its fields reads back as the same blocks
        let again = parse(&write(&d));
        let strip = |d: &Doc| {
            d.blocks
                .iter()
                .map(|b| {
                    (
                        b.kind.clone(),
                        b.text.clone(),
                        b.level,
                        b.depth,
                        b.checked,
                        b.lang.clone(),
                    )
                })
                .collect::<Vec<_>>()
        };
        assert_eq!(strip(&again), strip(&d));
    }

    #[test]
    fn a_selection_is_cleared_or_recased() {
        let done = |t: &str, a, b, how| rewrite(t, a, b, how, &Look::default());
        assert_eq!(
            done("a **bold** b", 4, 8, "clear"),
            ("a bold b".into(), 2, 6)
        );
        assert_eq!(
            done("[Void](https://v.org) x", 1, 5, "clear"),
            ("Void x".into(), 0, 4)
        );
        assert_eq!(
            done("_it_ snake_case [[Note]]", 0, 24, "clear").0,
            "it snake_case [[Note]]"
        );
        // The positions are UTF-16: the emoji counts for two
        assert_eq!(done("🙂 été", 3, 6, "case:upper"), ("🙂 ÉTÉ".into(), 3, 6));
        assert_eq!(
            done("see [a b](http://X/y) now", 0, 25, "case:upper").0,
            "SEE [A B](http://X/y) NOW"
        );
        assert_eq!(
            done("**l'été** à-venir", 0, 17, "case:title").0,
            "**L'été** À-Venir"
        );
    }

    #[test]
    fn the_annotation_of_a_table_stays_with_it() {
        let src = "text\n<!-- fili: fill.yellow=A2 -->\n| a |\n| - |\n| 1 |\n\nend\n";
        let doc = parse(src);
        assert_eq!(doc.blocks.len(), 3);
        assert_eq!(doc.blocks[1].kind, "table");
        assert!(doc.blocks[1].text.starts_with("<!-- fili:"));
        assert_eq!(write(&doc), src);
        // A region's opening is not the table's
        let doc = parse("<!-- fili: begin columns=2 -->\n\n| a |\n| - |\n");
        assert_eq!(doc.blocks[0].text, "| a |\n| - |");
        let doc = parse("<!-- fili: begin fill=red -->\n| a |\n| - |\n");
        assert_eq!(doc.blocks[1].text, "| a |\n| - |");
    }

    #[test]
    fn new_blocks_get_the_usual_spacing() {
        let blk = |kind: &str, text: &str| Block {
            kind: kind.into(),
            text: text.into(),
            level: 2,
            blanks: -1,
            dirty: true,
            ..Block::default()
        };
        let d = Doc {
            blocks: vec![
                blk("heading", "H"),
                blk("todo", "a"),
                blk("bullet", "b"),
                blk("para", "p"),
                blk("para", "q"),
            ],
            ..Doc::default()
        };
        assert_eq!(write(&d), "## H\n\n- [ ] a\n- b\n\np\n\nq\n");
    }

    #[test]
    fn a_code_body_holding_the_fence_gets_a_longer_one() {
        let b = Block {
            kind: "code".into(),
            text: "```\nx".into(),
            ..Block::default()
        };
        assert_eq!(render(&b), "````\n```\nx\n````");
    }

    #[test]
    fn inline_text_becomes_rich_text() {
        let h = inline_html(
            "Some *it* **bold** ~~gone~~ `#code` [[Note|alias]] #tag ==hi==",
            "#f00",
            true, &look(), 14);
        assert!(
            h.contains("<em>it</em>")
                && h.contains("<strong>bold</strong>")
                && h.contains("<s>gone</s>"),
            "{h}"
        );
        assert!(h.contains("<code>#code</code>"), "no tag inside code: {h}");
        assert!(h.contains("alias</a>"), "{h}");
        assert!(h.contains("<span style=\"color:#f00\">#tag</span>"), "{h}");
        assert!(!h.starts_with("<p>"), "{h}");
        assert_eq!(inline_html("- not a list", "#f00", true, &look(), 14), "- not a list");
        assert_eq!(inline_html("1. not a list", "#f00", true, &look(), 14), "1. not a list");
        assert_eq!(inline_html("a\nb", "#f00", true, &look(), 14), "a<br />\nb");
    }

    // The rich text of the block being edited keeps every character of the source, in order
    fn plain(html: &str) -> String {
        let mut out = String::new();
        let mut in_tag = false;
        for c in html.replace("</p><p", "\n<p").chars() {
            match c {
                '<' => in_tag = true,
                '>' => in_tag = false,
                c if !in_tag => out.push(c),
                _ => {}
            }
        }
        out.replace("&lt;", "<")
            .replace("&gt;", ">")
            .replace("&amp;", "&")
    }

    #[test]
    fn highlighted_text_keeps_the_source_and_greys_the_marks() {
        for t in [
            "Some **bold** and __bold__, *it* _it_ ~~gone~~ `code` ==hi== [[Note|alias]] [a](http://x) #tag é **à**",
            "# not a heading",
            "1. not a list",
            "a <b> & c\nsecond line",
            "",
            "**unclosed",
        ] {
            assert_eq!(plain(&highlight(t, "#a", "#m", &look(), 14)), t, "{t:?}");
        }
        let h = highlight("x **bold** y", "#a", "#m", &look(), 14);
        assert!(h.contains("<span style=\"font-weight:600;color:#m;\">**</span><span style=\"font-weight:600;\">bold</span>"), "{h}");
        let h = highlight("__b__", "#a", "#m", &look(), 14);
        assert!(h.contains("font-weight:600;\">b<"), "{h}");
        let h = highlight("`c` [l](u) #t", "#a", "#m", &look(), 14);
        assert!(h.contains("color:#m;\">`</span>"), "{h}");
        assert!(
            h.contains("color:#a;\">l</span>") && h.contains("color:#m;\">](u)</span>"),
            "{h}"
        );
        assert!(h.contains("color:#a;\">#t</span>"), "{h}");
        let h = highlight("# h **b**", "#a", "#m", &look(), 14);
        assert!(h.contains("font-weight:600;\">b<"), "{h}");
    }

    #[test]
    fn days_mentions_and_files_become_links_in_the_preview() {
        let h = inline_html(
            "on 2026-12-10 (2026-01-02) `2026-12-10` [2026-12-10](http://x) 2026-13-01 x2026-12-10",
            "#a",
            true, &look(), 14);
        assert_eq!(h.matches("href=\"date:").count(), 2, "{h}");
        let h = inline_html(
            "[@Ann](mailto:a@b.c) [write](mailto:a@b.c) [f](file:///tmp/a%20b.pdf)",
            "#a",
            true, &look(), 14);
        assert!(h.contains("href=\"person:mailto:a@b.c\">@Ann"), "{h}");
        assert!(h.contains("href=\"mailto:a@b.c\">write"), "{h}");
        assert!(h.contains("href=\"localfile:///tmp/a%20b.pdf\""), "{h}");
        // A link to a mail (Facteur) stays as it is: the editor hands it to its application
        for link in ["message:%3Ca@b.c%3E", "message://%3Ca@b.c%3E"] {
            let h = inline_html(&format!("[Hi]({link})"), "#a", true, &look(), 14);
            assert!(h.contains("href=\"message:%3Ca@b.c%3E\""), "{h}");
        }
    }
}
