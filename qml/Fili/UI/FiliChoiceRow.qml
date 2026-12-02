// A row of a short list to choose from in a dialog (a playlist, a folder): `label`, `selected` on `surfaceActive`, hover
// `surfaceHover`; `clicked()` (the owner decides whether a second click unchooses). Reachable with Tab, Return/Space = click.
import QtQuick

Rectangle {
    id: r
    property string label
    property bool selected: false
    signal clicked()

    implicitWidth: 200
    implicitHeight: 26
    radius: FiliTheme.radiusControl
    color: selected ? FiliTheme.surfaceActive : area.containsMouse ? FiliTheme.surfaceHover : "transparent"
    activeFocusOnTab: true
    Accessible.role: Accessible.ListItem
    Accessible.name: label
    Accessible.selected: selected
    Keys.onReturnPressed: { FiliHost.keyboard(); r.clicked(); }
    Keys.onSpacePressed: { FiliHost.keyboard(); r.clicked(); }
    FocusRing { gap: 0 }
    Text {
        anchors { fill: parent; leftMargin: FiliTheme.space2; rightMargin: FiliTheme.space2 }
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: r.label
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeList
        color: FiliTheme.text
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: r.clicked()
    }
}
