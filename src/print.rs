//! Printing for the fili-* applications (Filigrane `docs/api.md`, "Printing"). An application builds what it prints as
//! an HTML page with [`page`] (the shared print stylesheet [`STYLE`], so every application prints alike) and hands it to
//! [`print_html`]; a file already on disk (a PDF, a picture) goes to [`print_file`]. Both run `fili-print`, which opens
//! Épreuve's Print panel: the application draws no dialog and never talks to CUPS. Plain Rust, no Qt.
//!
//! The page is laid out by `MuPDF`: CSS 2 (blocks, tables, floats), no flexbox nor grid, no remote pictures (embed them as
//! `data:` URIs, see [`data_uri`]).
use std::io;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicU32, Ordering};

/// The print stylesheet: A4 with 18 mm margins, headings in Jost when installed (see [`print_html`]), the text in a sans
/// serif with a real bold, black on white, code in a grey box, nothing cut across a page break inside a table row or a
/// picture. `MuPDF` draws no `:after` content: an address to show is written in the page (`text (address)`).
pub const STYLE: &str = r#"@page { size: A4; margin: 18mm; }
@font-face { font-family: "Jost"; src: url("fili-jost.ttf"); }
html, body { margin: 0; padding: 0; background: white; color: black; }
body { font-family: sans-serif; font-size: 10.5pt; line-height: 1.45; }
h1 { font-size: 20pt; font-weight: bold; margin: 0 0 10pt 0; }
h2 { font-size: 15pt; font-weight: bold; margin: 14pt 0 6pt 0; }
h3 { font-size: 12.5pt; font-weight: bold; margin: 12pt 0 4pt 0; }
h4, h5, h6 { font-size: 10.5pt; font-weight: bold; margin: 10pt 0 4pt 0; }
h1, h2, h3, h4, h5, h6 { page-break-after: avoid; }
h1, h2, h3 { font-family: "Jost", sans-serif; font-weight: normal; }
p, ul, ol, blockquote, pre, table { margin: 0 0 8pt 0; }
a { color: black; text-decoration: underline; }
a[href] { color: black; }
code, pre { font-family: monospace; font-size: 9pt; }
pre { background: #f0f0f2; padding: 6pt 8pt; white-space: pre-wrap; }
blockquote { margin-left: 0; padding-left: 10pt; border-left: 2pt solid #bbb; color: #333; }
table { border-collapse: collapse; }
th, td { border: 0.5pt solid #999; padding: 3pt 6pt; vertical-align: top; text-align: left; }
th { background: #f0f0f2; }
tr, img { page-break-inside: avoid; }
.fili-columns tr { page-break-inside: auto; }
img { max-width: 100%; }
hr { border: none; border-top: 0.5pt solid #999; }
.fili-header { border-bottom: 0.5pt solid #999; padding-bottom: 6pt; margin-bottom: 10pt; }
.fili-header td { border: none; padding: 1pt 8pt 1pt 0; }
.fili-header th { border: none; background-color: white; padding: 1pt 8pt 1pt 0; color: #555; font-weight: normal; }
.fili-muted { color: #555; font-size: 9pt; }
"#;

/// A standalone page: `title` in the document's head, `body` (HTML, already escaped) under the print stylesheet, `extra`
/// CSS of the application after it.
pub fn page(title: &str, body: &str, extra: &str) -> String {
    format!(
        "<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\"><title>{}</title>\n<style>\n{STYLE}{extra}</style></head>\n<body>\n{body}\n</body></html>\n",
        escape(title)
    )
}

/// The file of the Jost font when fontconfig has it. `MuPDF` knows no system fonts and reads a font only from the folder of
/// the page: [`print_html`] links it there as `fili-jost.ttf`; without it the headings fall back to the sans serif.
fn jost() -> Option<String> {
    let out = Command::new("fc-match")
        .args(["-f", "%{family}\n%{file}", "Jost:weight=regular"])
        .output()
        .ok()?;
    let text = String::from_utf8(out.stdout).ok()?;
    let (family, file) = text.split_once('\n')?;
    (family.split(',').any(|f| f.trim() == "Jost") && !file.is_empty()).then(|| file.to_string())
}

/// `&`, `<`, `>` and quotes as entities: text of the user in the page.
pub fn escape(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for c in text.chars() {
        match c {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            '\'' => out.push_str("&#39;"),
            c => out.push(c),
        }
    }
    out
}

/// A picture of the disk as a `data:` URI, for a page whose pictures must travel with it; `None` when it cannot be read
/// or is not a picture `MuPDF` knows.
pub fn data_uri(path: &Path) -> Option<String> {
    let ext = path.extension()?.to_str()?.to_ascii_lowercase();
    let mime = match ext.as_str() {
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "webp" => "image/webp",
        "svg" => "image/svg+xml",
        _ => return None,
    };
    let bytes = std::fs::read(path).ok()?;
    Some(format!("data:{mime};base64,{}", base64(&bytes)))
}

fn base64(bytes: &[u8]) -> String {
    const ABC: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let b = [
            chunk[0],
            *chunk.get(1).unwrap_or(&0),
            *chunk.get(2).unwrap_or(&0),
        ];
        let n = (u32::from(b[0]) << 16) | (u32::from(b[1]) << 8) | u32::from(b[2]);
        for i in 0..4 {
            if i <= chunk.len() {
                out.push(ABC[(n >> (18 - 6 * i) & 63) as usize] as char);
            } else {
                out.push('=');
            }
        }
    }
    out
}

/// The folder the pages to print are written in: `fili-print` removes them once printed or cancelled.
pub fn spool_dir() -> PathBuf {
    let runtime =
        std::env::var_os("XDG_RUNTIME_DIR").map_or_else(std::env::temp_dir, PathBuf::from);
    runtime.join("filigrane/print")
}

static NEXT: AtomicU32 = AtomicU32::new(0);

/// Writes `html` (a whole page, see [`page`]) in the print folder and opens the Print panel for it, without waiting.
/// Returns the file written.
pub fn print_html(app_id: &str, title: &str, html: &str) -> io::Result<PathBuf> {
    let dir = spool_dir();
    std::fs::create_dir_all(&dir)?;
    let name = format!(
        "{}-{}-{}.html",
        safe(app_id),
        std::process::id(),
        NEXT.fetch_add(1, Ordering::Relaxed)
    );
    let path = dir.join(name);
    std::fs::write(&path, html)?;
    let font = dir.join("fili-jost.ttf");
    if !font.exists()
        && let Some(file) = jost() {
            let _ = std::fs::remove_file(&font);
            let _ = std::os::unix::fs::symlink(file, &font);
        }
    spawn(app_id, title, &path, false)?;
    Ok(path)
}

/// Opens the Print panel for a file of the disk (a PDF, a picture, a text file), which stays where it is.
pub fn print_file(app_id: &str, title: &str, path: &Path) -> io::Result<()> {
    spawn(app_id, title, path, true)
}

fn safe(name: &str) -> String {
    let s: String = name
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
                c
            } else {
                '_'
            }
        })
        .collect();
    if s.is_empty() { "app".into() } else { s }
}

fn spawn(app_id: &str, title: &str, path: &Path, keep: bool) -> io::Result<()> {
    let mut cmd = Command::new("fili-print");
    cmd.arg("--title").arg(title).arg("--app").arg(app_id);
    if keep {
        cmd.arg("--keep");
    }
    cmd.arg("--").arg(path);
    let mut child = cmd
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()?;
    // fili-print returns as soon as the panel has the job; waited for elsewhere, so that it leaves no zombie
    std::thread::spawn(move || child.wait());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn base64_matches_the_standard() {
        assert_eq!(base64(b""), "");
        assert_eq!(base64(b"f"), "Zg==");
        assert_eq!(base64(b"fo"), "Zm8=");
        assert_eq!(base64(b"foo"), "Zm9v");
        assert_eq!(base64(b"foobar"), "Zm9vYmFy");
    }

    #[test]
    fn a_page_escapes_its_title_and_carries_the_stylesheet() {
        let p = page("A <b> & \"c\"", "<p>x</p>", "p { color: red; }");
        assert!(p.contains("<title>A &lt;b&gt; &amp; &quot;c&quot;</title>"));
        assert!(p.contains("@page { size: A4"));
        assert!(p.contains("p { color: red; }</style>"));
        assert!(p.contains("<p>x</p>"));
    }

    #[test]
    fn the_stylesheet_is_css_2_only() {
        // MuPDF lays out CSS 2: these would be ignored, the page would fall apart
        for bad in [
            "display: flex",
            "display:flex",
            "display: grid",
            "display:grid",
            "position: absolute",
        ] {
            assert!(!STYLE.contains(bad), "{bad}");
        }
    }

    #[test]
    fn file_names_stay_in_the_folder() {
        assert_eq!(safe("../x y"), "___x_y");
        assert_eq!(safe(""), "app");
        assert_eq!(safe("fili-notes"), "fili-notes");
    }

    #[test]
    fn pictures_become_data_uris() {
        let dir = std::env::temp_dir().join(format!("fili-ui-print-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let png = dir.join("a.PNG");
        std::fs::write(&png, b"foo").unwrap();
        assert_eq!(
            data_uri(&png).as_deref(),
            Some("data:image/png;base64,Zm9v")
        );
        let txt = dir.join("a.txt");
        std::fs::write(&txt, b"foo").unwrap();
        assert_eq!(data_uri(&txt), None);
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
