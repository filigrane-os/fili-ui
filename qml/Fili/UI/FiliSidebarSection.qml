// Foldable section of a sidebar (accounts, Labels, Favorites, Devices…). Header of `sideRowHeight + space4` (the extra is room
// above it): the title in small capitals at `margin` (aligned on the icons of the rows: `sizeLabel`, `weightAccent`, `muted`,
// tracked out), the fold arrow on the right (▸ always while folded, ▾ only under the pointer or the keyboard cursor); hover on
// the whole header `hoverFill`; a click folds or unfolds. Rows are children; folded rows are hidden, not disabled.
// `trailing` is an optional button on the right of the header; `count` (unread…) shows on the right while the section is folded.
// In a folded sidebar (FiliSidebar.folded) the header is a gap of `sideGroupGap` with a 1 px `divider` line (none for the first
// section or one without a title), the fold arrow and `trailing` are hidden and the rows always show; `title` is only read by
// the accessibility tree.
// `cursor`: the keyboard cursor of a sidebar that moves it itself (Facteur) is on this header. Right click: `contextRequested`.
import QtQuick

Item {
    id: s
    property string title
    property bool folded: false
    property string count
    property bool cursor: false
    // false: a click only emits `toggled` and the owner sets `folded` (a fold state it keeps itself, bound to `folded`)
    property bool autoFold: true
    // The enclosing FiliSidebar, and whether it is folded to a rail
    readonly property Item sidebar: { let p = parent; while (p && !p.isFiliSidebar) p = p.parent; return p; }
    readonly property bool rail: sidebar ? sidebar.folded : false
    default property alias rows: body.data
    property alias trailing: trailingRow.data
    // The header, for a sidebar that keeps its keyboard cursor in view
    readonly property alias header: head
    signal toggled()
    signal contextRequested(real x, real y)

    width: parent ? parent.width : 0
    implicitHeight: head.height + body.height

    Item {
        id: head
        width: parent.width
        height: s.rail ? (s.title !== "" && s.y > 0 ? FiliTheme.sideGroupGap : 0) : FiliTheme.sideRowHeight + FiliTheme.space4
        visible: height > 0
        Rectangle {
            visible: s.rail
            anchors { left: parent.left; right: parent.right; leftMargin: FiliTheme.space3; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
            height: FiliTheme.borderWidth
            color: FiliTheme.divider
        }
        Rectangle {
            id: headBg
            visible: !s.rail
            anchors { fill: parent; topMargin: FiliTheme.space4; leftMargin: FiliTheme.space2 + 2; rightMargin: FiliTheme.space2 + 2 }
            radius: FiliTheme.radiusControl
            color: headArea.containsMouse ? FiliTheme.hoverFill : "transparent"
            FocusRing { gap: 0; shown: s.cursor }
        }
        Text {
            visible: !s.rail
            anchors { left: parent.left; leftMargin: FiliTheme.margin - 2; right: arrow.visible ? arrow.left : countText.visible ? countText.left : trailingRow.left; rightMargin: FiliTheme.space2; verticalCenter: headBg.verticalCenter }
            text: s.title.toUpperCase()
            elide: Text.ElideRight
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeLabel
            font.weight: FiliTheme.weightAccent
            font.letterSpacing: 1.4
            color: FiliTheme.muted
        }
        Text {
            id: countText
            visible: !s.rail && s.folded && s.count !== "" && !arrow.visible
            anchors { right: trailingRow.left; rightMargin: FiliTheme.space2 + 2 + FiliTheme.space1; verticalCenter: headBg.verticalCenter }
            text: s.count
            font.family: FiliTheme.mono
            font.pixelSize: FiliTheme.sizeSmall
            color: FiliTheme.muted
        }
        Text {
            id: arrow
            visible: !s.rail && (headArea.containsMouse || s.cursor || (s.folded && s.count === ""))
            anchors { right: trailingRow.left; rightMargin: FiliTheme.space2 + 2 + FiliTheme.space1; verticalCenter: headBg.verticalCenter }
            text: s.folded ? "▸" : "▾"
            font.pixelSize: FiliTheme.sizeSmall
            color: FiliTheme.muted
        }
        MouseArea {
            id: headArea
            enabled: !s.rail
            anchors { fill: parent; topMargin: FiliTheme.space4 }
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            Accessible.role: Accessible.Button
            Accessible.name: s.title
            onClicked: e => {
                if (e.button === Qt.RightButton) {
                    const p = headArea.mapToItem(null, e.x, e.y);
                    s.contextRequested(p.x, p.y);
                } else {
                    if (s.autoFold)
                        s.folded = !s.folded;
                    s.toggled();
                }
            }
        }
        Row {
            id: trailingRow
            visible: !s.rail
            anchors { right: parent.right; rightMargin: FiliTheme.space2 + 2; verticalCenter: headBg.verticalCenter }
        }
    }
    Column {
        id: body
        anchors.top: head.bottom
        width: parent.width
        visible: s.rail || !s.folded
        height: s.rail || !s.folded ? implicitHeight : 0
    }
}
