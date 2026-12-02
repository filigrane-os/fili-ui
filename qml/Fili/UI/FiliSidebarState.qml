// The fold state of a window's sidebar, so that no application repeats it. With no choice made the sidebar folds below
// `autoBelow` px of window width and unfolds above; a click on FiliSidebarToggle is an explicit choice, kept in the
// application's state file under `key` ("1" folded, "0" unfolded; backend.uiState / setUiState) and wins over the width.
//     FiliSidebarState { id: sideState; windowWidth: win.width }
//     FiliSidebar { folded: sideState.folded }      FiliSidebarToggle { side: sideState }
import QtQuick

QtObject {
    id: st
    // Width of the window, bound by the application
    property real windowWidth: 0
    property real autoBelow: 900
    property string key: "side_folded"
    // "1", "0", or "" while the user has not chosen
    property string choice: FiliHost.backend && FiliHost.backend.uiState ? String(FiliHost.backend.uiState(key) ?? "") : ""
    readonly property bool folded: choice === "1" ? true : choice === "0" ? false : windowWidth > 0 && windowWidth < autoBelow
    function toggle() {
        choice = folded ? "0" : "1";
        if (FiliHost.backend && FiliHost.backend.setUiState)
            FiliHost.backend.setUiState(key, choice);
    }
}
