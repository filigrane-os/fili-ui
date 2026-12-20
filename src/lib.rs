//! Shared Qt Quick controls of the Filigrane applications, and their theme reader.
//!
//! - With the default feature `qml`, the build script compiles the QML module `Fili.UI` (see `qml/Fili/UI/`) and exports
//!   it to the crates that depend on this one.
//! - [`theme`] reads the theme files (`themes/filigrane.toml`, the theme in use, the user's files). It is plain Rust:
//!   `default-features = false` builds it alone, without Qt (`fili-theme`).
//! - [`print`] builds the pages the applications print and hands them to `fili-print` (plain Rust).
//! - [`share`] runs `fili-share` for `FiliShareSheet` (plain Rust).
//! - [`watch`] follows a folder by inotify and says why when it cannot (plain Rust).
//! - With the feature `editor`, the module has `FiliBlockEditor` too, and [`markdown`] is the model it edits.
// The cxx-qt bridge of the editor: its generated glue is unsafe by nature; the generated constructor returns a Box
#[cfg(feature = "editor")]
#[allow(unsafe_code, clippy::unnecessary_box_returns)]
mod editor;
#[cfg(feature = "editor")]
pub mod markdown;
pub mod print;
pub mod share;
pub mod watch;
pub mod theme;

/// Registers the Rust side of the editor (`FiliMarkdown`): an application calls it once, before loading its QML.
#[cfg(feature = "editor")]
pub fn init_editor() {
    cxx_qt::init_crate!(fili_ui);
    cxx_qt::init_qml_module!("Fili.UI");
}
