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
    /// `|300`: the width asked for, 0 when none
    pub width: u32,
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
        if b[i] == b'%' && i + 2 < b.len() {
            if let (Some(h), Some(l)) = (hex(b[i + 1]), hex(b[i + 2])) {
                out.push((h * 16 + l) as u8);
                i += 3;
                continue;
            }
        }
        out.push(b[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// "300" or "300x200": the width
fn width_of(s: &str) -> Option<u32> {
    let w = s.split_once('x').map_or(s, |(w, _)| w);
    w.trim().parse().ok()
}

/// The embed a line is, or `None`: `![[file#page=3|300]]` (a note embedded in a note is not one: it has no extension),
/// `![text|300](address "title")`.
pub fn embed(line: &str) -> Option<Embed> {
    let line = line.trim();
    if line.contains('\n') {
        return None;
    }
    let (target, label, width, wiki) =
        if let Some(inside) = line.strip_prefix("![[").and_then(|l| l.strip_suffix("]]")) {
            if inside.contains("[[") || inside.contains("]]") {
                return None;
            }
            let (target, size) = inside.split_once('|').unwrap_or((inside, ""));
            (
                target.trim().to_string(),
                String::new(),
                width_of(size),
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
                Some((l, s)) if width_of(s).is_some() => (l, width_of(s)),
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
        width: width.unwrap_or(0),
        page,
        web,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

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
}
