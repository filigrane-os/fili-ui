//! What the editor inserts and shows: web links, and a line that is only an embed (`![[…]]`, `![](…)`).
use serde::Serialize;

/// The address a piece of text is, when it is only that: `https://…`, `http://…`, or `www.…` (made `https://`).
pub fn web_address(text: &str) -> Option<String> {
    let t = text.trim();
    if t.is_empty() || t.chars().any(|c| c.is_whitespace() || c.is_control()) {
        return None;
    }
    let lower = t.to_ascii_lowercase();
    if let Some(rest) = lower
        .strip_prefix("https://")
        .or_else(|| lower.strip_prefix("http://"))
    {
        return (!rest.is_empty() && !rest.starts_with('/')).then(|| t.to_string());
    }
    (lower.starts_with("www.") && lower.len() > 4).then(|| format!("https://{t}"))
}

/// An address that stays whole between the parentheses of a link
fn escaped(address: &str) -> String {
    address
        .chars()
        .filter(|c| !c.is_control())
        .map(|c| match c {
            ' ' => "%20".to_string(),
            '(' => "%28".to_string(),
            ')' => "%29".to_string(),
            '<' => "%3C".to_string(),
            '>' => "%3E".to_string(),
            c => c.to_string(),
        })
        .collect()
}

/// A title that stays whole between the brackets of a link
fn title_of(title: &str) -> String {
    let t: String = title
        .chars()
        .map(|c| if c.is_control() { ' ' } else { c })
        .filter(|c| !matches!(c, '[' | ']'))
        .collect();
    t.trim().to_string()
}

/// `[title](address)`. An address without a scheme gets `https://` (`mailto:` when it is a mail address); without a
/// title, the address itself, scheme left out. Empty when there is no address.
pub fn link(title: &str, address: &str) -> String {
    let a = address.trim();
    if a.is_empty() {
        return String::new();
    }
    let scheme = a.split_once(':').is_some_and(|(s, rest)| {
        s.len() > 1
            && s.chars().next().is_some_and(|c| c.is_ascii_alphabetic())
            && s.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '+' | '-'))
            // "example.com:8080" is a host and its port
            && !rest.starts_with(|c: char| c.is_ascii_digit())
    });
    let full = if scheme {
        a.to_string()
    } else if a.contains('@') && !a.contains('/') {
        format!("mailto:{a}")
    } else {
        format!("https://{a}")
    };
    let mut title = title_of(title);
    if title.is_empty() {
        let bare = full
            .strip_prefix("https://")
            .or_else(|| full.strip_prefix("http://"))
            .or_else(|| full.strip_prefix("mailto:"))
            .unwrap_or(&full);
        title = title_of(bare.trim_end_matches('/'));
    }
    format!("[{title}]({})", escaped(&full))
}

/// A line that is only an embed
#[derive(Serialize, Debug, PartialEq)]
pub struct Embed {
    /// What is embedded, as written (percent signs of a Markdown address decoded)
    pub target: String,
    /// The name of the file, or the text of the link
    pub name: String,
    /// "image", "audio", "video", "pdf" or "file"
    pub kind: &'static str,
    /// `|300`, `|300x200`, `|x200`: the size asked for, 0 when none
    pub width: u32,
    pub height: u32,
    /// `#page=3`: the page of a PDF, 0 when none
    pub page: u32,
    /// On the web: nothing is fetched without a click
    pub web: bool,
}

pub fn kind_of(name: &str) -> &'static str {
    let ext = name
        .rsplit_once('.')
        .map(|(_, e)| e.to_ascii_lowercase())
        .unwrap_or_default();
    match ext.as_str() {
        "png" | "jpg" | "jpeg" | "gif" | "webp" | "bmp" | "svg" | "avif" => "image",
        "mp3" | "m4a" | "wav" | "ogg" | "oga" | "opus" | "flac" | "aac" => "audio",
        "mp4" | "m4v" | "mkv" | "webm" | "mov" | "ogv" | "avi" => "video",
        "pdf" => "pdf",
        _ => "file",
    }
}

fn percent_decoded(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        let hex = |c: u8| (c as char).to_digit(16);
        if b[i] == b'%' && i + 2 < b.len()
            && let (Some(h), Some(l)) = (hex(b[i + 1]), hex(b[i + 2])) {
                // Two hex digits: below 256
                #[allow(clippy::cast_possible_truncation)]
                out.push((h * 16 + l) as u8);
                i += 3;
                continue;
            }
        out.push(b[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// "300", "300x200" or "x200": width and height, 0 for the one not said
fn size_of(s: &str) -> Option<(u32, u32)> {
    let number = |n: &str| n.trim().parse::<u32>().ok();
    match s.split_once('x') {
        Some((w, h)) if w.trim().is_empty() => Some((0, number(h)?)),
        Some((w, h)) => Some((number(w)?, number(h)?)),
        None => Some((number(s)?, 0)),
    }
}

/// A block with the Fili Layout annotation placing it: `<!-- fili: float=right width=40% -->` on the line above
#[derive(Serialize, Debug, PartialEq)]
pub struct Placed {
    /// "left", "right", or empty: the following blocks do not run beside it
    pub side: String,
    /// `width=40%`: share of the column, 0 when none
    pub width: u32,
    /// The block without its annotation
    pub body: String,
}

/// The keys of the annotation above a line, and that line
fn split_annotation(text: &str) -> Option<(Vec<&str>, &str)> {
    let (first, body) = text.split_once('\n')?;
    let keys = first
        .trim()
        .strip_prefix("<!-- fili:")?
        .strip_suffix("-->")?;
    let keys: Vec<&str> = keys.split_whitespace().collect();
    let region = matches!(keys.first(), Some(&("begin" | "end")));
    (!region && !body.contains('\n')).then_some((keys, body))
}

pub fn placed(text: &str) -> Placed {
    let (keys, body) = split_annotation(text).unwrap_or((Vec::new(), text));
    let value = |name: &str| {
        keys.iter()
            .filter_map(|k| k.split_once('='))
            .find(|(k, _)| *k == name)
            .map(|(_, v)| v)
    };
    Placed {
        side: value("float")
            .filter(|v| *v == "left" || *v == "right")
            .unwrap_or_default()
            .to_string(),
        width: value("width")
            .and_then(|v| v.strip_suffix('%'))
            .and_then(|v| v.parse().ok())
            .unwrap_or(0),
        body: body.to_string(),
    }
}

/// The block placed on a side ("left", "right"; anything else: not floating), `width` percent of the column (0: kept,
/// 40 when it had none). The other keys of the annotation stay.
pub fn floated(text: &str, side: &str, width: u32) -> String {
    let (keys, body) = split_annotation(text).unwrap_or((Vec::new(), text));
    let floats = side == "left" || side == "right";
    let before = placed(text).width;
    let mut out: Vec<String> = keys
        .iter()
        .filter(|k| !k.starts_with("float=") && !k.starts_with("width="))
        .map(std::string::ToString::to_string)
        .collect();
    if floats {
        let width = match (width, before) {
            (0, 0) => 40,
            (0, w) | (w, _) => w,
        };
        out.splice(0..0, [format!("float={side}"), format!("width={width}%")]);
    }
    if out.is_empty() {
        return body.to_string();
    }
    format!("<!-- fili: {} -->\n{body}", out.join(" "))
}

/// The embed `line` with another size (0, 0: none). Lines that are not an embed come back as they are
pub fn resized(line: &str, width: u32, height: u32) -> String {
    if let Some((_, body)) = split_annotation(line) {
        let above = &line[..line.len() - body.len()];
        return format!("{above}{}", resized(body, width, height));
    }
    if embed(line).is_none() {
        return line.to_string();
    }
    let size = match (width, height) {
        (0, 0) => String::new(),
        (w, 0) => format!("|{w}"),
        (0, h) => format!("|x{h}"),
        (w, h) => format!("|{w}x{h}"),
    };
    let line = line.trim();
    if let Some(inside) = line.strip_prefix("![[").and_then(|l| l.strip_suffix("]]")) {
        let target = inside.split_once('|').map_or(inside, |(t, _)| t);
        return format!("![[{target}{size}]]");
    }
    let Some((label, rest)) = line.strip_prefix("![").and_then(|l| l.split_once("](")) else {
        return line.to_string();
    };
    let label = match label.rsplit_once('|') {
        Some((l, s)) if size_of(s).is_some() => l,
        _ => label,
    };
    format!("![{label}{size}]({rest}")
}

/// A line that is only a link to a person, an event or a conversation: drawn as a card
#[derive(Serialize, Debug, PartialEq)]
pub struct Card {
    pub label: String,
    pub target: String,
}

pub fn card(line: &str) -> Option<Card> {
    let rest = line.trim().strip_prefix('[')?.strip_suffix(')')?;
    let (label, target) = rest.split_once("](")?;
    let known = ["agenda:", "conversation:", "mailto:", "tel:"]
        .iter()
        .any(|s| target.starts_with(s));
    if !known || label.contains(['[', ']']) || target.contains(['(', ')', ' ']) {
        return None;
    }
    Some(Card {
        label: label.to_string(),
        target: target.to_string(),
    })
}

/// The embed a line is, or `None`: `![[file#page=3|300]]` (a note embedded in a note is not one: it has no extension),
/// `![text|300](address "title")`.
pub fn embed(line: &str) -> Option<Embed> {
    let line = line.trim();
    if line.contains('\n') {
        return None;
    }
    let (target, label, size, wiki) =
        if let Some(inside) = line.strip_prefix("![[").and_then(|l| l.strip_suffix("]]")) {
            if inside.contains("[[") || inside.contains("]]") {
                return None;
            }
            let (target, size) = inside.split_once('|').unwrap_or((inside, ""));
            (
                target.trim().to_string(),
                String::new(),
                size_of(size),
                true,
            )
        } else {
            let rest = line.strip_prefix("![")?.strip_suffix(')')?;
            let (label, address) = rest.split_once("](")?;
            if label.contains(']') || address.contains(['(', ')']) {
                return None;
            }
            let address = address.trim();
            let address = match address.strip_prefix('<') {
                Some(a) => a.split_once('>')?.0,
                None => address.split_once(" \"").map_or(address, |(a, _)| a),
            };
            let (label, size) = match label.rsplit_once('|') {
                Some((l, s)) if size_of(s).is_some() => (l, size_of(s)),
                _ => (label, None),
            };
            (address.to_string(), label.to_string(), size, false)
        };
    let web = web_address(&target).is_some();
    let (path, fragment) = if web {
        (target.as_str(), "")
    } else {
        target.split_once('#').unwrap_or((&target, ""))
    };
    let path = if wiki || web {
        path.to_string()
    } else {
        percent_decoded(path)
    };
    let file = path
        .split(['?'])
        .next()
        .unwrap_or("")
        .trim_end_matches('/')
        .rsplit('/')
        .next()
        .unwrap_or("")
        .to_string();
    // A note or a heading embedded stays text
    let ext = file.rsplit_once('.').map(|(_, e)| e.to_ascii_lowercase());
    if !web && matches!(ext.as_deref(), None | Some("md")) {
        return None;
    }
    let page = fragment
        .strip_prefix("page=")
        .and_then(|p| p.split('&').next()?.parse().ok())
        .unwrap_or(0);
    // A picture on the web often has no extension: it was embedded as one
    let kind = match kind_of(&file) {
        "file" if web => "image",
        k => k,
    };
    Some(Embed {
        name: if label.is_empty() { file } else { label },
        target: path,
        kind,
        width: size.map_or(0, |s| s.0),
        height: size.map_or(0, |s| s.1),
        page,
        web,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_block_floats_and_keeps_its_other_keys() {
        let line = "![[a.png|300]]";
        let right = floated(line, "right", 0);
        assert_eq!(
            right,
            "<!-- fili: float=right width=40% -->\n![[a.png|300]]"
        );
        let p = placed(&right);
        assert_eq!(
            (p.side.as_str(), p.width, p.body.as_str()),
            ("right", 40, line)
        );
        assert_eq!(
            floated(&right, "left", 25),
            "<!-- fili: float=left width=25% -->\n![[a.png|300]]"
        );
        assert_eq!(floated(&right, "none", 0), line);
        assert_eq!(
            floated("<!-- fili: radius=s -->\n![[a.png]]", "none", 0),
            "<!-- fili: radius=s -->\n![[a.png]]"
        );
        assert_eq!(
            resized(&right, 200, 0),
            "<!-- fili: float=right width=40% -->\n![[a.png|200]]"
        );
        assert_eq!(placed("<!-- fili: begin columns=2 -->\ntext").side, "");
    }

    #[test]
    fn an_address_alone_is_recognised() {
        assert_eq!(
            web_address(" https://example.com/a?b=1 \n").as_deref(),
            Some("https://example.com/a?b=1")
        );
        assert_eq!(
            web_address("www.example.com").as_deref(),
            Some("https://www.example.com")
        );
        for no in [
            "",
            "example",
            "https://",
            "see https://example.com",
            "file:///etc",
            "www.",
        ] {
            assert_eq!(web_address(no), None, "{no}");
        }
    }

    #[test]
    fn a_link_stays_whole() {
        assert_eq!(
            link("Wiki [en]", "https://e.org/A_(b) c"),
            "[Wiki en](https://e.org/A_%28b%29%20c)"
        );
        assert_eq!(
            link("", "example.com/docs/"),
            "[example.com/docs](https://example.com/docs/)"
        );
        assert_eq!(
            link("", "example.com:8080"),
            "[example.com:8080](https://example.com:8080)"
        );
        assert_eq!(
            link("Anna", "anna@example.com"),
            "[Anna](mailto:anna@example.com)"
        );
        assert_eq!(link("Call", "tel:+33123"), "[Call](tel:+33123)");
        assert_eq!(link("x", "  "), "");
    }

    #[test]
    fn a_line_that_is_an_embed() {
        let e = embed("![[shot 1.png|300]]").unwrap();
        assert_eq!(
            (e.target.as_str(), e.kind, e.width, e.web),
            ("shot 1.png", "image", 300, false)
        );
        let e = embed("![[docs/plan.pdf#page=3]]").unwrap();
        assert_eq!(
            (e.target.as_str(), e.name.as_str(), e.kind, e.page),
            ("docs/plan.pdf", "plan.pdf", "pdf", 3)
        );
        let e = embed("![A cat|120](pics/my%20cat.JPG \"t\")").unwrap();
        assert_eq!(
            (e.target.as_str(), e.name.as_str(), e.kind, e.width),
            ("pics/my cat.JPG", "A cat", "image", 120)
        );
        assert_eq!(embed("![[memo.m4a]]").unwrap().kind, "audio");
        assert_eq!(embed("![[clip.mp4]]").unwrap().kind, "video");
        assert_eq!(embed("![[data.csv]]").unwrap().kind, "file");
        let e = embed("![](https://e.org/i)").unwrap();
        assert!(e.web && e.kind == "image");
        for no in [
            "![[Other note]]",
            "![[Other note#Part]]",
            "![[a.md]]",
            "see ![[a.png]]",
            "![[a.png]] and ![[b.png]]",
            "![[a.png]]\nmore",
            "[[a.png]]",
        ] {
            assert_eq!(embed(no), None, "{no}");
        }
    }

    #[test]
    fn sizes() {
        let size = |l: &str| embed(l).map(|e| (e.width, e.height));
        assert_eq!(size("![[a.png|300x200]]"), Some((300, 200)));
        assert_eq!(size("![[a.mp4|x200]]"), Some((0, 200)));
        assert_eq!(size("![pic|40x30](a.png)"), Some((40, 30)));
        assert_eq!(resized("![[a.png|300]]", 120, 0), "![[a.png|120]]");
        assert_eq!(
            resized("![[a.pdf#page=2]]", 300, 400),
            "![[a.pdf#page=2|300x400]]"
        );
        assert_eq!(resized("![pic|40](a%20b.png)", 0, 0), "![pic](a%20b.png)");
        assert_eq!(resized("![a|b](c.png)", 9, 0), "![a|b|9](c.png)");
        assert_eq!(resized("words", 9, 0), "words");
    }

    #[test]
    fn cards() {
        assert_eq!(
            card("[Review, 2026-12-09](agenda:2026-12-09#a)")
                .unwrap()
                .target,
            "agenda:2026-12-09#a"
        );
        assert_eq!(
            card(" [@Ann](mailto:ann@example.org) ").unwrap().label,
            "@Ann"
        );
        assert!(card("see [@Ann](mailto:ann@example.org)").is_none());
        assert!(card("[a](https://example.org)").is_none());
        assert!(card("[a](tel:1) [b](tel:2)").is_none());
    }
}
