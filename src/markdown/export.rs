//! Markdown to what leaves the machine: HTML with its styles in the tags (a mail), and clean Markdown as the plain text
//! version. What belongs to the user's notes never goes out: front matter, `%% comments %%`, HTML comments, local paths,
//! the address behind a mention. Local images become attachments (`cid:`), which the host must show before sending.
use super::frames;
use super::regions::{self, Mark, Reader};
use super::spans::{self, Look, Target};
use comrak::nodes::{AstNode, NodeValue};
use comrak::{Arena, Options, format_commonmark, format_html, parse_document};
use serde::Serialize;
use std::fmt::Write as _;
use std::path::{Path, PathBuf};

#[derive(Debug, Default, Serialize)]
pub struct Export {
    /// A fragment (one `div`), safe to put in the body of a message
    pub html: String,
    /// The same content as Markdown, for the `text/plain` part
    pub text: String,
    /// The local images the HTML refers to
    pub attachments: Vec<Attachment>,
}

#[derive(Debug, PartialEq, Serialize)]
pub struct Attachment {
    /// The `Content-ID`, without angle brackets
    pub cid: String,
    pub path: PathBuf,
}

/// `base`: the folder relative image paths start from; without it they are left out.
pub fn export(markdown: &str, base: Option<&Path>) -> Export {
    exported(markdown, base, None)
}

/// A message being written: only the pictures of `folder` (its own) go out with it. One named elsewhere on this computer,
/// by a pasted text for instance, is left out.
pub fn export_inside(markdown: &str, folder: &Path) -> Export {
    // A folder that is not there holds nothing
    let inside = std::fs::canonicalize(folder).unwrap_or_else(|_| folder.to_path_buf());
    exported(markdown, Some(folder), Some(&inside))
}

fn exported(markdown: &str, base: Option<&Path>, inside: Option<&Path>) -> Export {
    let source = spans::guarded(&obsidian(markdown));
    // The style sheets are notes beside this one
    let look = spans::look_of(markdown, &|link| {
        std::fs::read_to_string(base?.join(format!("{link}.md"))).ok()
    });
    let options = options();
    let mut attachments = Vec::new();

    let arena = Arena::new();
    let root = parse_document(&arena, &source, &options);
    let bounds = columns(root);
    let framed = frames_of(root, &look);
    clean(
        root,
        &|url| local_image(url, base).filter(|p| inside.is_none_or(|dir| p.starts_with(dir))),
        &mut attachments,
    );
    let coloured = spans::undress(root, &look, Target::Web);
    let mut text = String::new();
    // Writing to a String does not fail
    let _ = format_commonmark(root, &options, &mut text);
    let text = unescape(&text).replace(spans::GUARD, "");
    spans::wrap(&arena, coloured);
    for (before, place) in bounds {
        let raw = arena.alloc(AstNode::from(NodeValue::Raw(place)));
        match before {
            Some(node) => node.insert_before(raw),
            None => root.append(raw),
        }
    }
    // After the bounds of the columns: each mark is right before the tag of its block
    for (node, mark) in framed {
        node.insert_before(arena.alloc(AstNode::from(NodeValue::Raw(mark))));
    }
    let mut html = String::new();
    let _ = format_html(root, &options, &mut html);

    Export {
        html: side_by_side(&dressed(&styled(&html.replace(spans::GUARD, "")))),
        text,
        attachments,
    }
}

/// What stands in the HTML for the look of the next block, up to `-->`: "<!--look:CSS-->", with a "!" for a picture that
/// fills its share of the width
const LOOK: &str = "<!--look:";

/// The blocks under annotations, each with its mark. Above a list: all of it, or the item when the list goes on there
fn frames_of<'a>(root: &'a AstNode<'a>, look: &Look) -> Vec<(&'a AstNode<'a>, String)> {
    let mut out = Vec::new();
    for node in root.descendants() {
        if notes(node).is_some() || matches!(node.data.borrow().value, NodeValue::FrontMatter(_)) {
            continue;
        }
        let mut lines = Vec::new();
        let mut before = node.previous_sibling();
        while let Some((n, html)) = before.and_then(|n| Some((n, notes(n)?))) {
            lines.insert(0, html);
            before = n.previous_sibling();
        }
        if lines.is_empty() {
            continue;
        }
        let above = lines.join("\n");
        let table = matches!(node.data.borrow().value, NodeValue::Table(_));
        let f = frames::frame(&above, table, look);
        let mut css = frames::css(&above, table, look);
        if css.is_empty() {
            continue;
        }
        let goes_on = before.is_some_and(|b| match (&b.data.borrow().value, &node.data.borrow().value) {
            (NodeValue::List(a), NodeValue::List(b)) => a.list_type == b.list_type && a.bullet_char == b.bullet_char && a.delimiter == b.delimiter,
            _ => false,
        });
        let target = node.first_child().filter(|_| goes_on).unwrap_or(node);
        let mut inside = node.children();
        let picture = matches!((inside.next(), inside.next()), (Some(i), None) if matches!(i.data.borrow().value, NodeValue::Image(_)));
        // The markers of a list are in its padding
        if target.same_node(node)
            && matches!(node.data.borrow().value, NodeValue::List(_))
            && let Some(at) = css.find("padding-left:")
        {
            let end = at + css[at..].find(';').unwrap_or(0);
            css.replace_range(at..end, &format!("padding-left:{}em", f.padding[3].unwrap_or(frames::PADDING) + 2.0));
        }
        let fills = picture && (f.share > 0 || !f.side.is_empty());
        out.push((target, format!("{LOOK}{}{css}-->", if fills { "!" } else { "" })));
    }
    out
}

/// The annotations a node is, None for anything else
fn notes(node: &AstNode) -> Option<String> {
    match &node.data.borrow().value {
        NodeValue::HtmlBlock(h) => {
            let mut lines = h.literal.lines().map(str::trim).filter(|l| !l.is_empty()).peekable();
            lines.peek()?;
            lines.all(regions::annotation).then(|| h.literal.trim().to_string())
        }
        _ => None,
    }
}

/// Puts the look of each block in the `style` of its tag, after what it has there (the last one wins)
fn dressed(html: &str) -> String {
    let mut out = String::with_capacity(html.len());
    let mut rest = html;
    while let Some((before, after)) = rest.split_once(LOOK) {
        out.push_str(before);
        let Some((css, body)) = after.split_once("-->") else {
            break;
        };
        let (fills, css) = css.strip_prefix('!').map_or((false, css), |c| (true, c));
        let Some(end) = body.find('>') else {
            rest = body;
            continue;
        };
        let (tag, body) = body.split_at(end);
        match tag.split_once("style=\"") {
            Some((name, attributes)) => {
                let (own, others) = attributes.split_once('"').unwrap_or((attributes, ""));
                let _ = write!(out, "{name}style=\"{own};{css}\"{others}");
            }
            None => _ = write!(out, "{tag} style=\"{css}\""),
        }
        rest = body;
        if let Some(i) = rest.find("max-width:100%").filter(|_| fills) {
            let _ = write!(out, "{}width:100%", &rest[..i]);
            rest = &rest[i + "max-width:100%".len()..];
        }
    }
    out.push_str(rest);
    out
}

/// What stands in the HTML for the bounds of the columns until it is styled (a comment typed in a note is escaped there)
const COLUMNS: [&str; 3] = ["<!--columns:begin-->", "<!--columns:next-->", "<!--columns:end-->"];

/// The bounds of the columns, each with the block it comes before (None: the end). An empty column gets its own too
fn columns<'a>(root: &'a AstNode<'a>) -> Vec<(Option<&'a AstNode<'a>>, String)> {
    let mut reader = Reader::default();
    let mut out: Vec<(Option<&'a AstNode<'a>>, String)> = Vec::new();
    // Columns asked for, and the one being filled
    let (mut most, mut at) = (0, 0);
    let mut waiting = String::new();
    for node in root.children() {
        let html = match &node.data.borrow().value {
            NodeValue::HtmlBlock(h) => Some(h.literal.trim().to_string()),
            _ => None,
        };
        let Some(html) = html else {
            if !waiting.is_empty() {
                out.push((Some(node), std::mem::take(&mut waiting)));
            }
            continue;
        };
        let Some(mark) = reader.read(&html) else {
            continue;
        };
        match mark {
            Mark::Begin(keys) => {
                (most, at) = (regions::columns(&keys), 1);
                waiting.push_str(COLUMNS[0]);
            }
            Mark::Break if at < most => {
                at += 1;
                waiting.push_str(COLUMNS[1]);
            }
            Mark::Break => {}
            Mark::End => {
                waiting.push_str(&COLUMNS[1].repeat((most - at) as usize));
                waiting.push_str(COLUMNS[2]);
            }
        }
    }
    if reader.inside() {
        waiting.push_str(&COLUMNS[1].repeat((most - at) as usize));
        waiting.push_str(COLUMNS[2]);
    }
    if !waiting.is_empty() {
        out.push((None, waiting));
    }
    out
}

/// The columns as a table of one row: what every mail reader and the printing engine place side by side
fn side_by_side(html: &str) -> String {
    let mut out = String::with_capacity(html.len());
    let mut rest = html;
    while let Some(a) = rest.find(COLUMNS[0]) {
        let body = &rest[a + COLUMNS[0].len()..];
        let Some(end) = body.find(COLUMNS[2]) else {
            break;
        };
        let cells: Vec<&str> = body[..end].split(COLUMNS[1]).collect();
        let width = 100 / cells.len();
        out.push_str(&rest[..a]);
        out.push_str("<table class=\"fili-columns\" style=\"border-collapse:collapse;width:100%;margin:0\"><tr>\n");
        for (k, cell) in cells.iter().enumerate() {
            let gap = if k + 1 < cells.len() { 24 } else { 0 };
            // Writing to a String does not fail
            let _ = writeln!(
                out,
                "<td style=\"border:none;vertical-align:top;width:{width}%;padding:0 {gap}px 0 0\">{cell}</td>"
            );
        }
        out.push_str("</tr></table>\n");
        rest = &body[end + COLUMNS[2].len()..];
    }
    out.push_str(rest);
    out
}

/// A note as a page to print ([`crate::print::page`]): `title` on top (when given), the same clean content as [`export`]
/// (nothing private), local pictures embedded, the print stylesheet in place of the mail styles' font and size.
pub fn print_page(markdown: &str, base: Option<&Path>, title: &str) -> String {
    let e = export(markdown, base);
    let mut html = e.html.replacen(
        "<div style=\"font-family:sans-serif;font-size:14px;line-height:1.5\">",
        "<div class=\"fili-note\">",
        1,
    );
    for a in &e.attachments {
        let src = crate::print::data_uri(&a.path).unwrap_or_default();
        html = html.replace(&format!("\"cid:{}\"", a.cid), &format!("\"{src}\""));
    }
    let heading = if title.is_empty() {
        String::new()
    } else {
        format!("<h1>{}</h1>\n", crate::print::escape(title))
    };
    crate::print::page(title, &format!("{heading}{html}"), "")
}

fn options() -> Options<'static> {
    let mut o = Options::default();
    o.extension.strikethrough = true;
    o.extension.table = true;
    o.extension.tasklist = true;
    o.extension.autolink = true;
    o.extension.highlight = true;
    o.extension.footnotes = true;
    o.extension.wikilinks_title_after_pipe = true;
    o.extension.front_matter_delimiter = Some("---".into());
    // Raw HTML is shown as the text it is, never run
    o.render.escape = true;
    // A line break typed is a line break received
    o.render.hardbreaks = true;
    // Code stays between fences, where `unescape` knows it
    o.render.prefer_fenced = true;
    o
}

const IMAGES: [&str; 5] = ["png", "jpg", "jpeg", "gif", "webp"];

fn is_image(name: &str) -> bool {
    Path::new(name)
        .extension()
        .and_then(|e| e.to_str())
        .is_some_and(|e| IMAGES.contains(&e.to_ascii_lowercase().as_str()))
}

/// The Markdown writer puts a backslash before most punctuation. The plain version is read by people: they go, outside
/// code.
fn unescape(markdown: &str) -> String {
    let mut out = String::new();
    let mut fence: Option<String> = None;
    for line in markdown.split_inclusive('\n') {
        let inner = line.trim_start_matches(['>', ' ', '\t']);
        if let Some(f) = &fence {
            if inner.starts_with(f.as_str()) {
                fence = None;
            }
            out.push_str(line);
            continue;
        }
        if inner.starts_with("```") || inner.starts_with("~~~") {
            let mark = inner.chars().next().unwrap_or('`');
            fence = Some(inner.chars().take_while(|c| *c == mark).collect());
            out.push_str(line);
            continue;
        }
        let mut code = false;
        let mut chars = line.chars().peekable();
        while let Some(c) = chars.next() {
            if c == '`' {
                code = !code;
            }
            // The mark of a line that goes on with the next one
            if c == '\\' && !code && chars.peek() == Some(&'\n') {
                continue;
            }
            if c == '\\' && !code
                && let Some(next) = chars.next_if(char::is_ascii_punctuation) {
                    out.push(next);
                    continue;
                }
            out.push(c);
        }
    }
    out
}

/// What only Obsidian reads, rewritten as ordinary Markdown, outside code: comments removed, embeds as images, the
/// header of a callout as a bold title.
fn obsidian(markdown: &str) -> String {
    let mut out = String::new();
    let mut fence: Option<String> = None;
    let mut comment = false;
    let mut rest = markdown;
    while !rest.is_empty() {
        let end = rest.find('\n').map_or(rest.len(), |i| i + 1);
        let (line, after) = rest.split_at(end);
        let inner = line.trim_start_matches(['>', ' ', '\t']);
        if let Some(f) = &fence {
            if inner.starts_with(f.as_str()) {
                fence = None;
            }
            out.push_str(line);
        } else if !comment && (inner.starts_with("```") || inner.starts_with("~~~")) {
            let mark = inner.chars().next().unwrap_or('`');
            fence = Some(inner.chars().take_while(|c| *c == mark).collect());
            out.push_str(line);
        } else if let Some(title) = (!comment).then(|| callout(line)).flatten() {
            out.push_str(&title);
        } else {
            // Code spans are the odd pieces between backticks: left as they are
            let mut at = line;
            while !at.is_empty() {
                if comment {
                    match at.find("%%") {
                        Some(i) => {
                            at = &at[i + 2..];
                            comment = false;
                        }
                        None => {
                            // The line breaks of a comment go with it, but for the last
                            at = "";
                        }
                    }
                    continue;
                }
                let tick = at.find('`');
                let mark = at.find("%%");
                match (tick, mark) {
                    (Some(t), m) if m.is_none_or(|m| t < m) => {
                        let close = at[t + 1..].find('`').map_or(at.len(), |c| t + 2 + c);
                        out.push_str(&embeds(&at[..t]));
                        out.push_str(&at[t..close]);
                        at = &at[close..];
                    }
                    // Only a comment that closes: a lone "%%" is text, nothing is lost after it
                    (_, Some(m)) if at[m + 2..].contains("%%") || after.contains("%%") => {
                        out.push_str(&embeds(&at[..m]));
                        at = &at[m + 2..];
                        comment = true;
                    }
                    _ => {
                        out.push_str(&embeds(at));
                        at = "";
                    }
                }
            }
            if !comment && line.ends_with('\n') && !out.ends_with('\n') {
                out.push('\n');
            }
        }
        rest = after;
    }
    out
}

/// "> [!note] Title" → "> **Title**" and an empty quoted line
fn callout(line: &str) -> Option<String> {
    let body = line.trim_start_matches(['>', ' ', '\t']);
    let prefix = &line[..line.len() - body.len()];
    if !prefix.contains('>') {
        return None;
    }
    let (kind, title) = body.trim_end().strip_prefix("[!")?.split_once(']')?;
    let title = title.trim_start_matches(['+', '-']).trim();
    let title = if title.is_empty() {
        let mut c = kind.chars();
        c.next()
            .map(|f| f.to_uppercase().chain(c).collect::<String>())
            .unwrap_or_default()
    } else {
        title.to_string()
    };
    let prefix = prefix.trim_end();
    Some(format!("{prefix} **{title}**\n{prefix}\n"))
}

/// "![[photo.png|300]]" → "![photo.png](<photo.png>)"; an embedded note is only its name
fn embeds(text: &str) -> String {
    let mut out = String::new();
    let mut rest = text;
    while let Some(i) = rest.find("![[") {
        let Some(n) = rest[i + 3..].find("]]") else {
            break;
        };
        let name = rest[i + 3..i + 3 + n].split('|').next().unwrap_or("");
        out.push_str(&rest[..i]);
        if is_image(name) {
            let _ = write!(out, "![{name}](<{name}>)");
        } else {
            out.push_str(name);
        }
        rest = &rest[i + 3 + n + 2..];
    }
    out.push_str(rest);
    out
}

/// The scheme of a link, lowercase; none for a path
fn scheme(url: &str) -> Option<String> {
    let (s, _) = url.split_once(':')?;
    (s.len() > 1
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || "+-.".contains(c)))
    .then(|| s.to_ascii_lowercase())
}

// b, i, j, h, l: bytes, positions and the two hex digits
#[allow(clippy::many_single_char_names)]
fn percent_decode(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        let hex = |j: usize| b.get(j).and_then(|c| (*c as char).to_digit(16));
        match (b[i], hex(i + 1), hex(i + 2)) {
            (b'%', Some(h), Some(l)) => {
                // Two hex digits: below 256
                #[allow(clippy::cast_possible_truncation)]
                out.push((h * 16 + l) as u8);
                i += 3;
            }
            (c, ..) => {
                out.push(c);
                i += 1;
            }
        }
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// The image file a local address names, if it is one
fn local_image(url: &str, base: Option<&Path>) -> Option<PathBuf> {
    let path = match scheme(url) {
        Some(s) if s == "file" => url[5..].trim_start_matches("//").to_string(),
        Some(_) => return None,
        None => url.to_string(),
    };
    let path = PathBuf::from(percent_decode(&path));
    let path = if path.is_absolute() {
        path
    } else {
        base?.join(path)
    };
    // What the file is, not what a link to it is called
    let real = std::fs::canonicalize(&path).ok()?;
    (real.is_file() && is_image(real.to_str()?)).then_some(real)
}

fn plain<'a>(node: &'a AstNode<'a>) -> String {
    node.descendants()
        .filter_map(|n| match &n.data.borrow().value {
            NodeValue::Text(t) => Some(t.to_string()),
            NodeValue::Code(c) => Some(c.literal.clone()),
            _ => None,
        })
        .collect()
}

/// The node gives way to its content
fn unwrap<'a>(node: &'a AstNode<'a>) {
    while let Some(child) = node.first_child() {
        node.insert_before(child);
    }
    node.detach();
}

fn to_text<'a>(node: &'a AstNode<'a>, text: String) {
    while let Some(child) = node.first_child() {
        child.detach();
    }
    node.data.borrow_mut().value = NodeValue::Text(text.into());
}

/// A name that does not tell where the file is
fn shown_name(label: &str) -> String {
    if scheme(label).is_some_and(|s| s == "file")
        || label.starts_with('/')
        || label.starts_with("~/")
    {
        percent_decode(label.trim_end_matches('/').rsplit('/').next().unwrap_or(""))
    } else {
        label.to_string()
    }
}

enum Change {
    Keep,
    Drop,
    Unwrap,
    Text(String),
    Url(String),
}

fn clean<'a>(root: &'a AstNode<'a>, image: &dyn Fn(&str) -> Option<PathBuf>, attachments: &mut Vec<Attachment>) {
    let nodes: Vec<_> = root.descendants().collect();
    for node in nodes {
        let change = match &node.data.borrow().value {
            NodeValue::FrontMatter(_) => Change::Drop,
            NodeValue::HtmlBlock(h) if h.literal.trim_start().starts_with("<!--") => Change::Drop,
            // Those of coloured text go after: `spans::undress`
            NodeValue::HtmlInline(h) if h.starts_with("<!--") && !spans::any(h) => Change::Drop,
            NodeValue::WikiLink(w) => {
                if node.first_child().is_some() && plain(node) != w.url {
                    Change::Unwrap
                } else {
                    Change::Text(w.url.rsplit('/').next().unwrap_or("").to_string())
                }
            }
            NodeValue::Link(l) => {
                let label = plain(node);
                match scheme(&l.url).as_deref() {
                    // A mention is a name: the address of that person is not the recipient's business
                    Some("mailto" | "tel") if label.starts_with('@') => Change::Unwrap,
                    Some("http" | "https" | "mailto" | "tel") => Change::Keep,
                    _ if shown_name(&label) != label => Change::Text(shown_name(&label)),
                    _ => Change::Unwrap,
                }
            }
            NodeValue::Image(l) => match scheme(&l.url).as_deref() {
                Some("http" | "https") => Change::Keep,
                _ => match image(&l.url) {
                    Some(path) => {
                        let cid = if let Some(a) = attachments.iter().find(|a| a.path == path) { a.cid.clone() } else {
                            let cid = format!("image{}@filigrane", attachments.len() + 1);
                            attachments.push(Attachment {
                                cid: cid.clone(),
                                path,
                            });
                            cid
                        };
                        Change::Url(format!("cid:{cid}"))
                    }
                    None => Change::Text(shown_name(&plain(node))),
                },
            },
            _ => Change::Keep,
        };
        match change {
            Change::Keep => {}
            Change::Drop => node.detach(),
            Change::Unwrap => unwrap(node),
            Change::Text(t) => to_text(node, t),
            Change::Url(url) => {
                // The title of an image may be its path too
                if let NodeValue::Image(l) = &mut node.data.borrow_mut().value {
                    l.url = url;
                    l.title.clear();
                }
                let alt = shown_name(&plain(node));
                if let Some(child) = node.first_child() {
                    to_text(child, alt);
                }
            }
        }
    }
}

/// Mail readers drop style sheets: each tag carries its own. Only comrak's tags are there (text is escaped).
fn styled(html: &str) -> String {
    const CODE: &str = "font-family:monospace;background:#f2f2f4;border-radius:4px";
    let quote = "margin:0 0 1em 0;padding:0 0 0 12px;border-left:3px solid #c8c8cc;color:#555";
    let cell = "border:1px solid #c8c8cc;padding:4px 8px";
    let body = html
        .replace(
            "<input type=\"checkbox\" checked=\"\" disabled=\"\" /> ",
            "☑ ",
        )
        .replace("<input type=\"checkbox\" disabled=\"\" /> ", "☐ ")
        .replace(
            "<pre",
            &format!("<pre style=\"{CODE};padding:10px;white-space:pre-wrap\""),
        )
        .replace("<code", "<code style=\"font-family:monospace\"")
        .replace("<blockquote>", &format!("<blockquote style=\"{quote}\">"))
        .replace(
            "<table>",
            "<table style=\"border-collapse:collapse;margin:0 0 1em 0\">",
        )
        // The cells with attributes first: the other way round would style them twice
        .replace("<th ", &format!("<th style=\"{cell}\" "))
        .replace("<th>", &format!("<th style=\"{cell}\">"))
        .replace("<td ", &format!("<td style=\"{cell}\" "))
        .replace("<td>", &format!("<td style=\"{cell}\">"))
        .replace("<mark>", "<mark style=\"background:#fff2a8\">")
        .replace(
            "<hr />",
            "<hr style=\"border:none;border-top:1px solid #c8c8cc\" />",
        )
        .replace("<img ", "<img style=\"max-width:100%\" ");
    format!("<div style=\"font-family:sans-serif;font-size:14px;line-height:1.5\">\n{body}</div>\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn both(markdown: &str) -> (String, String) {
        let e = export(markdown, None);
        (e.html, e.text)
    }

    fn absent(markdown: &str, secrets: &[&str]) {
        let (html, text) = both(markdown);
        for s in secrets {
            assert!(
                !html.contains(s),
                "{s:?} in the HTML of {markdown:?}: {html}"
            );
            assert!(
                !text.contains(s),
                "{s:?} in the text of {markdown:?}: {text}"
            );
        }
    }

    #[test]
    fn colours_and_styles_go_out_readable_on_white() {
        let (html, text) = both(
            "---\nfili:\n  define:\n    late: { color: red, weight: bold }\n---\n\n<!--fili: .late-->a<!--/fili--> b\n\n- <!--fili: fill=yellow-->[[x|c]]<!--/fili-->\n",
        );
        assert!(html.contains("<p><span style=\"color:#c62828;font-weight:700;\">a</span> b</p>"), "{html}");
        assert!(html.contains("<span style=\"background-color:#fff4c2;\">c</span>"), "{html}");
        assert_eq!(text, "a b\n\n- c\n");
        absent("<!--fili: hidden words-->a<!--/fili-->\n", &["hidden", "fili"]);
        let (_, text) = both("```\n<!--fili: color=red-->\n```\n");
        assert_eq!(text, "```\n<!--fili: color=red-->\n```\n");
    }

    #[test]
    fn the_look_of_the_blocks_goes_in_their_tags() {
        let (html, text) = both(
            "<!-- fili: .boxed -->\n# T\n\n<!-- fili: text=center -->\n<!-- fili: x-mine=1 -->\n\npara\n\n<!-- fili: border=thin -->\n| a |\n| - |\n| b |\n\n<!-- fili: fill=yellow -->\n> q\n\n`<!--look:x-->`\n",
        );
        assert!(html.contains("<h1 style=\""), "{html}");
        assert!(html.contains("<p style=\"text-align:center;\">para</p>"), "{html}");
        assert!(html.contains("<table style=\"border-collapse:collapse;margin:0 0 1em 0;"), "{html}");
        let quote = html.split("<blockquote style=\"").nth(1).unwrap().split('"').next().unwrap();
        assert!(quote.contains("color:#555;") && quote.contains("background-color:"), "{html}");
        assert!(!html.contains("<!--") && !html.contains("x-mine"), "{html}");
        assert_eq!(text, "# T\n\npara\n\n| a |\n| --- |\n| b |\n\n> q\n\n`<!--look:x-->`\n");
        absent("<!-- fili: .nothing x-mine=secret -->\nbody\n", &["secret", "nothing"]);
    }

    #[test]
    fn the_look_of_a_list_is_that_of_the_list_or_of_an_item() {
        let (html, _) = both("<!-- fili: fill=red -->\n- a\n- b\n");
        assert!(html.contains("<ul style=\"") && !html.contains("<li style"), "{html}");
        assert!(html.contains("padding-left:2.5em;"), "{html}");
        let (html, _) = both("- a\n<!-- fili: fill=red -->\n- b\n- c\n");
        assert_eq!(html.matches("<li style=\"").count(), 1, "{html}");
        assert!(!html.contains("<ul style"), "{html}");
        // Another list, under the first
        let (html, _) = both("- a\n\n<!-- fili: fill=red -->\n1. b\n");
        assert!(html.contains("<ol style=\""), "{html}");
        // In columns, the mark stays with its block
        let (html, _) = both("<!-- fili: begin columns=2 -->\n<!-- fili: fill=red -->\na\n<!-- fili: break=column -->\nb\n<!-- fili: end -->\n");
        assert!(html.contains("<p style=\"") && html.find("<td").unwrap() < html.find("<p style").unwrap(), "{html}");
        assert_eq!(html.matches("<p style").count(), 1, "{html}");
    }

    #[test]
    fn columns_go_out_side_by_side() {
        let (html, text) = both(
            "a\n\n<!-- fili: begin columns=3 gap=l -->\nb\n\n<!-- fili: break=column -->\n- c\n<!-- fili: end -->\nd\n\n`<!--columns:begin-->`\n",
        );
        assert_eq!(html.matches("<td style=\"border:none").count(), 3, "{html}");
        assert!(html.find("fili-columns").unwrap() < html.find(">b</p>").unwrap());
        assert!(html.find("</tr></table>").unwrap() < html.find(">d</p>").unwrap(), "{html}");
        assert!(!html.contains("<!--"), "{html}");
        assert_eq!(text, "a\n\nb\n\n- c\n\nd\n\n`<!--columns:begin-->`\n");
        // Left open, it goes to the end
        let (html, _) = both("<!-- fili: begin columns=2 -->\nb\n");
        assert_eq!(html.matches("</td>").count(), 2, "{html}");
    }

    #[test]
    fn nothing_private_leaves() {
        absent("---\nsecret: hidden\n---\n\nbody\n", &["hidden", "secret"]);
        absent(
            "a %%hidden%% b\n\n%%\nhidden too\n%%\n\nc <!-- hidden -->\n",
            &["hidden"],
        );
        absent(
            "[report](file:///home/someone/a.pdf) [x](../private/b.md) <file:///home/someone/c%20d.pdf>\n\n\
             [r][ref] ![alt](file:///home/someone/no.png)\n\n[ref]: file:///home/someone/e\n[unused]: file:///home/someone/f\n",
            &["/home/", "private/", "file:"],
        );
        absent("with [@Ann](mailto:ann@example.org)", &["ann@example.org"]);
        let (html, text) = both("with [@Ann](mailto:ann@example.org) %% x %% and 50%% off, kept");
        assert!(
            html.contains("with @Ann") && html.contains("50%% off, kept"),
            "{html}"
        );
        assert!(text.contains("@Ann"), "{text}");
    }

    #[test]
    fn code_and_raw_html_are_only_text() {
        let (html, text) = both(
            "`%% kept %%`\n\n```\n%% kept %%\n![[x.png]]\n```\n\n<script>alert(1)</script>\n\n[j](javascript:alert(2))\n",
        );
        assert_eq!(html.matches("%% kept %%").count(), 2, "{html}");
        assert!(text.contains("![[x.png]]"), "{text}");
        assert!(
            !html.contains("<script") && !html.contains("javascript:"),
            "{html}"
        );
    }

    #[test]
    fn obsidian_syntax_reads_as_ordinary_text() {
        let (html, text) = both(
            "> [!warning] Careful\n> body\n\n[[Folder/Other note]] and [[Target|the label]]\n\n- [x] done\n- [ ] not\n\n==marked==\n",
        );
        assert!(
            html.contains("<strong>Careful</strong>") && !html.contains("[!"),
            "{html}"
        );
        assert!(html.contains("Other note and the label"), "{html}");
        assert!(html.contains("☑ done") && html.contains("☐ not"), "{html}");
        assert!(html.contains(">marked</mark>"), "{html}");
        // The plain version stays readable: no backslashes added
        assert!(
            text.contains("Other note and the label") && !text.contains('\\'),
            "{text}"
        );
        let (html, _) = both("> [!note]\n> body\n");
        assert!(html.contains("<strong>Note</strong>"), "{html}");
    }

    #[test]
    fn the_message_reads_as_typed() {
        let (html, text) = both("Yes ! C# snake_case [1] a -> b `\\!`\n\n| a |\n|:-:|\n| 1 |\n");
        assert!(
            text.starts_with("Yes ! C# snake_case [1] a -> b `\\!`\n"),
            "{text}"
        );
        for cell in html
            .split("<t")
            .filter(|c| c.starts_with("h ") || c.starts_with("d "))
        {
            assert_eq!(
                cell.split('>').next().unwrap().matches("style=").count(),
                1,
                "{html}"
            );
        }
    }

    #[test]
    fn a_note_prints_with_its_pictures_inside() {
        let dir = std::env::temp_dir().join(format!("fili-ui-print-note-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("p.png"), b"foo").unwrap();
        let page = print_page(
            "---\nsecret: 1\n---\nHello ![](p.png)\n\n- [x] done",
            Some(&dir),
            "My <note>",
        );
        std::fs::remove_dir_all(&dir).unwrap();
        assert!(page.contains("<h1>My &lt;note&gt;</h1>"));
        assert!(page.contains("data:image/png;base64,Zm9v"));
        assert!(!page.contains("cid:"));
        assert!(!page.contains("secret"));
        assert!(page.contains("☑ done"));
        assert!(page.contains("@page { size: A4"));
        assert!(!page.contains("font-size:14px"));
    }

    #[test]
    fn local_images_become_attachments() {
        let dir = std::env::temp_dir().join(format!("fili-export-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("a b.png"), b"x").unwrap();
        std::fs::write(dir.join("key.txt"), b"x").unwrap();
        std::os::unix::fs::symlink(dir.join("key.txt"), dir.join("trap.png")).unwrap();
        let md = "![[a b.png|300]] ![again](a%20b.png) ![no](trap.png) ![web](https://example.org/i.png)";
        let e = export(md, Some(&dir));
        assert_eq!(e.attachments.len(), 1, "{:?}", e.attachments);
        assert_eq!(
            e.html.matches("src=\"cid:image1@filigrane\"").count(),
            2,
            "{}",
            e.html
        );
        assert!(e.html.contains("https://example.org/i.png"), "{}", e.html);
        assert!(
            !e.html.contains("trap") && !e.html.contains(dir.to_str().unwrap()),
            "{}",
            e.html
        );
        // Without a folder to start from, a relative path names nothing
        assert!(export(md, None).attachments.is_empty());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn a_message_sends_only_its_own_pictures() {
        let top = std::env::temp_dir().join(format!("fili-inside-{}", std::process::id()));
        let own = top.join("draft");
        std::fs::create_dir_all(&own).unwrap();
        std::fs::write(own.join("a.png"), b"x").unwrap();
        std::fs::write(top.join("private.png"), b"x").unwrap();
        std::os::unix::fs::symlink(top.join("private.png"), own.join("link.png")).unwrap();
        let outside = top.join("private.png");
        let md = format!(
            "![a](a.png) ![b](../private.png) ![c]({0}) ![d](file://{0}) ![e](link.png) ![[{0}]]",
            outside.display()
        );
        let e = export_inside(&md, &own);
        assert_eq!(e.attachments.len(), 1, "{:?}", e.attachments);
        assert!(e.attachments[0].path.ends_with("draft/a.png"));
        assert_eq!(e.html.matches("<img").count(), 1, "{}", e.html);
        assert!(!e.html.contains(top.to_str().unwrap()), "{}", e.html);
        assert!(!e.text.contains(top.to_str().unwrap()), "{}", e.text);
        assert!(export_inside(&md, &top.join("none")).attachments.is_empty());
        let _ = std::fs::remove_dir_all(&top);
    }
}
