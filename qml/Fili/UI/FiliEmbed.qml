// A line that is only `![[…]]` or `![](…)` in FiliBlockEditor, while it is not edited: a picture bounded to the column,
// or a card (audio, video, PDF, file, or something that is not there). Nothing plays in the note: a click opens it in its
// application. A picture of the web is fetched only after a click.
import QtQuick

Item {
    id: embed
    // The JSON of FiliMarkdown.embed
    property var what
    // The file on disk, "" when it is not found
    property string path: ""
    signal opened()

    // The click that asked for a picture of the web
    property bool fetched: false
    readonly property bool picture: what.kind === "image" && (what.web ? fetched : path !== "") && image.status !== Image.Error
    readonly property string address: what.web ? what.target : "file://" + path.split("/").map(encodeURIComponent).join("/")
    readonly property Item hit: picture ? image : card

    implicitHeight: picture ? Math.max(image.height, 24) : card.height

    Image {
        id: image
        visible: embed.picture
        // Decoded no larger than it is shown: a photo does not stay in memory at its full size
        readonly property real limit: embed.what.width > 0 ? Math.min(embed.what.width, embed.width) : embed.width
        source: embed.what.kind === "image" && (embed.what.web ? embed.fetched : embed.path !== "") ? embed.address : ""
        sourceSize.width: Math.round(limit)
        width: embed.what.width > 0 ? limit : Math.min(limit, implicitWidth)
        height: status === Image.Ready ? Math.round(width * implicitHeight / Math.max(1, implicitWidth)) : 24
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        autoTransform: true
        Accessible.role: Accessible.Graphic
        Accessible.name: embed.what.name
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: embed.opened()
        }
    }
    Rectangle {
        id: card
        visible: !embed.picture
        width: Math.min(360, embed.width)
        height: 48
        radius: FiliTheme.radiusControl
        color: area.containsMouse ? FiliTheme.surfaceHover : FiliTheme.surface
        border.color: FiliTheme.border
        border.width: FiliTheme.borderWidth
        readonly property bool missing: !embed.what.web && (embed.path === "" || image.status === Image.Error)
        readonly property string detail: missing ? FiliHost.tr("File not found")
            : embed.what.web ? FiliHost.tr("On the web, click to show")
            : embed.what.page > 0 ? FiliHost.tr("Page %1").replace("%1", embed.what.page) : ""
        Accessible.role: Accessible.Button
        Accessible.name: embed.what.name
        FiliIcon {
            id: icon
            anchors { left: parent.left; leftMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
            name: embed.what.kind === "audio" || embed.what.kind === "video" ? "play" : embed.what.kind === "image" ? "image" : "file-text"
            size: 20
            color: card.missing ? FiliTheme.muted : FiliTheme.accentColor
        }
        Column {
            anchors { left: icon.right; leftMargin: FiliTheme.space3; right: parent.right; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
            Text {
                width: parent.width
                text: embed.what.name
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                color: card.missing ? FiliTheme.muted : FiliTheme.text
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.size
            }
            Text {
                visible: text !== ""
                width: parent.width
                text: card.detail
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: FiliTheme.muted
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: card.missing ? Qt.ArrowCursor : Qt.PointingHandCursor
            enabled: !card.missing
            onClicked: {
                if (embed.what.web && embed.what.kind === "image" && !embed.fetched)
                    embed.fetched = true;
                else
                    embed.opened();
            }
        }
    }
}
