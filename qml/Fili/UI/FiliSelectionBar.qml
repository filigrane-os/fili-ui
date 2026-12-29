// The bar over a selection of text in FiliBlockEditor: the kind of the block (turn into another), the marks of
// Markdown, colours and styles (Fili Layout), links, case, clear formatting and the rest of the commands. It never takes the keyboard: the selection
// stays under it. Only what a Markdown file can hold is offered (no underline, no subscript).
import QtQuick

Rectangle {
    id: bar
    // Name of the kind of the block, and the marks around the selection
    property string kind: ""
    property var active: []
    property var tooltip: null
    // `item`: the button pressed, to open a list under it
    signal picked(string id, Item item)

    readonly property var buttons: [
        { id: "turn", tip: FiliHost.tr("Turn Into"), chevron: true },
        { separator: true },
        { id: "mark:**", text: "B", tip: FiliHost.tr("Bold"), hint: "Ctrl+B", bold: true },
        { id: "mark:_", text: "I", tip: FiliHost.tr("Italic"), hint: "Ctrl+I", italic: true },
        { id: "mark:~~", text: "S", tip: FiliHost.tr("Strikethrough"), strike: true },
        { id: "mark:==", text: "A", tip: FiliHost.tr("Highlight"), highlight: true },
        { id: "mark:`", text: "<>", tip: FiliHost.tr("Inline Code"), hint: "Ctrl+E", mono: true },
        { id: "colour", icon: "palette", tip: FiliHost.tr("Text Colour") },
        { id: "style", icon: "type", tip: FiliHost.tr("Style") },
        { separator: true },
        { id: "link", icon: "link", tip: FiliHost.tr("Add Link") },
        { id: "note-link", text: "[[ ]]", tip: FiliHost.tr("Link to a Note"), mono: true },
        { separator: true },
        { id: "case", text: "Aa", tip: FiliHost.tr("Change Case") },
        { id: "clear", icon: "eraser", tip: FiliHost.tr("Clear Formatting") },
        { id: "more", icon: "more", tip: FiliHost.tr("More") }
    ]
    // The button of a command, for the tests
    function button(id) {
        for (let i = 0; i < repeater.count; i++)
            if (repeater.itemAt(i).modelData.id === id)
                return repeater.itemAt(i);
        return null;
    }

    width: row.width + 2 * FiliTheme.space1
    height: 28 + 2 * FiliTheme.space1
    radius: FiliTheme.radiusControl
    color: FiliTheme.surface
    border.color: FiliTheme.border
    border.width: FiliTheme.borderWidth
    z: 90

    // A click between two buttons stays here
    MouseArea { anchors.fill: parent }

    Row {
        id: row
        x: FiliTheme.space1
        y: FiliTheme.space1
        Repeater {
            id: repeater
            model: bar.buttons
            delegate: Item {
                id: cell
                required property var modelData
                readonly property bool separator: modelData.separator === true
                readonly property bool on: bar.active.indexOf(modelData.id) >= 0
                width: separator ? 2 * FiliTheme.space1 + FiliTheme.borderWidth : Math.max(28, content.width + 2 * FiliTheme.space2)
                height: 28
                Rectangle {
                    visible: cell.separator
                    anchors.centerIn: parent
                    width: FiliTheme.borderWidth
                    height: 16
                    color: FiliTheme.border
                }
                Rectangle {
                    visible: !cell.separator
                    anchors.fill: parent
                    radius: FiliTheme.radiusMark
                    color: cell.on || area.containsMouse ? FiliTheme.selection : "transparent"
                }
                Row {
                    id: content
                    visible: !cell.separator
                    anchors.centerIn: parent
                    spacing: FiliTheme.space1
                    Rectangle {
                        visible: text.length > 0
                        readonly property string text: cell.modelData.id === "turn" ? bar.kind : cell.modelData.text || ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: label.width + (cell.modelData.highlight ? FiliTheme.space1 : 0)
                        height: label.height
                        radius: FiliTheme.radiusMark
                        color: cell.modelData.highlight ? FiliTheme.alpha(FiliTheme.yellow, 0.4) : "transparent"
                        Text {
                            id: label
                            anchors.centerIn: parent
                            text: parent.text
                            textFormat: Text.PlainText
                            color: cell.on ? FiliTheme.accentColor : FiliTheme.text
                            font.family: cell.modelData.mono ? FiliTheme.mono : FiliTheme.font
                            font.pixelSize: cell.modelData.mono ? FiliTheme.sizeSmall : FiliTheme.size
                            font.bold: cell.modelData.bold === true
                            font.italic: cell.modelData.italic === true
                            font.strikeout: cell.modelData.strike === true
                        }
                    }
                    FiliIcon {
                        visible: !!cell.modelData.icon
                        anchors.verticalCenter: parent.verticalCenter
                        name: cell.modelData.icon || ""
                        size: 16
                        color: cell.on ? FiliTheme.accentColor : FiliTheme.text
                    }
                    FiliIcon {
                        visible: cell.modelData.chevron === true
                        anchors.verticalCenter: parent.verticalCenter
                        name: "chevron-down"
                        size: 12
                        color: FiliTheme.muted
                    }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    enabled: !cell.separator
                    hoverEnabled: true
                    onContainsMouseChanged: {
                        if (!bar.tooltip)
                            return;
                        if (containsMouse)
                            bar.tooltip.show(cell, { title: cell.modelData.tip, hint: cell.modelData.hint || "" });
                        else
                            bar.tooltip.hide(cell);
                    }
                    onClicked: {
                        if (bar.tooltip)
                            bar.tooltip.hide(cell);
                        bar.picked(cell.modelData.id, cell);
                    }
                }
            }
        }
    }
}
