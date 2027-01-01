// The Rust side of FiliBlockEditor: the QML singleton `FiliMarkdown` (module Fili.UI).
use crate::markdown::spans::{self, Change, Look};
use crate::markdown::{doc, export, frames, insert, plain, props, write_atomic};
use cxx_qt_lib::QString;
use std::{
    io::Write,
    path::PathBuf,
    process::{Command, Stdio},
};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        type FiliMarkdown = super::FiliMarkdownRust;

        // The file at `path` as JSON {lead, no_final_newline, blocks: [...]}, or {"error": "..."}
        #[qinvokable]
        fn load(self: &FiliMarkdown, path: &QString) -> QString;
        // Writes the blocks of `json`; the error, empty when written
        #[qinvokable]
        fn save(self: &FiliMarkdown, path: &QString, json: &QString) -> QString;
        // Changes when the file does; empty when there is none
        #[qinvokable]
        fn stamp(self: &FiliMarkdown, path: &QString) -> QString;
        // A free name for the copy kept beside a file changed on disk; `label` is "conflict" in the user's language
        #[qinvokable]
        #[cxx_name = "conflictPath"]
        fn conflict_path(self: &FiliMarkdown, path: &QString, label: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "readText"]
        fn read_text(self: &FiliMarkdown, path: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "writeText"]
        fn write_text(self: &FiliMarkdown, path: &QString, text: &QString) -> QString;
        // The same JSON as `load`, from text instead of a file
        #[qinvokable]
        fn parse(self: &FiliMarkdown, markdown: &QString) -> QString;
        // What to send: JSON {html, text, attachments: [{cid, path}]}; `base`: the folder of relative images, or empty
        #[qinvokable]
        fn convert(self: &FiliMarkdown, markdown: &QString, base: &QString) -> QString;
        // Plain text from elsewhere as the Markdown that reads the same (markdown::plain)
        #[qinvokable]
        #[cxx_name = "fromPlain"]
        fn escaped_plain(self: &FiliMarkdown, text: &QString) -> QString;
        // The Markdown of blocks given as JSON, and the blocks of a piece of Markdown
        #[qinvokable]
        fn markdown(self: &FiliMarkdown, json: &QString) -> QString;
        #[qinvokable]
        fn blocks(self: &FiliMarkdown, markdown: &QString) -> QString;
        // The block being edited: its source, marks greyed. `look`: the colours and the styles of coloured text
        // (spans::Look), `size`: the pixels of the letters of the block
        #[qinvokable]
        fn highlight(
            self: &FiliMarkdown,
            text: &QString,
            accent: &QString,
            muted: &QString,
            look: &QString,
            size: i32,
        ) -> QString;
        // The other blocks, as rich text; `days`: a date is a link ("date:YYYY-MM-DD")
        #[qinvokable]
        fn html(
            self: &FiliMarkdown,
            text: &QString,
            accent: &QString,
            days: bool,
            look: &QString,
            size: i32,
        ) -> QString;
        // A selection cleared of its marks or recased (doc::rewrite): JSON {text, a, b}
        #[qinvokable]
        fn rewrite(
            self: &FiliMarkdown,
            text: &QString,
            a: i32,
            b: i32,
            how: &QString,
            look: &QString,
        ) -> QString;
        // A selection given a "color", a "fill" or a "style" (`value` empty: taken away): JSON {text, a, b}, "" when
        // nothing there can have one; and what it has now, JSON (spans::State)
        #[qinvokable]
        fn colour(
            self: &FiliMarkdown,
            text: &QString,
            a: i32,
            b: i32,
            key: &QString,
            value: &QString,
            look: &QString,
        ) -> QString;
        #[qinvokable]
        #[cxx_name = "lookAt"]
        fn look_at(self: &FiliMarkdown, text: &QString, a: i32, b: i32, look: &QString) -> QString;
        // The two halves of a text cut at `pos`, JSON [before, after]: coloured text stays so in both
        #[qinvokable]
        fn cut(self: &FiliMarkdown, text: &QString, pos: i32) -> QString;
        // Two texts one after the other, JSON {text, pos}: `pos`, where the second starts
        #[qinvokable]
        fn joined(self: &FiliMarkdown, first: &QString, second: &QString) -> QString;
        // After some typing: JSON {text, pos} when it broke the comments of coloured text, "" else
        #[qinvokable]
        fn mended(self: &FiliMarkdown, old: &QString, new_text: &QString) -> QString;
        // The stretches of a text its editor hides (JSON [[start, end]…])
        #[qinvokable]
        fn hidden(self: &FiliMarkdown, text: &QString) -> QString;
        // The styles of a document, from its front matter and its style sheets (JSON [[link, text]…]): JSON [spans::Known];
        // the names of those sheets; the front matter with one more style (`keys`: JSON), "" when it cannot be written
        #[qinvokable]
        fn styles(self: &FiliMarkdown, front: &QString, sheets: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "sheetLinks"]
        fn sheet_links(self: &FiliMarkdown, front: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "defineStyle"]
        fn define_style(
            self: &FiliMarkdown,
            front: &QString,
            name: &QString,
            base: &QString,
            keys: &QString,
        ) -> QString;
        // What was typed as the name of a style ("En retard" → "en-retard"), "" when it cannot be one
        #[qinvokable]
        #[cxx_name = "styleName"]
        fn style_name(self: &FiliMarkdown, typed: &QString) -> QString;
        // The address a piece of text is, when it is only a web address ("" else); `[title](address)`
        #[qinvokable]
        #[cxx_name = "webAddress"]
        fn web_address(self: &FiliMarkdown, text: &QString) -> QString;
        #[qinvokable]
        fn link(self: &FiliMarkdown, title: &QString, address: &QString) -> QString;
        // A line that is only an embed, as JSON (insert::Embed), "" else
        #[qinvokable]
        fn embed(self: &FiliMarkdown, line: &QString) -> QString;
        // The embed with another size; a line that is only a link to a person, an event or a conversation, as JSON
        #[qinvokable]
        fn resized(self: &FiliMarkdown, line: &QString, width: i32, height: i32) -> QString;
        #[qinvokable]
        fn card(self: &FiliMarkdown, line: &QString) -> QString;
        // The annotations of a block (`above`, a line each) as JSON: how it is drawn, and what is written
        // (markdown::frames::Frame); the annotations with one key set (its values with commas, empty: taken away), or the
        // block floated on a side
        #[qinvokable]
        fn frame(self: &FiliMarkdown, above: &QString, table: bool, look: &QString) -> QString;
        #[qinvokable]
        fn framed(self: &FiliMarkdown, above: &QString, key: &QString, value: &QString) -> QString;
        #[qinvokable]
        fn floated(self: &FiliMarkdown, above: &QString, side: &QString, width: i32) -> QString;
        // The front matter as a list of properties, and one change made to it
        #[qinvokable]
        fn properties(self: &FiliMarkdown, text: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "editProperties"]
        fn edit_properties(self: &FiliMarkdown, text: &QString, change: &QString) -> QString;
        // The clipboard as plain text (wl-copy, wl-paste)
        #[qinvokable]
        #[cxx_name = "copyText"]
        fn copy_text(self: &FiliMarkdown, text: &QString);
        #[qinvokable]
        #[cxx_name = "clipboardText"]
        fn clipboard_text(self: &FiliMarkdown) -> QString;
        // The clipboard holds a picture
        #[qinvokable]
        #[cxx_name = "clipboardHasImage"]
        fn clipboard_has_image(self: &FiliMarkdown) -> bool;
    }
}

#[derive(Default)]
pub struct FiliMarkdownRust;

fn doc_of(json: &QString) -> Result<doc::Doc, String> {
    serde_json::from_str(&json.to_string()).map_err(|e| e.to_string())
}

/// Read only when the text needs it: this runs on every key press
fn look_for(text: &str, look: &QString) -> Look {
    if spans::any(text) {
        Look::from_json(&look.to_string())
    } else {
        Look::default()
    }
}

fn units(n: i32) -> usize {
    usize::try_from(n).unwrap_or(0)
}

fn selection(text: &str, a: i32, b: i32) -> (usize, usize) {
    let (a, b) = (units(a), units(b.max(a)));
    (spans::byte_at(text, a), spans::byte_at(text, b))
}

// The invokables of the QML object: the model lives in the arguments, `self` is only how QML reaches them
#[allow(clippy::unused_self)]
impl qobject::FiliMarkdown {
    pub fn load(&self, path: &QString) -> QString {
        let out = match std::fs::read_to_string(path.to_string()) {
            Ok(text) => serde_json::to_string(&doc::parse(&text)).unwrap_or_default(),
            Err(e) => serde_json::json!({ "error": e.to_string() }).to_string(),
        };
        QString::from(&out)
    }

    pub fn save(&self, path: &QString, json: &QString) -> QString {
        let result = doc_of(json)
            .and_then(|d| write_atomic(&PathBuf::from(path.to_string()), &doc::write(&d)));
        QString::from(&result.err().unwrap_or_default())
    }

    pub fn stamp(&self, path: &QString) -> QString {
        let stamp = std::fs::metadata(path.to_string()).ok().map(|m| {
            let t = m
                .modified()
                .ok()
                .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                .unwrap_or_default();
            format!("{}:{}", t.as_nanos(), m.len())
        });
        QString::from(&stamp.unwrap_or_default())
    }

    pub fn conflict_path(&self, path: &QString, label: &QString) -> QString {
        let path = PathBuf::from(path.to_string());
        let name = path
            .file_stem()
            .unwrap_or_default()
            .to_string_lossy()
            .into_owned();
        let dir = path.parent().unwrap_or(&path).to_path_buf();
        let label = label.to_string();
        let mut copy = dir.join(format!("{name} ({label}).md"));
        let mut n = 2;
        while copy.symlink_metadata().is_ok() {
            copy = dir.join(format!("{name} ({label} {n}).md"));
            n += 1;
        }
        QString::from(&copy.to_string_lossy().into_owned())
    }

    pub fn read_text(&self, path: &QString) -> QString {
        QString::from(&std::fs::read_to_string(path.to_string()).unwrap_or_default())
    }

    pub fn write_text(&self, path: &QString, text: &QString) -> QString {
        QString::from(
            &write_atomic(&PathBuf::from(path.to_string()), &text.to_string())
                .err()
                .unwrap_or_default(),
        )
    }

    pub fn parse(&self, markdown: &QString) -> QString {
        let d = doc::parse(&markdown.to_string());
        QString::from(&serde_json::to_string(&d).unwrap_or_default())
    }

    pub fn convert(&self, markdown: &QString, base: &QString) -> QString {
        let base = base.to_string();
        let base = (!base.is_empty()).then(|| PathBuf::from(base));
        let out = export::export(&markdown.to_string(), base.as_deref());
        QString::from(&serde_json::to_string(&out).unwrap_or_default())
    }

    pub fn escaped_plain(&self, text: &QString) -> QString {
        QString::from(&plain::escaped(&text.to_string()))
    }

    pub fn markdown(&self, json: &QString) -> QString {
        QString::from(&doc_of(json).map(|d| doc::write(&d)).unwrap_or_default())
    }

    pub fn blocks(&self, markdown: &QString) -> QString {
        let d = doc::parse(&markdown.to_string());
        QString::from(&serde_json::to_string(&d.blocks).unwrap_or_default())
    }

    pub fn highlight(
        &self,
        text: &QString,
        accent: &QString,
        muted: &QString,
        look: &QString,
        size: i32,
    ) -> QString {
        let text = text.to_string();
        let look = look_for(&text, look);
        QString::from(&doc::highlight(
            &text,
            &accent.to_string(),
            &muted.to_string(),
            &look,
            size.unsigned_abs(),
        ))
    }

    pub fn html(
        &self,
        text: &QString,
        accent: &QString,
        days: bool,
        look: &QString,
        size: i32,
    ) -> QString {
        let text = text.to_string();
        let look = look_for(&text, look);
        QString::from(&doc::inline_html(
            &text,
            &accent.to_string(),
            days,
            &look,
            size.unsigned_abs(),
        ))
    }

    pub fn rewrite(
        &self,
        text: &QString,
        a: i32,
        b: i32,
        how: &QString,
        look: &QString,
    ) -> QString {
        let text = text.to_string();
        let look = look_for(&text, look);
        let (text, a, b) = doc::rewrite(&text, units(a), units(b.max(a)), &how.to_string(), &look);
        QString::from(&serde_json::json!({ "text": text, "a": a, "b": b }).to_string())
    }

    pub fn colour(
        &self,
        text: &QString,
        a: i32,
        b: i32,
        key: &QString,
        value: &QString,
        look: &QString,
    ) -> QString {
        let (text, key, value) = (text.to_string(), key.to_string(), value.to_string());
        let value = (!value.is_empty()).then_some(value.as_str());
        let change = match key.as_str() {
            "style" => Change::Style(value),
            key => Change::Key(key, value),
        };
        let look = Look::from_json(&look.to_string());
        let (from, to) = selection(&text, a, b);
        let made = spans::apply(&text, from, to, change, &look).map(|d| {
            let (a, b) = (spans::units_at(&d.text, d.a), spans::units_at(&d.text, d.b));
            serde_json::json!({ "text": d.text, "a": a, "b": b }).to_string()
        });
        QString::from(&made.unwrap_or_default())
    }

    pub fn look_at(&self, text: &QString, a: i32, b: i32, look: &QString) -> QString {
        let text = text.to_string();
        let (from, to) = selection(&text, a, b);
        let state = spans::state(&text, from, to, &Look::from_json(&look.to_string()));
        QString::from(&serde_json::to_string(&state).unwrap_or_default())
    }

    pub fn cut(&self, text: &QString, pos: i32) -> QString {
        let text = text.to_string();
        let halves = spans::cut(&text, spans::byte_at(&text, units(pos)));
        QString::from(&serde_json::to_string(&halves).unwrap_or_default())
    }

    pub fn joined(&self, first: &QString, second: &QString) -> QString {
        let (text, at) = spans::joined(&first.to_string(), &second.to_string());
        let json = serde_json::json!({ "pos": spans::units_at(&text, at), "text": text });
        QString::from(&json.to_string())
    }

    pub fn mended(&self, old: &QString, new_text: &QString) -> QString {
        let made = spans::mended(&old.to_string(), &new_text.to_string()).map(|(text, at)| {
            serde_json::json!({ "pos": spans::units_at(&text, at), "text": text }).to_string()
        });
        QString::from(&made.unwrap_or_default())
    }

    pub fn hidden(&self, text: &QString) -> QString {
        QString::from(&serde_json::to_string(&spans::hidden(&text.to_string())).unwrap_or_default())
    }

    pub fn styles(&self, front: &QString, sheets: &QString) -> QString {
        let sheets: Vec<(String, String)> =
            serde_json::from_str(&sheets.to_string()).unwrap_or_default();
        let known = spans::known(&front.to_string(), &sheets);
        QString::from(&serde_json::to_string(&known).unwrap_or_default())
    }

    pub fn sheet_links(&self, front: &QString) -> QString {
        let links = spans::sheet_links(&front.to_string());
        QString::from(&serde_json::to_string(&links).unwrap_or_default())
    }

    pub fn define_style(
        &self,
        front: &QString,
        name: &QString,
        base: &QString,
        keys: &QString,
    ) -> QString {
        let made = serde_json::from_str(&keys.to_string())
            .ok()
            .and_then(|keys| {
                spans::defined(
                    &front.to_string(),
                    &name.to_string(),
                    &base.to_string(),
                    keys,
                )
            });
        QString::from(&made.unwrap_or_default())
    }

    pub fn style_name(&self, typed: &QString) -> QString {
        QString::from(&spans::style_name(&typed.to_string()))
    }

    pub fn resized(&self, line: &QString, width: i32, height: i32) -> QString {
        let (w, h) = (width.max(0).unsigned_abs(), height.max(0).unsigned_abs());
        QString::from(&insert::resized(&line.to_string(), w, h))
    }

    pub fn card(&self, line: &QString) -> QString {
        let card = insert::card(&line.to_string());
        let json = card.and_then(|c| serde_json::to_string(&c).ok());
        QString::from(&json.unwrap_or_default())
    }

    pub fn frame(&self, above: &QString, table: bool, look: &QString) -> QString {
        let look = Look::from_json(&look.to_string());
        let frame = frames::frame(&above.to_string(), table, &look);
        QString::from(&serde_json::to_string(&frame).unwrap_or_default())
    }

    pub fn framed(&self, above: &QString, key: &QString, value: &QString) -> QString {
        QString::from(&frames::with(
            &above.to_string(),
            &key.to_string(),
            &value.to_string(),
        ))
    }

    pub fn floated(&self, above: &QString, side: &QString, width: i32) -> QString {
        let (above, side) = (above.to_string(), side.to_string());
        QString::from(&frames::floated(&above, &side, width.max(0).unsigned_abs()))
    }

    pub fn web_address(&self, text: &QString) -> QString {
        QString::from(&insert::web_address(&text.to_string()).unwrap_or_default())
    }

    pub fn link(&self, title: &QString, address: &QString) -> QString {
        QString::from(&insert::link(&title.to_string(), &address.to_string()))
    }

    pub fn embed(&self, line: &QString) -> QString {
        let out = insert::embed(&line.to_string()).and_then(|e| serde_json::to_string(&e).ok());
        QString::from(&out.unwrap_or_default())
    }

    pub fn properties(&self, text: &QString) -> QString {
        let list = props::read(&text.to_string());
        QString::from(&serde_json::to_string(&list).unwrap_or_default())
    }

    pub fn edit_properties(&self, text: &QString, change: &QString) -> QString {
        let text = text.to_string();
        let out = match serde_json::from_str::<props::Edit>(&change.to_string()) {
            Ok(change) => props::edit(&text, &change),
            Err(_) => text,
        };
        QString::from(&out)
    }

    pub fn copy_text(&self, text: &QString) {
        if let Ok(mut child) = Command::new("wl-copy")
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .spawn()
        {
            if let Some(mut stdin) = child.stdin.take() {
                let _ = stdin.write_all(text.to_string().as_bytes());
            }
            // wl-copy forks to serve the clipboard: the parent ends at once
            let _ = child.wait();
        }
    }

    pub fn clipboard_text(&self) -> QString {
        Command::new("wl-paste")
            .args(["--no-newline", "--type", "text/plain"])
            .stderr(Stdio::null())
            .output()
            .ok()
            .filter(|o| o.status.success())
            .map(|o| QString::from(&String::from_utf8_lossy(&o.stdout).into_owned()))
            .unwrap_or_default()
    }

    pub fn clipboard_has_image(&self) -> bool {
        Command::new("wl-paste")
            .arg("--list-types")
            .stderr(Stdio::null())
            .output()
            .is_ok_and(|o| {
                o.status.success()
                    && String::from_utf8_lossy(&o.stdout)
                        .lines()
                        .any(|t| t.starts_with("image/"))
            })
    }
}
