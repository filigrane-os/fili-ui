// Divider: a thin line, horizontal (default) or vertical, with an optional text in the middle ("or", "and"). The text is
// given already translated by the application (`FiliDivider { text: Facteur.tr("or") }`); without it the divider is a
// plain line. Horizontal: fills the width of its parent, the text is centred on the line. Vertical: set `vertical: true`
// and a height (or anchor it); the text is drawn upright, centred on the line. The line is the `divider` colour of the theme.
import QtQuick

Item {
    id: d
    property bool vertical: false
    property string text: ""
    readonly property bool hasText: text !== ""

    implicitWidth: vertical ? (hasText ? label.implicitWidth : 1) : 120
    implicitHeight: vertical ? 120 : (hasText ? label.implicitHeight : 1)
    width: vertical ? implicitWidth : (parent ? parent.width : implicitWidth)
    Accessible.role: Accessible.Separator
    Accessible.name: text

    // The two halves of the line, each ending a gap before the text
    Rectangle {
        id: first
        color: FiliTheme.divider
        x: 0
        y: 0
        width: d.vertical ? 1 : (d.hasText ? (d.width - label.width) / 2 - FiliTheme.space2 : d.width)
        height: d.vertical ? (d.hasText ? (d.height - label.height) / 2 - FiliTheme.space2 : d.height) : 1
        anchors.horizontalCenter: d.vertical ? d.horizontalCenter : undefined
        anchors.verticalCenter: d.vertical ? undefined : d.verticalCenter
    }
    Rectangle {
        visible: d.hasText
        color: FiliTheme.divider
        width: d.vertical ? 1 : first.width
        height: d.vertical ? first.height : 1
        x: d.vertical ? 0 : d.width - width
        y: d.vertical ? d.height - height : 0
        anchors.horizontalCenter: d.vertical ? d.horizontalCenter : undefined
        anchors.verticalCenter: d.vertical ? undefined : d.verticalCenter
    }
    Text {
        id: label
        visible: d.hasText
        anchors.centerIn: parent
        text: d.text
        elide: Text.ElideRight
        width: Math.min(implicitWidth, d.vertical ? d.height : d.width)
        horizontalAlignment: Text.AlignHCenter
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeSmall
        color: FiliTheme.muted
    }
}
