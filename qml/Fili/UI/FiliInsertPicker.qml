// Choosing one thing of another application (an event, a conversation…) in FiliBlockEditor: a search field over the rows
// the host gives for what is typed. Up/Down and Enter, or a click; Esc or a click elsewhere closes.
import QtQuick

Item {
    id: picker
    property string heading: ""
    // [{group, label, hint, insert}], filled by the editor from the host
    property var rows: []
    signal queried(string text)
    signal picked(var row)
    signal closed()
    readonly property alias search: field
    readonly property alias list: menu

    visible: false
    anchors.fill: parent
    z: 110

    function open(x, y, heading) {
        picker.heading = heading;
        rows = [];
        field.text = "";
        card.x = Math.max(FiliTheme.space2, Math.min(x, width - card.width - FiliTheme.space2));
        card.y = y + 300 > height ? Math.max(FiliTheme.space2, height - 300) : y;
        visible = true;
        field.focusField();
        queried("");
    }
    function close() {
        if (!visible)
            return;
        visible = false;
        closed();
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: picker.close()
        onWheel: wheel => wheel.accepted = true
    }
    Item {
        id: card
        width: Math.min(360, picker.width - 2 * FiliTheme.space2)
        height: field.height + FiliTheme.space1 + (menu.visible ? menu.height : 0)
        // The keys the field leaves go to the list
        Keys.onUpPressed: menu.step(-1)
        Keys.onDownPressed: menu.step(1)
        Keys.onEscapePressed: picker.close()
        MouseArea { anchors.fill: parent }
        FiliTextField {
            id: field
            width: parent.width
            placeholder: picker.heading
            onTextEdited: picker.queried(text)
            onAccepted: menu.pick()
        }
        FiliBlockMenu {
            id: menu
            anchors.top: field.bottom
            anchors.topMargin: FiliTheme.space1
            width: parent.width
            maxHeight: 240
            visible: items.length > 0
            all: picker.rows
            onPicked: row => {
                picker.visible = false;
                picker.picked(row);
            }
        }
    }
}
