// The Rust side of FiliBlockEditor: the QML singleton `FiliMarkdown` (module Fili.UI).
use crate::markdown::{doc, export, insert, props, write_atomic};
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
        // The Markdown of blocks given as JSON, and the blocks of a piece of Markdown
        #[qinvokable]
        fn markdown(self: &FiliMarkdown, json: &QString) -> QString;
        #[qinvokable]
        fn blocks(self: &FiliMarkdown, markdown: &QString) -> QString;
        // The block being edited: its source, marks greyed
        #[qinvokable]
        fn highlight(
            self: &FiliMarkdown,
            text: &QString,
            accent: &QString,
            muted: &QString,
        ) -> QString;
        // The other blocks, as rich text; `days`: a date is a link ("date:YYYY-MM-DD")
        #[qinvokable]
        fn html(self: &FiliMarkdown, text: &QString, accent: &QString, days: bool) -> QString;
        // A selection cleared of its marks or recased (doc::rewrite): JSON {text, a, b}
        #[qinvokable]
        fn rewrite(self: &FiliMarkdown, text: &QString, a: i32, b: i32, how: &QString) -> QString;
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
        // A block under a Fili Layout annotation as JSON {side, width, body}, and the block floated on a side
        #[qinvokable]
        fn placed(self: &FiliMarkdown, text: &QString) -> QString;
        #[qinvokable]
        fn floated(self: &FiliMarkdown, text: &QString, side: &QString, width: i32) -> QString;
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

    pub fn markdown(&self, json: &QString) -> QString {
        QString::from(&doc_of(json).map(|d| doc::write(&d)).unwrap_or_default())
    }

    pub fn blocks(&self, markdown: &QString) -> QString {
        let d = doc::parse(&markdown.to_string());
        QString::from(&serde_json::to_string(&d.blocks).unwrap_or_default())
    }

    pub fn highlight(&self, text: &QString, accent: &QString, muted: &QString) -> QString {
        QString::from(&doc::highlight(
            &text.to_string(),
            &accent.to_string(),
            &muted.to_string(),
        ))
    }

    pub fn html(&self, text: &QString, accent: &QString, days: bool) -> QString {
        QString::from(&doc::inline_html(
            &text.to_string(),
            &accent.to_string(),
            days,
        ))
    }

    pub fn rewrite(&self, text: &QString, a: i32, b: i32, how: &QString) -> QString {
        let (text, a, b) = doc::rewrite(
            &text.to_string(),
            usize::try_from(a.max(0)).unwrap_or(0),
            usize::try_from(b.max(a).max(0)).unwrap_or(0),
            &how.to_string(),
        );
        QString::from(&serde_json::json!({ "text": text, "a": a, "b": b }).to_string())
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

    pub fn placed(&self, text: &QString) -> QString {
        let placed = insert::placed(&text.to_string());
        QString::from(&serde_json::to_string(&placed).unwrap_or_default())
    }

    pub fn floated(&self, text: &QString, side: &QString, width: i32) -> QString {
        let (text, side) = (text.to_string(), side.to_string());
        QString::from(&insert::floated(&text, &side, width.max(0).unsigned_abs()))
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
