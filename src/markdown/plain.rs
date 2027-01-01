//! Plain text as Markdown that reads the same: what comes from outside (the text of a `mailto:` link, a message) goes
//! into the editor as the words it is. No link, picture, comment or heading is made of it, and nothing of this computer
//! can be named by it. Web addresses stay as they are.
use std::fmt::Write as _;

/// Each line of `text` stays a line, each empty line starts a paragraph.
pub fn escaped(text: &str) -> String {
    let text = text.replace("\r\n", "\n").replace('\r', "\n");
    let mut out = String::with_capacity(text.len() + 16);
    for (n, line) in text.split('\n').enumerate() {
        if n > 0 {
            out.push('\n');
        }
        let words = line.trim_start_matches([' ', '\t']);
        if words.trim().is_empty() {
            continue;
        }
        // Spaces at the start of a line would make a list item or code of it
        for c in line[..line.len() - words.len()].chars() {
            out.push_str(if c == '\t' { "\u{a0}\u{a0}\u{a0}\u{a0}" } else { "\u{a0}" });
        }
        inline(words.trim_end(), &mut out);
    }
    out
}

fn inline(line: &str, out: &mut String) {
    let start = out.len();
    let mut rest = line;
    let mut before = ' ';
    while let Some(c) = rest.chars().next() {
        if let Some(n) = address(rest, before) {
            out.push_str(&rest[..n]);
            before = 'a';
            rest = &rest[n..];
            continue;
        }
        rest = &rest[c.len_utf8()..];
        let after = rest.chars().next().unwrap_or(' ');
        let special = match c {
            '\\' | '`' | '*' | '[' | ']' | '<' | '~' | '$' | '^' | '|' => true,
            // Inside a word it is a letter
            '_' => !(before.is_alphanumeric() && after.is_alphanumeric()),
            '=' | '%' | ':' => after == c || before == c,
            '&' => after == '#' || after.is_ascii_alphabetic(),
            '#' => !before.is_alphanumeric(),
            _ => false,
        };
        if special {
            out.push('\\');
        }
        out.push(c);
        before = c;
    }
    // What makes a block of a line, by its first characters
    let made = out.split_off(start);
    let digits = made.bytes().take_while(u8::is_ascii_digit).count();
    let _ = if digits > 0 && made[digits..].starts_with(['.', ')']) {
        write!(out, "{}\\{}", &made[..digits], &made[digits..])
    } else if made.starts_with(['-', '+', '>', '=']) {
        write!(out, "\\{made}")
    } else {
        write!(out, "{made}")
    };
}

/// The length of the web address `text` starts with. One that holds marks of Markdown is not one to keep as it is
fn address(text: &str, before: char) -> Option<usize> {
    if before.is_alphanumeric() || !(text.starts_with("https://") || text.starts_with("http://")) {
        return None;
    }
    let end = text
        .find(|c: char| c.is_whitespace() || "<>\"".contains(c))
        .unwrap_or(text.len());
    let url = &text[..end];
    (!url.contains(['*', '`', '[', ']', '\\', '~', '|', '$', '^'])
        && !url.contains("==")
        && !url.contains("%%")
        && !url.contains("__"))
    .then_some(end)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::markdown::export::export;

    #[test]
    fn hostile_text_stays_text() {
        for text in [
            "![x](/home/me/secret.png)",
            "![[/home/me/secret.png]]",
            "[[Note]] and [a](file:///etc/passwd)",
            "<!--fili: color=red-->x<!--/fili-->",
            "<img src=x> &amp; &#33;",
            "# not a title",
            "#tag and a#b",
            "- a\n- b",
            "+ a",
            "1. one\n2) two",
            "> quoted",
            "---",
            "a\n===",
            "```\ncode\n```",
            "~~~\ncode",
            "a | b\n--|--\nc | d",
            "%%hidden%% ==marked== ~~struck~~ *a* _b_ __c__",
            "- [ ] task",
            "C:\\dir\\*.txt",
            "---\nfili: {}\n---",
            "[^1]: note",
            "[ref]: /home/me/a.png",
        ] {
            let e = export(&escaped(text), None);
            assert_eq!(e.text.trim_end(), text, "{}", escaped(text));
            assert!(e.attachments.is_empty());
            for tag in ["<img", "<a ", "<h1", "<li", "<blockquote", "<pre", "<code", "<table", "<hr", "<em", "<strong", "<del", "<mark"] {
                assert!(!e.html.contains(tag), "{tag} from {text:?}: {}", e.html);
            }
        }
    }

    #[test]
    fn lines_addresses_and_words_are_kept() {
        let text = "Hello,\nsnake_case_name\n\nhttps://example.org/a_b?c=d&e=f#g";
        assert_eq!(escaped(text), text);
        let e = export(&escaped(text), None);
        // A mail program finds an address between those marks, whatever follows it
        assert_eq!(e.text.trim_end().replace(['<', '>'], ""), text);
        assert!(e.html.contains("<br"), "{}", e.html);
        assert!(
            e.html
                .contains("href=\"https://example.org/a_b?c=d&amp;e=f#g\""),
            "{}",
            e.html
        );
        assert_eq!(escaped("    far\r\n\tin"), "\u{a0}\u{a0}\u{a0}\u{a0}far\n\u{a0}\u{a0}\u{a0}\u{a0}in");
        // In an address too, nothing is hidden
        assert!(
            !export(&escaped("https://example.org/*a*"), None)
                .html
                .contains("<em")
        );
    }
}
