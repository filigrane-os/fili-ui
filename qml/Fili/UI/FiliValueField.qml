// The small card of one value to type (a colour, the name of a style) in FiliBlockEditor. Enter or the button accepts it,
// Esc or a click elsewhere closes. `check` says what is wrong with it, in words, "" when it can be accepted.
import QtQuick

Item {
    id: card
    property string placeholder: ""
    property string action: ""
    property var check: null
    readonly property string problem: check && field.text.trim() !== "" ? check(field.text.trim()) : ""
    readonly property alias field: field
    signal accepted(string value)
    signal closed()

    visible: false
    anchors.fill: parent
    z: 110

    function open(x, y, text) {
        field.text = text;
        box.x = Math.max(FiliTheme.space2, Math.min(x, width - box.width - FiliTheme.space2));
        box.y = y + box.height > height - FiliTheme.space2 ? Math.max(FiliTheme.space2, y - box.height - 2 * FiliTheme.space4) : y;
        visible = true;
        field.focusField();
        field.selectAll();
    }
    function close() {
        if (!visible)
            return;
        visible = false;
        closed();
    }
    function apply() {
        const value = field.text.trim();
        if (value === "" || problem !== "")
            return;
        visible = false;
        accepted(value);
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: card.close()
        onWheel: wheel => wheel.accepted = true
    }
    Rectangle {
        id: box
        width: Math.min(320, card.width - 2 * FiliTheme.space2)
        height: column.height + 2 * FiliTheme.space3
        radius: FiliTheme.radiusControl
        color: FiliTheme.surface
        border.color: FiliTheme.border
        border.width: FiliTheme.borderWidth
        Keys.onEscapePressed: card.close()
        MouseArea { anchors.fill: parent }
        Column {
            id: column
            x: FiliTheme.space3
            y: FiliTheme.space3
            width: parent.width - 2 * FiliTheme.space3
            spacing: FiliTheme.space2
            FiliTextField {
                id: field
                width: parent.width
                placeholder: card.placeholder
                onAccepted: card.apply()
            }
            Item {
                width: parent.width
                height: ok.height
                Text {
                    anchors { left: parent.left; right: ok.left; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                    text: card.problem
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: FiliTheme.danger
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                }
                FiliButton {
                    id: ok
                    anchors.right: parent.right
                    primary: true
                    label: card.action
                    enabledState: field.text.trim() !== "" && card.problem === ""
                    onClicked: card.apply()
                }
            }
        }
    }
}
