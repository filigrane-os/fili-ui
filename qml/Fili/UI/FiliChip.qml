// A value of a list as a coloured pill (a tag, an option of a select, a status). The colour is one of the theme's hues by
// name ("red" ... "magenta", "gray"); none given, it follows from the text, the same everywhere. The text is always shown:
// the colour is never the only sign.
import QtQuick

Rectangle {
    id: chip
    property string text
    property string hue: ""
    // A status: a dot before the text
    property bool dot: false
    property bool removable: false
    property real maxWidth: 240
    signal removed()

    readonly property var hues: ["gray", "red", "orange", "yellow", "green", "cyan", "blue", "magenta"]
    function hueOf(name) {
        let h = 0;
        const s = name.toLowerCase();
        for (let i = 0; i < s.length; i++)
            h = (h * 31 + s.charCodeAt(i)) % 100003;
        return hues[1 + h % (hues.length - 1)];
    }
    function colorOf(name) {
        return name === "red" ? FiliTheme.red : name === "orange" ? FiliTheme.orange : name === "yellow" ? FiliTheme.yellow
             : name === "green" ? FiliTheme.green : name === "cyan" ? FiliTheme.cyan : name === "blue" ? FiliTheme.blue
             : name === "magenta" ? FiliTheme.magenta : FiliTheme.muted;
    }
    readonly property color shade: colorOf(hue !== "" ? hue : hueOf(text))
    readonly property real extra: 2 * FiliTheme.space2 + (dot ? 6 + FiliTheme.space1 : 0) + (removable ? 12 + FiliTheme.space1 : 0)

    implicitWidth: Math.min(Math.ceil(metrics.advanceWidth) + 1 + extra, maxWidth)
    implicitHeight: 20
    radius: height / 2
    color: FiliTheme.alpha(shade, 0.24)
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    TextMetrics { id: metrics; font: label.font; text: chip.text }
    Rectangle {
        id: mark
        visible: chip.dot
        anchors { left: parent.left; leftMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
        width: 6
        height: 6
        radius: 3
        color: chip.shade
    }
    Text {
        id: label
        anchors {
            left: chip.dot ? mark.right : parent.left; leftMargin: chip.dot ? FiliTheme.space1 : FiliTheme.space2
            right: cross.visible ? cross.left : parent.right; rightMargin: cross.visible ? FiliTheme.space1 : FiliTheme.space2
            verticalCenter: parent.verticalCenter
        }
        text: chip.text
        elide: Text.ElideRight
        textFormat: Text.PlainText
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeSmall
        color: FiliTheme.text
    }
    Text {
        id: cross
        visible: chip.removable
        anchors { right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
        width: 12
        horizontalAlignment: Text.AlignHCenter
        text: "×"
        font.pixelSize: FiliTheme.size
        color: crossArea.containsMouse ? FiliTheme.text : FiliTheme.textSecondary
        MouseArea {
            id: crossArea
            anchors { fill: parent; margins: -4 }
            hoverEnabled: true
            onClicked: chip.removed()
        }
        Accessible.role: Accessible.Button
        Accessible.name: FiliHost.tr("Remove") + " " + chip.text
    }
}
