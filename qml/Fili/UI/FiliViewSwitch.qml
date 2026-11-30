// Segmented switch of a header: n segments in a `surface` capsule without a frame, the active one on `surfaceHover` with
// its pictogram in `text` (no accent: the current mode is a state, not a call to act). By default two segments, list and
// grid, with drawn pictograms (three bars, four squares: no icon font): `chose("list" | "grid")`. `modes` gives another set: [{ key, icon, tip }] (`icon`: the name of a FiliIcon), such as where
// the reader goes in a mail window (automatic, right, below); `chose(key)` is emitted and the owner sets `mode`. On the accent
// band of a header that waits for the user, `accented` with `ink` (the text colour of the band) draws the capsule in tints of it.
// Reachable with Tab; Left/Right (or Space) change the mode.
// `compact` (a narrow header): one segment only, the current mode with a ▾, and a click (or Enter, Space, Down) opens the list
// of the modes under it, drawn over the whole window (as FiliSelect); Up/Down move in it, Enter or a click chooses, Esc closes.
import QtQuick
import QtQuick.Window

Rectangle {
    id: sw
    property string mode: "list"
    // null: list and grid; otherwise [{ key, icon, tip }, …]
    property var modes: null
    property bool accented: false
    property color ink: FiliTheme.text
    property bool compact: false
    signal chose(string mode)
    // Compact: the list of the modes is open, and its keyboard cursor
    property bool opened: false
    property int cursor: -1
    property point origin: Qt.point(0, 0)
    readonly property int currentIndex: items.findIndex(x => x.key === mode)
    function open() {
        cursor = Math.max(0, currentIndex);
        origin = sw.mapToItem(pop, 0, sw.height + 2);
        opened = true;
        forceActiveFocus();
    }

    readonly property var items: modes ?? [{ key: "list", tip: "View as list" }, { key: "grid", tip: "View as icons" }]
    readonly property int segmentWidth: 30

    implicitWidth: (compact ? segmentWidth + 12 : items.length * segmentWidth) + 2 * FiliTheme.space1 + 2
    implicitHeight: 30
    radius: 8
    color: accented ? FiliTheme.alpha(ink, 0.12) : FiliTheme.surface
    border.width: accented ? FiliTheme.borderWidth : 0
    border.color: FiliTheme.alpha(ink, 0.3)
    activeFocusOnTab: true
    Accessible.role: Accessible.RadioButton
    Accessible.name: items.find(i => i.key === mode)?.tip ?? mode
    function step(d) {
        const i = items.findIndex(x => x.key === mode);
        pick(items[Math.max(0, Math.min(items.length - 1, i + d))].key);
    }
    Keys.onPressed: e => {
        FiliHost.keyboard();
        if (sw.opened) {
            if (e.key === Qt.Key_Up)
                sw.cursor = Math.max(0, sw.cursor - 1);
            else if (e.key === Qt.Key_Down)
                sw.cursor = Math.min(sw.items.length - 1, sw.cursor + 1);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space)
                sw.pick(sw.items[sw.cursor].key);
            else if (e.key === Qt.Key_Escape)
                sw.opened = false;
            else
                return;
        } else if (sw.compact && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space || e.key === Qt.Key_Down)) {
            sw.open();
        } else if (e.key === Qt.Key_Left) {
            sw.step(-1);
        } else if (e.key === Qt.Key_Right) {
            sw.step(1);
        } else if (e.key === Qt.Key_Space) {
            sw.pick(sw.items[(sw.currentIndex + 1) % sw.items.length].key);
        } else {
            return;
        }
        e.accepted = true;
    }
    // A choice: by the mouse (the segments, the list) or by the keys (Keys.onPressed has already said the keyboard is in use)
    function pick(m) {
        opened = false;
        if (m !== mode)
            chose(m);
    }
    onCompactChanged: opened = false
    FocusRing { gap: 2 }

    Repeater {
        model: sw.items
        Rectangle {
            id: seg
            required property var modelData
            required property int index
            readonly property bool on: sw.mode === modelData.key
            // Compact: only the current mode, wider for its ▾
            visible: !sw.compact || on
            x: sw.compact ? FiliTheme.space1 : FiliTheme.space1 + index * sw.segmentWidth
            anchors.verticalCenter: parent.verticalCenter
            width: sw.compact ? sw.segmentWidth + 12 : sw.segmentWidth
            height: 22
            radius: FiliTheme.radiusControl
            color: on || area.containsMouse ? (sw.accented ? FiliTheme.alpha(sw.ink, 0.2) : FiliTheme.surfaceHover) : "transparent"
            readonly property color tint: sw.accented ? sw.ink : on ? FiliTheme.text : FiliTheme.textSecondary
            Accessible.role: Accessible.Button
            Accessible.name: modelData.tip ?? modelData.key
            // The pictograms of the default pair
            Item {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: sw.compact ? -6 : 0
                width: 14
                height: 12
                visible: !seg.modelData.icon
                Repeater {
                    model: seg.modelData.key === "list" ? 3 : seg.modelData.key === "grid" ? 4 : 0
                    Rectangle {
                        required property int index
                        readonly property bool list: seg.modelData.key === "list"
                        x: list ? 0 : (index % 2) * 8
                        y: list ? index * 5 : Math.floor(index / 2) * 7
                        width: list ? 14 : 6
                        height: list ? 2 : 5
                        radius: 1
                        color: seg.tint
                    }
                }
            }
            FiliIcon {
                visible: !!seg.modelData.icon
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: sw.compact ? -6 : 0
                name: seg.modelData.icon ?? ""
                size: 14
                color: seg.tint
            }
            Text {
                visible: sw.compact
                anchors { right: parent.right; rightMargin: FiliTheme.space1 + 2; verticalCenter: parent.verticalCenter }
                text: "▾"
                font.pixelSize: FiliTheme.sizeSmall
                color: seg.tint
            }
            // The hover label is drawn by the window (showTip / hideTip), like FiliIconButton's
            Timer {
                id: tipTimer
                interval: 450
                onTriggered: {
                    const w = seg.Window.window;
                    if (w && w.showTip && seg.modelData.tip)
                        w.showTip(seg, seg.modelData.tip);
                }
            }
            function hideTip() {
                tipTimer.stop();
                const w = seg.Window.window;
                if (w && w.hideTip)
                    w.hideTip(seg);
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                onContainsMouseChanged: containsMouse ? tipTimer.restart() : seg.hideTip()
                onPressed: seg.hideTip()
                onClicked: {
                    FiliHost.backend && (FiliHost.backend.keyNav = false);
                    if (sw.compact)
                        sw.opened ? sw.opened = false : sw.open();
                    else
                        sw.pick(seg.modelData.key);
                }
            }
        }
    }
    // Compact: the list of the modes and the catcher of the clicks outside it, over the whole window
    Item {
        id: pop
        visible: sw.opened
        parent: sw.Window.window ? sw.Window.window.contentItem : sw
        anchors.fill: parent
        z: 1000
        MouseArea {
            anchors.fill: parent
            onClicked: sw.opened = false
        }
        // Width of the longest label, for the width of the list
        Column {
            id: measure
            visible: false
            Repeater {
                model: sw.items
                Text {
                    required property var modelData
                    text: modelData.tip ?? modelData.key
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeList
                    font.weight: FiliTheme.weightAccent
                }
            }
        }
        Rectangle {
            x: Math.min(sw.origin.x, pop.width - width - FiliTheme.space1)
            y: sw.origin.y
            width: Math.max(160, Math.min(320, 2 * FiliTheme.space2 + 14 + FiliTheme.space2 + measure.width + 4)) + 2 * FiliTheme.space1
            height: rows.height + 2 * FiliTheme.space1
            radius: FiliTheme.radiusControl
            color: FiliTheme.surface
            border.width: FiliTheme.borderWidth
            border.color: FiliTheme.border
            Column {
                id: rows
                x: FiliTheme.space1
                y: FiliTheme.space1
                width: parent.width - 2 * FiliTheme.space1
                Repeater {
                    model: sw.items
                    Rectangle {
                        id: entry
                        required property var modelData
                        required property int index
                        readonly property bool on: sw.mode === modelData.key
                        width: rows.width
                        height: 26
                        radius: FiliTheme.radiusControl
                        color: index === sw.cursor || entryArea.containsMouse ? FiliTheme.surfaceHover : "transparent"
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: entryLabel.text
                        FiliIcon {
                            id: entryIcon
                            visible: !!entry.modelData.icon
                            x: FiliTheme.space2
                            anchors.verticalCenter: parent.verticalCenter
                            name: entry.modelData.icon ?? ""
                            size: 14
                            color: entry.on ? FiliTheme.text : FiliTheme.textSecondary
                        }
                        Text {
                            id: entryLabel
                            anchors { left: parent.left; leftMargin: 2 * FiliTheme.space2 + 14; right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                            text: entry.modelData.tip ?? entry.modelData.key
                            elide: Text.ElideRight
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.sizeList
                            font.weight: entry.on ? FiliTheme.weightAccent : Font.Normal
                            color: FiliTheme.text
                        }
                        MouseArea {
                            id: entryArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                FiliHost.backend && (FiliHost.backend.keyNav = false);
                                sw.pick(entry.modelData.key);
                            }
                        }
                    }
                }
            }
        }
    }
}
