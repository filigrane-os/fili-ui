// QML module Fili.UI compiled into the crate (qrc:/qt/qml/Fili/UI/qml/Fili/UI/). The applications that depend on the crate
// get the module and its initializer through cxx-qt-build's Interface, and `import Fili.UI` works in their QML.
#[cfg(feature = "qml")]
use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

// Without the `qml` feature, the crate is the theme reader alone: nothing to build
#[cfg(not(feature = "qml"))]
fn main() {
    println!("cargo::rerun-if-changed=themes/filigrane.toml");
}

#[cfg(feature = "qml")]
#[allow(clippy::too_many_lines)] // the build steps of the module, read top to bottom
fn main() {
    // The token list lives here: dependents read it (DEP_FILI_UI_THEME_QML in their build script) to check their QML
    println!(
        "cargo::metadata=theme_qml={}/qml/Fili/UI/FiliTheme.qml",
        env!("CARGO_MANIFEST_DIR")
    );
    let plain = [
        "FocusRing",
        "KineticScroll",
        "FiliScrollBar",
        "FiliHScrollBar",
        "FiliButton",
        "FiliIconButton",
        "WindowGlyph",
        "FiliSwitch",
        "FiliCheckBox",
        "FiliRadioButton",
        "FiliSlider",
        "FiliProgressBar",
        "FiliTextField",
        "FiliSelect",
        "FiliNavCapsule",
        "FiliHeader",
        "FiliFooter",
        "FiliSidebar",
        "FiliSidebarSection",
        "FiliSidebarRow",
        "FiliSidebarState",
        "FiliSidebarToggle",
        "FiliSeekBar",
        "FiliChoiceRow",
        "FiliChoiceCard",
        "FiliLayerRow",
        "FiliToolStrip",
        "FiliOptionsBar",
        "FiliDockGroup",
        "FiliDock",
        "FiliCurveEditor",
        "FiliTabBar",
        "FiliSplitView",
        "FiliSplitDividers",
        "FiliPaneTools",
        "FiliPaneDrop",
        "FiliViewSwitch",
        "FiliWindowPanel",
        "FiliWindowButton",
        "FiliLiaButton",
        "FiliDebugPanel",
        "FiliBlockSelect",
        "FiliPicker",
        "FiliPickBar",
        "FiliTranscript",
        "FiliMenu",
        "FiliIcon",
        "FiliSpinner",
        "FiliDialog",
        "FiliShareSheet",
        "FiliAboutCard",
        "FiliShortcutsCard",
        "FiliAvatar",
        "FiliTooltipCard",
        "FiliTooltip",
        "FiliPanelSection",
        "FiliPanelButton",
        "FiliPanel",
        "FiliSettings",
        "FiliEmptyState",
        "FiliDivider",
        "FiliOrnament",
        "FiliImageSize",
        "FiliWindowDecor",
        "FiliChip",
        "FiliPropertyTypes",
        "FiliOptionPicker",
        "FiliIconPicker",
        "FiliDatePicker",
    ];
    let mut module = QmlModule::new("Fili.UI")
        .qml_file(QmlFile::from("qml/Fili/UI/FiliHost.qml").singleton(true))
        .qml_file(QmlFile::from("qml/Fili/UI/FiliTheme.qml").singleton(true))
        .depend("QtQuick")
        .depend("QtQuick.Shapes")
        .depend("QtQuick.Window");
    for name in plain {
        module = module.qml_file(format!("qml/Fili/UI/{name}.qml"));
    }
    let editor = [
        "FiliBlockEditor",
        "FiliBlockRow",
        "FiliBlockMenu",
        "FiliColumns",
        "FiliBlockProperties",
        "FiliBlockTable",
        "FiliSelectionBar",
        "FiliLinkField",
        "FiliValueField",
        "FiliHiddenFont",
        "FiliInsertPicker",
        "FiliEmbed",
        "FiliLinkCard",
    ];
    let with_editor = std::env::var_os("CARGO_FEATURE_EDITOR").is_some();
    if with_editor {
        for name in editor {
            module = module.qml_file(format!("qml/Fili/UI/{name}.qml"));
        }
    }
    let mut builder = CxxQtBuilder::new_qml_module(module).qt_module("Quick");
    if with_editor {
        builder = builder.files(["src/editor.rs"]);
    }
    builder.build().export();
}
