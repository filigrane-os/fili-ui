// The small card of a web link in FiliBlockEditor: its address and its title. Enter makes the link, Esc or a click
// elsewhere closes. Nothing is fetched: the title is what the user types.
import QtQuick

Item {
    id: field
    // `title` may be empty: the editor writes the address instead
    signal accepted(string title, string address)
    signal closed()
    readonly property alias address: addressField
    readonly property alias title: titleField

    visible: false
    anchors.fill: parent
    z: 110

    function open(x, y, title, address) {
        titleField.text = title;
        addressField.text = address;
        card.x = Math.max(FiliTheme.space2, Math.min(x, width - card.width - FiliTheme.space2));
        card.y = y + card.height > height - FiliTheme.space2 ? Math.max(FiliTheme.space2, y - card.height - 2 * FiliTheme.space4) : y;
        visible = true;
        const first = address !== "" && title === "" ? titleField : addressField;
        first.focusField();
        first.selectAll();
    }
    function close() {
        if (!visible)
            return;
        visible = false;
        closed();
    }
    function apply() {
        if (addressField.text.trim() === "")
            return;
        visible = false;
        accepted(titleField.text, addressField.text);
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: field.close()
        onWheel: wheel => wheel.accepted = true
    }
    Rectangle {
        id: card
        width: Math.min(320, field.width - 2 * FiliTheme.space2)
        height: column.height + 2 * FiliTheme.space3
        radius: FiliTheme.radiusControl
        color: FiliTheme.surface
        border.color: FiliTheme.border
        border.width: FiliTheme.borderWidth
        Keys.onEscapePressed: field.close()
        MouseArea { anchors.fill: parent }
        Column {
            id: column
            x: FiliTheme.space3
            y: FiliTheme.space3
            width: parent.width - 2 * FiliTheme.space3
            spacing: FiliTheme.space2
            FiliTextField {
                id: addressField
                width: parent.width
                placeholder: FiliHost.tr("Address (https://…)")
                tabNext: titleField
                onAccepted: field.apply()
            }
            FiliTextField {
                id: titleField
                width: parent.width
                placeholder: FiliHost.tr("Title")
                tabNext: addressField
                onAccepted: field.apply()
            }
            Item {
                width: parent.width
                height: ok.height
                FiliButton {
                    id: ok
                    anchors.right: parent.right
                    primary: true
                    label: FiliHost.tr("Add Link")
                    enabledState: addressField.text.trim() !== ""
                    onClicked: field.apply()
                }
            }
        }
    }
}
