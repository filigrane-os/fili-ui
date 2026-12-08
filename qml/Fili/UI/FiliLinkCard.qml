// A line of FiliBlockEditor that is only a link to a person, an event or a conversation, while it is not edited: their
// picture or the day, the name and a few facts, all given by the host (`cardFor`). The Markdown stays the plain link.
import QtQuick

Item {
    id: link
    // {title, subtitle, lines: [], picture (a file), day, month, icon}
    property var what
    signal opened()
    readonly property Item hit: card

    implicitHeight: card.height

    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    Rectangle {
        id: card
        width: Math.min(420, link.width)
        height: Math.max(48, texts.implicitHeight) + 2 * FiliTheme.space3
        radius: FiliTheme.radiusControl
        color: area.containsMouse ? FiliTheme.surfaceHover : FiliTheme.surface
        border.color: FiliTheme.border
        border.width: FiliTheme.borderWidth
        Accessible.role: Accessible.Button
        Accessible.name: link.what.title || ""

        Rectangle {
            id: tile
            anchors { left: parent.left; leftMargin: FiliTheme.space3; top: parent.top; topMargin: FiliTheme.space3 }
            width: 48
            height: 48
            radius: FiliTheme.radiusControl
            color: FiliTheme.surfaceHover
            Column {
                anchors.centerIn: parent
                visible: !!link.what.day
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: link.what.month || ""
                    textFormat: Text.PlainText
                    color: FiliTheme.accentColor
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: link.what.day || ""
                    textFormat: Text.PlainText
                    color: FiliTheme.text
                    font.family: FiliTheme.font
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
            }
            FiliIcon {
                anchors.centerIn: parent
                visible: !link.what.day && photo.status !== Image.Ready
                name: link.what.icon || "link"
                size: 22
                color: FiliTheme.accentColor
            }
            Image {
                id: photo
                anchors.fill: parent
                visible: status === Image.Ready
                source: link.what.picture ? link.fileUrl(link.what.picture) : ""
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop
                clip: true
                asynchronous: true
                autoTransform: true
            }
        }
        Column {
            id: texts
            anchors { left: tile.right; leftMargin: FiliTheme.space3; right: parent.right; rightMargin: FiliTheme.space3; top: parent.top; topMargin: FiliTheme.space3 }
            spacing: FiliTheme.space1
            Text {
                width: parent.width
                text: link.what.title || ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: FiliTheme.text
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.size
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: link.what.subtitle || ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: FiliTheme.text
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
            }
            Repeater {
                model: link.what.lines || []
                Text {
                    required property string modelData
                    width: texts.width
                    text: modelData
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: FiliTheme.muted
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                }
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: link.opened()
        }
    }
}
