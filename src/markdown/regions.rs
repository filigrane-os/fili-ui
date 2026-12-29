//! Columns (Fili Layout, `<!-- fili: begin columns=2 -->` … `<!-- fili: break=column -->` … `<!-- fili: end -->`). The blocks
//! know the region and the column they are in; the comments are kept as the source before a block (`Block::pre`) and
//! written back byte for byte while they still say where the block is, else written anew.
use std::fmt::Write as _;
use super::doc::Block;

/// A region has at most this many columns
pub const MOST: u32 = 4;
const BREAK: &str = "break=column";

/// The keys of a line that is only a `<!-- fili: … -->` comment
fn body(l: &str) -> Option<&str> {
    Some(
        l.trim()
            .strip_prefix("<!-- fili:")?
            .strip_suffix("-->")?
            .trim(),
    )
}

/// An annotation of the next block, not a line opening or closing a region
pub fn annotation(l: &str) -> bool {
    body(l).is_some() && !bound(l)
}

/// A line opening or closing a region
pub fn bound(l: &str) -> bool {
    body(l).is_some_and(|b| matches!(b.split_whitespace().next(), Some("begin" | "end")))
}

/// The number of columns the keys of a region ask for (1 without any)
pub fn columns(keys: &str) -> u32 {
    keys.split_whitespace()
        .find_map(|k| k.strip_prefix("columns="))
        .and_then(|n| n.parse().ok())
        .unwrap_or(1)
        .clamp(1, MOST)
}

#[derive(Clone, Debug, PartialEq)]
pub enum Mark {
    /// A region in columns opens, with its keys
    Begin(String),
    Break,
    End,
}

/// Follows the regions line by line: the bounds of a region without columns, or inside columns, are not marks
#[derive(Default)]
pub struct Reader {
    /// The open regions; true for the one in columns
    open: Vec<bool>,
}

impl Reader {
    pub fn inside(&self) -> bool {
        self.open.contains(&true)
    }

    /// The mark a line is, or None (a block then)
    pub fn read(&mut self, l: &str) -> Option<Mark> {
        let b = body(l)?;
        let mut words = b.split_whitespace();
        match words.next() {
            Some("begin") => {
                let keys = words.collect::<Vec<_>>().join(" ");
                let ours = !self.inside() && columns(&keys) > 1;
                self.open.push(ours);
                ours.then_some(Mark::Begin(keys))
            }
            Some("end") => (self.open.pop() == Some(true)).then_some(Mark::End),
            _ => (b == BREAK && self.open.last() == Some(&true)).then_some(Mark::Break),
        }
    }
}

/// Where a block is: the keys of its region and its column, None outside
type Place = Option<(String, u32)>;

fn next_column(keys: &str, col: u32) -> u32 {
    (col + 1).min(columns(keys) - 1)
}

/// The annotations above a block with a `break=column` among other keys: the text without it
pub fn without_break(text: &str) -> Option<String> {
    let mut found = false;
    let mut heading = true;
    let lines: Vec<String> = text
        .split('\n')
        .filter_map(|l| {
            heading = heading && (l.trim().is_empty() || annotation(l));
            match body(l).filter(|_| heading) {
                Some(b) if b.split_whitespace().any(|k| k == BREAK) => {
                    found = true;
                    let keys: Vec<_> = b.split_whitespace().filter(|k| *k != BREAK).collect();
                    (!keys.is_empty()).then(|| format!("<!-- fili: {} -->", keys.join(" ")))
                }
                _ => Some(l.to_string()),
            }
        })
        .collect();
    found.then(|| lines.join("\n"))
}

/// Gives the blocks their places, from the marks before each one
#[derive(Default)]
pub struct Placer {
    pub reader: Reader,
    region: i32,
    place: Place,
}

impl Placer {
    pub fn mark(&mut self, m: Mark) {
        self.place = match (m, self.place.take()) {
            (Mark::Begin(keys), _) => {
                self.region += 1;
                Some((keys, 0))
            }
            (Mark::Break, Some((keys, col))) => {
                let col = next_column(&keys, col);
                Some((keys, col))
            }
            (Mark::Break | Mark::End, _) => None,
        };
    }

    pub fn put(&mut self, b: &mut Block) {
        if self.place.is_some() && self.reader.open.last() == Some(&true) {
            // Those of a table are in its text; a paragraph is one when they are above nothing
            let notes = match b.kind.as_str() {
                "para" | "table" if b.above.is_empty() => &mut b.text,
                _ => &mut b.above,
            };
            if let Some(text) = without_break(notes) {
                *notes = text;
                self.mark(Mark::Break);
            }
        }
        if let Some((keys, col)) = &self.place {
            b.region = self.region;
            b.keys.clone_from(keys);
            b.col = *col;
        }
    }
}

/// Where `marks` lead from `from`: whether the region that was open is closed, and the new place. None when one of them
/// means nothing there
fn follow(marks: &str, from: &Place) -> Option<(bool, Place)> {
    let mut reader = Reader {
        open: from.iter().map(|_| true).collect(),
    };
    let (mut closed, mut opened, mut at) = (false, false, from.clone());
    for l in marks.lines().filter(|l| !l.trim().is_empty()) {
        at = match (reader.read(l)?, at) {
            (Mark::Begin(keys), _) => {
                opened = true;
                Some((keys, 0))
            }
            (Mark::Break, at) => at.map(|(keys, col)| {
                let col = next_column(&keys, col);
                (keys, col)
            }),
            (Mark::End, _) => {
                closed |= !opened;
                None
            }
        };
    }
    Some((closed, at))
}

fn place(b: &Block) -> Place {
    (b.region > 0).then(|| (b.keys.clone(), b.col.min(columns(&b.keys) - 1)))
}

/// The marks to write between `prev` and `b`; `own`: the source of `b` holds a break of its own
pub fn between(prev: Option<&Block>, b: &Block, own: bool) -> Option<String> {
    let from = prev.and_then(place);
    let to = place(b);
    let same = from.is_some() && prev.is_some_and(|p| p.region == b.region);
    if let Some((closed, mut at)) = follow(&b.pre, &from) {
        if own && let Some((keys, col)) = &mut at {
            *col = next_column(keys, *col);
        }
        if at == to && closed == (from.is_some() && !same) {
            return Some(b.pre.clone());
        }
    }
    if own {
        return None;
    }
    let mut out = String::new();
    let mut col = from.as_ref().map_or(0, |f| f.1);
    if !same {
        if from.is_some() {
            out.push_str("<!-- fili: end -->\n\n");
        }
        if let Some((keys, _)) = &to {
            let _ = writeln!(out, "<!-- fili: begin {keys} -->");
        }
        col = 0;
    }
    if let Some((_, last)) = to {
        // One for each column: an empty one is passed by a second break
        out.push_str(&"<!-- fili: break=column -->\n".repeat(last.saturating_sub(col) as usize));
    }
    Some(out)
}

/// The marks after the last block; `tail`: those that were read there
pub fn after(last: Option<&Block>, tail: Option<&str>) -> String {
    let from = last.and_then(place);
    match tail {
        Some(t) if t.is_empty() || follow(t, &from).is_some_and(|f| f.0 == from.is_some()) => t.to_string(),
        _ if from.is_some() => "<!-- fili: end -->\n".into(),
        _ => String::new(),
    }
}

/// An empty paragraph that stands for a column without anything: not written
pub fn stands_empty(blocks: &[Block], k: usize) -> bool {
    let b = &blocks[k];
    let beside = |o: Option<&Block>| o.is_some_and(|o| o.region == b.region && o.col == b.col);
    b.region > 0
        && b.kind == "para"
        && b.text.trim().is_empty()
        && !beside(k.checked_sub(1).and_then(|p| blocks.get(p)))
        && !beside(blocks.get(k + 1))
}
