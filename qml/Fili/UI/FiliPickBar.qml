import QtQuick
import QtQuick.Layouts

// The bar of a picked set of items (FiliPicker): "3 selected", Copy, Cancel. Visible while `count` is not 0; place it over
// the foot of the list. Esc and Ctrl+C belong to the window (it knows what a copy means).
Rectangle {
    id: bar
    property int count: 0
    // Texts of the buttons, when the window wants other words
    property string copyLabel: ""
    property string cancelLabel: ""
    signal copyRequested()
    signal cancelled()

    visible: count > 0
    implicitHeight: 40
    color: FiliTheme.surface
    border.width: FiliTheme.borderWidth
    border.color: FiliTheme.border
    radius: FiliTheme.radiusControl

    RowLayout {
        anchors { fill: parent; leftMargin: FiliTheme.space3; rightMargin: FiliTheme.space2 }
        spacing: FiliTheme.space2
        Text {
            Layout.fillWidth: true
            text: FiliHost.tr("%1 selected").replace("%1", bar.count)
            elide: Text.ElideRight
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeList
            color: FiliTheme.text
        }
        FiliButton { label: bar.copyLabel !== "" ? bar.copyLabel : FiliHost.tr("Copy"); primary: true; onClicked: bar.copyRequested() }
        FiliButton { label: bar.cancelLabel !== "" ? bar.cancelLabel : FiliHost.tr("Cancel"); onClicked: bar.cancelled() }
    }
    Accessible.role: Accessible.ToolBar
    Accessible.name: FiliHost.tr("Selection")
}
