// The values of a select, a status or a list, chosen from the ones that exist or typed as new: a card under the cell or
// the field, a search that also creates, each option as its pill and, behind "…", its colour. Several may be chosen
// (`multi`), each change said at once (`picked`). Enter takes the first match (or creates), Esc or a click elsewhere closes.
import QtQuick

Item {
    id: picker
    // [{name, color}]
    property var options: []
    property var chosen: []
    property bool multi: false
    property bool dot: false
    // The colours of the options may be changed, and the options forgotten
    property bool editable: true
    // The option whose colours are shown
    property string colouring: ""
    // What the answer belongs to, given back by the owner
    property var target: null
    signal picked(var values)
    // `color` "" for an option made now
    signal optionChanged(string name, string color)
    signal optionRemoved(string name)
    signal closed()

    visible: false
    anchors.fill: parent
    focus: visible
    z: 100

    readonly property int cardWidth: 240
    function open(x, y, list, values) {
        options = list.slice();
        chosen = values.slice();
        colouring = "";
        field.text = "";
        card.x = Math.max(FiliTheme.space1, Math.min(x, width - cardWidth - FiliTheme.space1));
        card.wanted = y;
        visible = true;
        field.focusField();
    }
    function close() {
        if (!visible)
            return;
        visible = false;
        closed();
    }
    readonly property var shown: {
        const q = field.text.trim().toLowerCase();
        return q === "" ? options : options.filter(o => o.name.toLowerCase().indexOf(q) >= 0);
    }
    readonly property bool creatable: field.text.trim() !== "" && !options.some(o => o.name.toLowerCase() === field.text.trim().toLowerCase())

    function take(name) {
        if (multi) {
            chosen = chosen.indexOf(name) >= 0 ? chosen.filter(v => v !== name) : chosen.concat([name]);
            picked(chosen);
        } else {
            chosen = chosen.indexOf(name) >= 0 ? [] : [name];
            picked(chosen);
            close();
        }
    }
    function create() {
        const name = field.text.trim();
        if (name === "")
            return;
        options = options.concat([{ name: name, color: "" }]);
        optionChanged(name, "");
        field.text = "";
        take(name);
    }
    function colour(name, color) {
        options = options.map(o => o.name === name ? { name: name, color: color } : o);
        colouring = "";
        optionChanged(name, color);
    }
    function forget(name) {
        options = options.filter(o => o.name !== name);
        colouring = "";
        optionRemoved(name);
    }

    Keys.onEscapePressed: close()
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
            spacing: FiliTheme.space1
            FiliTextField {
                id: field
                width: parent.width
                height: 28
                placeholder: FiliHost.tr("Search or create…")
                onAccepted: {
                    if (picker.creatable)
                        picker.create();
                    else if (picker.shown.length > 0)
                        picker.take(picker.shown[0].name);
                    else
                        picker.close();
                }
            }
            ListView {
                id: list
                width: parent.width
                height: Math.min(contentHeight, 26 * 8)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height
                model: picker.shown
                KineticScroll {}
                delegate: Column {
                    id: line
                    required property var modelData
                    width: list.width
                    Rectangle {
                        width: parent.width
                        height: 26
                        radius: FiliTheme.radiusControl
                        color: over.hovered ? FiliTheme.hoverFill : "transparent"
                        HoverHandler { id: over }
                        MouseArea { anchors.fill: parent; onClicked: picker.take(line.modelData.name) }
                        Text {
                            id: tick
                            anchors { left: parent.left; leftMargin: FiliTheme.space1; verticalCenter: parent.verticalCenter }
                            width: 14
                            text: picker.chosen.indexOf(line.modelData.name) >= 0 ? "✓" : ""
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                            color: FiliTheme.accentColor
                        }
                        FiliChip {
                            anchors { left: tick.right; leftMargin: FiliTheme.space1; verticalCenter: parent.verticalCenter }
                            text: line.modelData.name
                            hue: line.modelData.color
                            dot: picker.dot
                            maxWidth: line.width - 60
                        }
                        Rectangle {
                            visible: picker.editable
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: 24
                            height: 22
                            radius: FiliTheme.radiusControl
                            color: more.containsMouse ? FiliTheme.surfaceHover : "transparent"
                            FiliIcon { anchors.centerIn: parent; name: "more"; size: 14; color: FiliTheme.textSecondary }
                            MouseArea {
                                id: more
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: picker.colouring = picker.colouring === line.modelData.name ? "" : line.modelData.name
                            }
                            Accessible.role: Accessible.Button
                            Accessible.name: FiliHost.tr("Colour") + " " + line.modelData.name
                        }
                    }
                    Column {
                        visible: picker.colouring === line.modelData.name
                        width: parent.width
                        spacing: FiliTheme.space1
                        topPadding: FiliTheme.space1
                        bottomPadding: FiliTheme.space1
                        Row {
                            x: 20
                            spacing: FiliTheme.space1
                            Repeater {
                                model: sample.hues
                                Rectangle {
                                    id: swatch
                                    required property string modelData
                                    width: 20
                                    height: 20
                                    radius: 10
                                    color: sample.colorOf(modelData)
                                    border.width: line.modelData.color === modelData ? 2 : 0
                                    border.color: FiliTheme.text
                                    MouseArea { anchors.fill: parent; onClicked: picker.colour(line.modelData.name, swatch.modelData) }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: swatch.modelData
                                }
                            }
                        }
                        Text {
                            x: 20
                            text: FiliHost.tr("Remove from the options")
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.sizeSmall
                            color: forgetArea.containsMouse ? FiliTheme.danger : FiliTheme.textSecondary
                            MouseArea { id: forgetArea; anchors.fill: parent; hoverEnabled: true; onClicked: picker.forget(line.modelData.name) }
                        }
                    }
                }
            }
            Rectangle {
                visible: picker.creatable
                width: parent.width
                height: 26
                radius: FiliTheme.radiusControl
                color: createArea.containsMouse ? FiliTheme.hoverFill : "transparent"
                Text {
                    anchors { left: parent.left; right: parent.right; margins: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                    text: FiliHost.tr("Create") + " “" + field.text.trim() + "”"
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeList
                    color: FiliTheme.text
                }
                MouseArea { id: createArea; anchors.fill: parent; hoverEnabled: true; onClicked: picker.create() }
            }
        }
    }
    FiliChip { id: sample; visible: false }
}
