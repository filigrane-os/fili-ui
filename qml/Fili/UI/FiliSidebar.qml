// Sidebar of a window: width `sidebarWidth`, recessed `backgroundDeep`, a 1 px `border` line on its right, top padding
// `space3`. Children (FiliSidebarSection, FiliSidebarRow) are stacked and scroll with the kit's pair (KineticScroll +
// FiliScrollBar). An action tied to the sidebar goes in `actions`, just above the footer.
// `folded` (set by the application, usually from a FiliSidebarState): the sidebar is a rail of `sideFoldedWidth`; its rows
// and sections draw their folded form (icon or dot, count under it), the sections their gap and line. A child that cannot
// fold (a mini month, page thumbnails) sets `visible: !sidebar.folded`; the items of `actions` stay and choose their own
// folded form (icon rows).
import QtQuick

Rectangle {
    id: sb
    // A row or a section finds its sidebar by this
    readonly property bool isFiliSidebar: true
    property bool folded: false
    // Folded: the name of each row under its icon (one word per line); the counts are in the tips
    property bool railLabels: true
    default property alias content: col.data
    property alias actions: bottomRow.data
    // The scrolling list, for content that draws only what is in view (the page thumbnails of Épreuve)
    readonly property alias flick: fl

    implicitWidth: folded ? FiliTheme.sideFoldedWidth : FiliTheme.sidebarWidth
    color: FiliTheme.backgroundDeep

    Rectangle {
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: FiliTheme.borderWidth
        color: FiliTheme.divider
    }
    FiliWindowDecor {}
    // The theme's landscape stands at the bottom, behind the rows, and fades when they come down to it
    FiliOrnament {
        slot: "sidebar"
        objectName: "sidebar-ornament"
        visible: present && !sb.folded
        opacity: col.height > fl.height - height * 0.8 ? 0.35 : 1
        width: parent.width - FiliTheme.borderWidth
        height: natural.width > 0 ? width * natural.height / natural.width : 0
        anchors { left: parent.left; bottom: parent.bottom }
    }
    Flickable {
        id: fl
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: bottomRow.top; topMargin: FiliTheme.space3 }
        contentHeight: col.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Column {
            id: col
            width: fl.width - FiliTheme.borderWidth
        }
        KineticScroll {}
    }
    FiliScrollBar {
        flick: fl
        anchors { top: fl.top; bottom: fl.bottom; right: parent.right }
    }
    Column {
        id: bottomRow
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: FiliTheme.space2 }
        leftPadding: FiliTheme.space2 + 2
        rightPadding: FiliTheme.space2 + 2
    }
}
