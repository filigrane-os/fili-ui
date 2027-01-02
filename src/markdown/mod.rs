//! The Markdown of the block editor (QML `FiliBlockEditor`): a file as blocks ([`doc`]), its front matter as properties
//! ([`props`]), what is inserted in it ([`insert`]), its columns ([`regions`]), the look of its blocks ([`frames`]), the colours
//! and styles of its text ([`spans`]), plain text put in it ([`plain`]), and what it sends out ([`export`]: HTML and plain text). Plain Rust; behind the `editor` feature.
pub mod doc;
pub mod export;
pub mod frames;
pub mod insert;
pub mod plain;
pub mod props;
pub mod regions;
pub mod spans;

use std::path::Path;

/// Writes through a temporary file; a symbolic link stays one (its target is written).
pub fn write_atomic(path: &Path, text: &str) -> Result<(), String> {
    let path = std::fs::canonicalize(path).unwrap_or_else(|_| path.to_path_buf());
    let tmp = path.with_extension("md.tmp");
    std::fs::write(&tmp, text).map_err(|e| e.to_string())?;
    std::fs::rename(&tmp, &path).map_err(|e| e.to_string())
}
