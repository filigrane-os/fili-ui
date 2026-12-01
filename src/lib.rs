//! Shared Qt Quick controls of the Filigrane applications, and their theme reader.
//!
//! - With the default feature `qml`, the build script compiles the QML module `Fili.UI` (see `qml/Fili/UI/`) and exports
//!   it to the crates that depend on this one.
//! - [`theme`] reads the theme files (`themes/filigrane.toml`, the theme in use, the user's files). It is plain Rust:
//!   `default-features = false` builds it alone, without Qt (`fili-theme`).
pub mod theme;
