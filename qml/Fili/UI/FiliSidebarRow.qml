// Row of a sidebar: `sideRowHeight + 4` high, a line icon (`iconName`, FiliIcon), a glyph (Fili Icons font) or `iconSource` at
// `margin`, label in `size`; the selected row is on the `selection` wash (rounded, inset), hover `hoverFill`; icons take the
// accent of the interface (`accentColor`); `count` (unread, items) on the right in `mono` `sizeSmall` + `textSecondary`;
// `dotColor` draws a colour dot instead of an icon (a label's colour). Reachable with Tab, Return/Enter/Space = click;
// In a folded sidebar (FiliSidebar.folded) the row is `sideFoldedRowHeight` high and full width: the icon (18 px) or the dot, the
// count under it (`1,2k` above 9,999), nothing else; the chosen row is a vertical tab (the `selection` wash over the whole width,
// a 1 px accent line on its whole height on the left); the label shows in the tooltip (the window's `showTip`) and is read by
// the accessibility tree; a row without icon, glyph, image or dot shows the first letter of its label in a disc.
// `railDot` (folded only): a dot under the icon, for a state.
// `cursor` shows the focus ring for a sidebar that moves its keyboard cursor itself (Facteur).
import QtQuick
import QtQuick.Window

Item {
    id: r
    property string label
    property string glyph
    property url iconSource
    property string iconName
    property color dotColor: "transparent"
    property bool cursor: false
    property string count
    // Folded only: a small dot under the icon (an account's state), where the count would be
    property color railDot: "transparent"
    property bool selected: false
    // The enclosing FiliSidebar, and whether it is folded to a rail
    readonly property Item sidebar: { let p = parent; while (p && !p.isFiliSidebar) p = p.parent; return p; }
    readonly property bool rail: sidebar ? sidebar.folded : false
    readonly property bool named: rail && sidebar.railLabels
    // Something unread here: on the rail (where the count is not written) a dot of the accent on the corner of the icon
    property bool unread: false
    // A shorter name for the named rail, when `label` is long ("SMS" for "Google Messages"); empty: `label`
    property string railLabel
    // On a named rail: one word per line, two at most; only a word wider than the rail is cut with …
    readonly property var railWords: (railLabel !== "" ? railLabel : label).split(/\s+/).filter(w => w !== "").slice(0, 2)
    readonly property bool hasMark: iconName !== "" || glyph !== "" || iconSource != "" || dotColor.a > 0
    readonly property string railCount: {
        const n = Number(count.replace(/[\s,.]/g, ""));
        if (count === "" || isNaN(n) || n <= 9999) return count;
        return (n / 1000).toFixed(1).replace(/\.0$/, "") + "k";
    }
    // A share under its server: the icon and the label move right by `indent` px
    property int indent: 0
    // A small dot on the corner of the icon (a full trash)
    property bool badge: false
    // The label is dimmed (a device that is not mounted)
    property bool dim: false
    // A button or two at the right end of the row (eject); hidden on a rail
    property alias trailing: trailingRow.data
    // Files can be dropped on the row: `dropped(drop)` (DragEvent; the row accepts it), `dropHover` while one is over it
    property bool dropEnabled: false
    readonly property bool dropHover: dropArea.containsDrag
    // The row can be picked up and moved inside its section: after a few pixels of vertical movement `reorderStarted()`,
    // then `reorderMoved(yInContent, yInSidebar)` (positions of the pointer in the scrolling content / in the sidebar),
    // `reorderFinished()` on release, `reorderCanceled()`. `dragging` dims the row, `insertMark` (-1 a line on its top edge,
    // 1 on its bottom edge, 0 none) shows where the picked row would land.
    property bool reorderable: false
    property bool dragging: false
    property int insertMark: 0
    signal clicked()
    signal contextRequested(real x, real y)
    signal dropped(var drop)
    signal reorderStarted()
    signal reorderMoved(real yInContent, real yInSidebar)
    signal reorderFinished()
    signal reorderCanceled()

    width: parent ? parent.width : 0
    height: rail ? FiliTheme.sideFoldedRowHeight + (named && railWords.length > 1 ? 12 : 0) : FiliTheme.sideRowHeight + 4
    activeFocusOnTab: true
    opacity: dragging ? 0.35 : 1
    Accessible.role: Accessible.ListItem
    Accessible.name: label
    Accessible.selected: selected
    Keys.onReturnPressed: { FiliHost.keyboard(); r.clicked(); }
    Keys.onEnterPressed: { FiliHost.keyboard(); r.clicked(); }
    Keys.onSpacePressed: { FiliHost.keyboard(); r.clicked(); }

    Rectangle {
        id: bg
        visible: !r.rail
        anchors { fill: parent; topMargin: 1; bottomMargin: 1; leftMargin: FiliTheme.space2 + 2; rightMargin: FiliTheme.space2 + 2 }
        radius: FiliTheme.radiusControl
        color: r.selected ? (area.containsMouse ? FiliTheme.selectionHover : FiliTheme.selection) : area.containsMouse || r.dropHover ? FiliTheme.hoverFill : "transparent"
        border.width: r.dropHover ? 1 : 0
        border.color: FiliTheme.accentColor
        FocusRing { gap: 0; shown: r.activeFocus || r.cursor }
    }
    Item {
        id: icon
        visible: !r.rail
        x: FiliTheme.margin + r.indent
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        FiliIcon {
            visible: r.iconName !== ""
            anchors.centerIn: parent
            name: r.iconName
            size: 16
            color: FiliTheme.accentColor
        }
        Rectangle {
            visible: r.iconName === "" && r.glyph === "" && r.dotColor.a > 0
            anchors.centerIn: parent
            width: 10
            height: 10
            radius: 5
            color: r.dotColor
        }
        Text {
            visible: r.iconName === "" && r.glyph !== ""
            anchors.centerIn: parent
            text: r.glyph
            font.family: FiliTheme.icons
            font.pixelSize: 16
            color: FiliTheme.accentColor
        }
        Image {
            visible: r.iconName === "" && r.glyph === "" && r.iconSource != ""
            anchors.fill: parent
            sourceSize: Qt.size(32, 32)
            source: r.iconSource
        }
    }
    Text {
        visible: !r.rail
        anchors { left: icon.right; leftMargin: FiliTheme.space2 + 2; right: countText.visible ? countText.left : trailingRow.width > 0 ? trailingRow.left : parent.right; rightMargin: FiliTheme.space2 + 2; verticalCenter: parent.verticalCenter }
        opacity: r.dim ? 0.6 : 1
        text: r.label
        elide: Text.ElideRight
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.size
        color: FiliTheme.text
    }
    Text {
        id: countText
        visible: !r.rail && r.count !== ""
        anchors { right: trailingRow.width > 0 ? trailingRow.left : parent.right; rightMargin: trailingRow.width > 0 ? FiliTheme.space1 : FiliTheme.space2 + 2 + FiliTheme.space2; verticalCenter: parent.verticalCenter }
        text: r.count
        font.family: FiliTheme.mono
        font.pixelSize: FiliTheme.sizeSmall
        color: FiliTheme.textSecondary
    }
    // Folded form: a vertical tab of the rail
    Item {
        visible: r.rail
        anchors.fill: parent
        Rectangle {
            anchors.fill: parent
            color: r.selected ? (area.containsMouse ? FiliTheme.selectionHover : FiliTheme.selection) : area.containsMouse ? FiliTheme.hoverFill : "transparent"
        }
        // One pixel on the whole height of the tab, like the mark of the focused window in the taskbar
        Rectangle {
            visible: r.selected
            width: 1
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            color: FiliTheme.accentColor
        }
        FocusRing { gap: 0; shown: r.activeFocus || r.cursor }
        Item {
            id: railMark
            width: 18
            height: 18
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: r.named ? 8 : r.railCount !== "" || r.railDot.a > 0 ? 8 : 16 }
            FiliIcon {
                visible: r.iconName !== ""
                anchors.centerIn: parent
                name: r.iconName
                size: 18
                color: FiliTheme.accentColor
            }
            Text {
                visible: r.iconName === "" && r.glyph !== ""
                anchors.centerIn: parent
                text: r.glyph
                font.family: FiliTheme.icons
                font.pixelSize: 18
                color: FiliTheme.accentColor
            }
            Image {
                visible: r.iconName === "" && r.glyph === "" && r.iconSource != ""
                anchors.fill: parent
                sourceSize: Qt.size(36, 36)
                source: r.iconSource
            }
            Rectangle {
                visible: r.iconName === "" && r.glyph === "" && r.iconSource == "" && r.dotColor.a > 0
                anchors.centerIn: parent
                width: 12
                height: 12
                radius: 6
                color: r.dotColor
            }
            // No mark at all: the first letter of the label in a disc, so that the row never disappears
            Rectangle {
                visible: r.badge
                x: parent.width - 6
                y: -1
                width: 7
                height: 7
                radius: 3.5
                color: FiliTheme.accentBright
                border.width: FiliTheme.borderWidth
                border.color: FiliTheme.backgroundDeep
            }
            Rectangle {
                visible: !r.hasMark
                anchors.fill: parent
                radius: 9
                color: FiliTheme.surfaceActive
                Text {
                    anchors.centerIn: parent
                    text: r.label.charAt(0).toUpperCase()
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                    font.weight: FiliTheme.weightAccent
                    color: r.selected ? FiliTheme.text : FiliTheme.textSecondary
                }
            }
        }
        Rectangle {
            visible: r.railDot.a > 0 && (r.named || r.railCount === "")
            x: r.named ? railMark.x + railMark.width - 3 : (parent.width - width) / 2
            y: r.named ? railMark.y + railMark.height - 5 : parent.height - height - 10
            width: 8
            height: 8
            radius: 4
            color: r.railDot
        }
        Rectangle {
            visible: r.unread
            x: railMark.x + railMark.width - 3
            y: railMark.y - 3
            width: 8
            height: 8
            radius: 4
            color: FiliTheme.accentColor
        }
        // The name under the icon
        Column {
            visible: r.named
            anchors { left: parent.left; right: parent.right; leftMargin: 3; rightMargin: 3; bottom: parent.bottom; bottomMargin: 5 }
            Repeater {
                model: r.named ? r.railWords : []
                Text {
                    required property string modelData
                    width: parent.width
                    height: 12
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: modelData
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeLabel
                    color: r.selected ? FiliTheme.text : FiliTheme.textSecondary
                }
            }
        }
        Text {
            visible: !r.named && r.railCount !== ""
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
            width: Math.min(implicitWidth, parent.width - 2 * FiliTheme.space1)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: r.railCount
            font.family: FiliTheme.mono
            font.pixelSize: FiliTheme.sizeSmall
            color: FiliTheme.textSecondary
        }
    }
    // The badge on the corner of the icon (full form)
    Rectangle {
        visible: r.badge && !r.rail
        x: icon.x + icon.width - 6
        y: icon.y - 1
        width: 7
        height: 7
        radius: 3.5
        color: FiliTheme.accentBright
        border.width: FiliTheme.borderWidth
        border.color: r.selected ? Qt.tint(FiliTheme.backgroundDeep, FiliTheme.selection) : FiliTheme.backgroundDeep
    }
    Row {
        id: trailingRow
        visible: !r.rail
        z: 2
        anchors { right: parent.right; rightMargin: FiliTheme.space2 + 2 + FiliTheme.space1; verticalCenter: parent.verticalCenter }
        spacing: FiliTheme.space1
    }
    DropArea {
        id: dropArea
        anchors.fill: parent
        enabled: r.dropEnabled
        onDropped: d => { r.dropped(d); d.acceptProposedAction(); }
    }
    // Where the picked row would land: a line on the edge it would be inserted against
    Rectangle {
        visible: r.insertMark !== 0
        z: 3
        height: 2
        radius: 1
        color: FiliTheme.accentColor
        anchors { left: parent.left; right: parent.right; top: r.insertMark < 0 ? parent.top : undefined; bottom: r.insertMark > 0 ? parent.bottom : undefined }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property bool reordering: false
        property bool wasDragged: false
        property real pressY: 0
        preventStealing: reordering
        cursorShape: reordering ? Qt.ClosedHandCursor : Qt.ArrowCursor
        onPressed: e => {
            reordering = false;
            wasDragged = false;
            pressY = area.mapToItem(null, e.x, e.y).y;
        }
        onPositionChanged: e => {
            if (!pressed || !r.reorderable)
                return;
            if (!reordering && Math.abs(area.mapToItem(null, e.x, e.y).y - pressY) > 6) {
                reordering = true;
                r.reorderStarted();
            }
            if (reordering) {
                const host = r.sidebar;
                r.reorderMoved(area.mapToItem(host ? host.flick.contentItem : null, e.x, e.y).y, area.mapToItem(host, e.x, e.y).y);
            }
        }
        onReleased: {
            if (reordering) {
                wasDragged = true;
                reordering = false;
                r.reorderFinished();
            }
        }
        onCanceled: {
            if (reordering) {
                reordering = false;
                r.reorderCanceled();
            }
        }
        onEntered: if (r.rail) { const w = r.Window.window; if (w && w.showTip) w.showTip(r, r.named && r.count !== "" ? r.label + "  " + r.count : r.label); }
        onExited: if (r.rail) { const w = r.Window.window; if (w && w.hideTip) w.hideTip(r); }
        onClicked: e => {
            // The release that ends a drag is not a click
            if (wasDragged) {
                wasDragged = false;
                return;
            }
            if (e.button === Qt.RightButton) {
                const p = area.mapToItem(null, e.x, e.y);
                r.contextRequested(p.x, p.y);
            } else {
                FiliHost.backend && (FiliHost.backend.keyNav = false);
                r.clicked();
            }
        }
    }
}
