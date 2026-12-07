// The "/" menu: typed at the start of an empty block, it lists the kinds of block, filtered by the letters typed after
// the slash. Up/Down and Enter (or Tab) are sent here by the editor while it is open; Esc closes it. The same menu lists
// the notes after "[[" (`all` given by the editor). An entry may name a `group`: a title is drawn over the first of
// each. The list scrolls past `maxHeight`.
import QtQuick

Rectangle {
    id: menu
    // Block being typed in, and the letters after the slash
    property int index: -1
    property string query: ""
    property int current: 0
    signal picked(var item)

    property int limit: 40
    property int maxHeight: 320
    readonly property var kinds: [
        { id: "text", label: FiliHost.tr("Text"), hint: "", spec: { kind: "para" } },
        { id: "h1", label: FiliHost.tr("Heading 1"), hint: "#", spec: { kind: "heading", level: 1 } },
        { id: "h2", label: FiliHost.tr("Heading 2"), hint: "##", spec: { kind: "heading", level: 2 } },
        { id: "h3", label: FiliHost.tr("Heading 3"), hint: "###", spec: { kind: "heading", level: 3 } },
        { id: "bullet", label: FiliHost.tr("Bulleted List"), hint: "-", spec: { kind: "bullet", marker: "-" } },
        { id: "number", label: FiliHost.tr("Numbered List"), hint: "1.", spec: { kind: "number", marker: ".", number: 1 } },
        { id: "todo", label: FiliHost.tr("To-do List"), hint: "[]", spec: { kind: "todo", marker: "-", checked: false } },
        { id: "quote", label: FiliHost.tr("Quote"), hint: ">", spec: { kind: "quote" } },
        { id: "callout", label: FiliHost.tr("Callout"), hint: "> [!]", spec: { kind: "callout", lang: "note", title: "" } },
        { id: "code", label: FiliHost.tr("Code"), hint: "```", spec: { kind: "code", fence: "```" } },
        { id: "table", label: FiliHost.tr("Table"), hint: "", spec: { kind: "table" } },
        { id: "divider", label: FiliHost.tr("Divider"), hint: "---", spec: { kind: "rule" } },
        { id: "property", label: FiliHost.tr("Property"), hint: "Ctrl+;", spec: {} }
    ]
    property var all: kinds
    readonly property var items: {
        const q = query.toLowerCase();
        return all.filter(it => q === "" || it.label.toLowerCase().indexOf(q) >= 0 || it.id.indexOf(q) === 0).slice(0, limit);
    }
    onItemsChanged: { current = 0; view.contentY = 0; }
    readonly property bool open: visible && items.length > 0

    function grouped(i) {
        const g = items[i].group || "";
        return g !== "" && (i === 0 || (items[i - 1].group || "") !== g);
    }
    function step(delta) {
        if (items.length === 0)
            return;
        current = (current + delta + items.length) % items.length;
        const row = repeater.itemAt(current);
        if (!row)
            return;
        if (row.y < view.contentY)
            view.contentY = row.y;
        else if (row.y + row.height > view.contentY + view.height)
            view.contentY = row.y + row.height - view.height;
    }
    function pick() {
        if (items.length > 0)
            picked(items[current]);
    }

    width: 240
    height: view.height + 2 * FiliTheme.space1
    radius: FiliTheme.radiusControl
    color: FiliTheme.surface
    border.color: FiliTheme.border
    border.width: FiliTheme.borderWidth
    z: 100
    opacity: items.length > 0 ? 1 : 0

    Flickable {
        id: view
        x: FiliTheme.space1
        y: FiliTheme.space1
        width: parent.width - 2 * FiliTheme.space1
        height: Math.min(list.height, menu.maxHeight)
        contentHeight: list.height
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        KineticScroll {}
        Column {
            id: list
            width: view.width
            Repeater {
                id: repeater
                model: menu.items
                delegate: Column {
                    id: line
                    required property var modelData
                    required property int index
                    width: list.width
                    Text {
                        visible: menu.grouped(line.index)
                        width: parent.width
                        height: visible ? 22 : 0
                        leftPadding: FiliTheme.space2
                        verticalAlignment: Text.AlignBottom
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: line.modelData.group || ""
                        color: FiliTheme.muted
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                    }
                    Rectangle {
                        width: parent.width
                        height: 28
                        radius: FiliTheme.radiusMark
                        color: line.index === menu.current ? FiliTheme.selection : "transparent"
                        Text {
                            id: label
                            anchors.left: parent.left
                            anchors.leftMargin: FiliTheme.space2
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, parent.width - 2 * FiliTheme.space2 - (hint.text !== "" ? hint.width + FiliTheme.space2 : 0))
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: line.modelData.label
                            color: FiliTheme.text
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                        }
                        Text {
                            id: hint
                            anchors.right: parent.right
                            // Clear of the scroll bar
                            anchors.rightMargin: view.interactive ? FiliTheme.space3 : FiliTheme.space2
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, parent.width * 0.4)
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: line.modelData.hint || ""
                            color: FiliTheme.muted
                            font.family: FiliTheme.mono
                            font.pixelSize: FiliTheme.sizeSmall
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            // Not on entering: a list that scrolls under a still pointer keeps the row of the keyboard
                            onPositionChanged: menu.current = line.index
                            onClicked: menu.picked(line.modelData)
                        }
                    }
                }
            }
        }
    }
    FiliScrollBar {
        flick: view
        anchors { top: view.top; bottom: view.bottom; right: view.right }
    }
}
