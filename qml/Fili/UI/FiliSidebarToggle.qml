// The header button that folds the sidebar to icons or shows it again: the first control of the header (`leading`), left of the
// title. `side` is the window's FiliSidebarState. The shortcut Ctrl+B and the menu entry "Fold Sidebar to Icons" (action
// `toggle-sidebar`) are the application's; the shortcut is active outside text fields only.
import QtQuick

FiliIconButton {
    required property var side
    name: "sidebar"
    tip: side.folded ? FiliHost.tr("Show the sidebar") : FiliHost.tr("Fold the sidebar to icons")
    hint: "Ctrl+B"
    toggled: !side.folded
    onClicked: side.toggle()
}
