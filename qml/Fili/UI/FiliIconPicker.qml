// Choose one of the kit's line icons (every FiliIcon, not a short list): a card under the item, a search field on top, the icons
// in a scrolling grid below, the name of the icon under the pointer (or the highlighted one) at the bottom. Typing filters by
// name ("arrow", "folder"); Up / Down / Left / Right move the highlight, Return takes it (or the first match), Esc or a click
// elsewhere closes. `resettable` adds "Default Icon", answered as `picked("")`: back to the item's own icon.
// Put it over the content of the window (anchors.fill) and call `open(x, y, current)` with window coordinates.
import QtQuick

Item {
    id: picker
    // The icon the item has now, marked in the grid ("" none)
    property string current: ""
    property bool resettable: true
    // What the answer belongs to, given back by the owner
    property var target: null
    signal picked(string name)
    signal closed()

    visible: false
    anchors.fill: parent
    focus: visible
    z: 100

    FiliIcon { id: probe; visible: false }
    // Every icon of the kit, by name
    readonly property var names: Object.keys(probe.paths).sort()
    // The icons whose name holds every word typed
    readonly property var shown: {
        const words = field.text.trim().toLowerCase().split(/[\s-]+/).filter(w => w !== "");
        return words.length === 0 ? names : names.filter(n => words.every(w => n.indexOf(w) >= 0));
    }
    property int highlighted: -1
    onShownChanged: highlighted = shown.length > 0 && field.text.trim() !== "" ? 0 : shown.indexOf(current)

    readonly property int columns: 8
    readonly property int cell: 32
    readonly property int rows: 7
    readonly property int cardWidth: columns * cell + 2 * FiliTheme.space2 + FiliTheme.space3

    function open(x, y, now) {
        current = now || "";
        field.text = "";
        highlighted = shown.indexOf(current);
        card.x = Math.max(FiliTheme.space1, Math.min(x, width - cardWidth - FiliTheme.space1));
        card.wanted = y;
        visible = true;
        grid.positionViewAtIndex(Math.max(0, highlighted), GridView.Contain);
        field.focusField();
    }
    function close() {
        if (!visible)
            return;
        visible = false;
        closed();
    }
    function take(name) {
        picked(name);
        close();
    }
    function move(by) {
        if (shown.length === 0)
            return;
        highlighted = highlighted < 0 ? 0 : Math.max(0, Math.min(shown.length - 1, highlighted + by));
        grid.positionViewAtIndex(highlighted, GridView.Contain);
    }

    Keys.onEscapePressed: close()
    Keys.onUpPressed: move(-columns)
    Keys.onDownPressed: move(columns)
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: picker.close()
        onWheel: w => w.accepted = true
    }

    Rectangle {
        id: card
        property real wanted: 0
        width: picker.cardWidth
        height: col.implicitHeight + 2 * FiliTheme.space2
        y: Math.max(FiliTheme.space1, Math.min(wanted, picker.height - height - FiliTheme.space1))
        radius: FiliTheme.radiusControl + 2
        color: FiliTheme.surface
        border.width: FiliTheme.borderWidth
        border.color: FiliTheme.border
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: FiliTheme.space2 }
            spacing: FiliTheme.space2
            FiliTextField {
                id: field
                width: parent.width
                height: 28
                placeholder: FiliHost.tr("Search icons…")
                onAccepted: {
                    if (picker.highlighted >= 0 && picker.highlighted < picker.shown.length)
                        picker.take(picker.shown[picker.highlighted]);
                    else if (picker.shown.length > 0)
                        picker.take(picker.shown[0]);
                }
                // Left / Right move in the grid once the field is empty (in a word they move the cursor)
                Keys.onLeftPressed: e => { if (field.text === "") picker.move(-1); else e.accepted = false; }
                Keys.onRightPressed: e => { if (field.text === "") picker.move(1); else e.accepted = false; }
            }
            Item {
                width: parent.width
                height: picker.rows * picker.cell
                GridView {
                    id: grid
                    width: picker.columns * picker.cell
                    height: parent.height
                    cellWidth: picker.cell
                    cellHeight: picker.cell
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: picker.shown
                    KineticScroll {}
                    delegate: Rectangle {
                        id: cellItem
                        required property string modelData
                        required property int index
                        readonly property bool isCurrent: modelData === picker.current
                        width: picker.cell
                        height: picker.cell
                        radius: FiliTheme.radiusControl
                        color: isCurrent ? FiliTheme.selection : hover.hovered || index === picker.highlighted ? FiliTheme.hoverFill : "transparent"
                        border.width: index === picker.highlighted ? 1 : 0
                        border.color: FiliTheme.accentColor
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData
                        HoverHandler { id: hover; onHoveredChanged: if (hovered) picker.hoveredName = cellItem.modelData; else if (picker.hoveredName === cellItem.modelData) picker.hoveredName = "" }
                        FiliIcon {
                            anchors.centerIn: parent
                            name: cellItem.modelData
                            size: 18
                            color: cellItem.isCurrent ? FiliTheme.text : FiliTheme.textSecondary
                        }
                        MouseArea { anchors.fill: parent; onClicked: picker.take(cellItem.modelData) }
                    }
                }
                FiliScrollBar { flick: grid; anchors { top: grid.top; bottom: grid.bottom; left: grid.right } }
                Text {
                    visible: picker.shown.length === 0
                    anchors.centerIn: parent
                    width: parent.width - 2 * FiliTheme.space3
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: FiliHost.tr("No icon matches")
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                    color: FiliTheme.muted
                }
            }
            Item {
                width: parent.width
                height: 24
                Text {
                    anchors { left: parent.left; leftMargin: FiliTheme.space1; right: reset.visible ? reset.left : parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                    text: picker.hoveredName !== "" ? picker.hoveredName : picker.highlighted >= 0 && picker.highlighted < picker.shown.length ? picker.shown[picker.highlighted] : FiliHost.tr("%1 icons").arg(picker.shown.length)
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                    color: FiliTheme.textSecondary
                }
                FiliButton {
                    id: reset
                    visible: picker.resettable
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: Math.min(implicitWidth, parent.width / 2)
                    height: 24
                    label: FiliHost.tr("Default Icon")
                    onClicked: picker.take("")
                }
            }
        }
    }
    property string hoveredName: ""
    onVisibleChanged: if (!visible) hoveredName = ""
}
