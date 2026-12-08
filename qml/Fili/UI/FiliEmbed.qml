// A line that is only `![[…]]` or `![](…)` in FiliBlockEditor, while it is not edited: a picture, the preview of a video
// or of a PDF page, or a card (audio, file, or something that is not there). A click opens it in its application; with a
// `player` of the host, audio and video also play in the note. The grip of the corner changes the size written in the
// line (Shift: width and height apart). A picture of the web is fetched only after a click.
import QtQuick

Item {
    id: embed
    // The JSON of FiliMarkdown.embed
    property var what
    // The file on disk, "" when it is not found
    property string path: ""
    // A picture of the video or of the page, "" without
    property string preview: ""
    property Component player: null
    signal opened()
    signal resized(int width, int height)

    // The click that asked for a picture of the web
    property bool fetched: false
    property bool playing: false
    // The size while the grip is dragged
    property real dragWidth: 0
    property real dragHeight: 0

    readonly property bool picture: what.kind === "image" && (what.web ? fetched : path !== "") && image.status !== Image.Error
    readonly property bool framed: !picture && !what.web && path !== "" && (preview !== "" || (what.kind === "video" && player !== null))
    readonly property bool plays: !what.web && path !== "" && player !== null && (what.kind === "audio" || what.kind === "video")
    readonly property string address: what.web ? what.target : fileUrl(path)
    readonly property Item hit: picture || framed ? box : card

    function fileUrl(file) {
        return "file://" + file.split("/").map(encodeURIComponent).join("/");
    }

    // Height over width of what is shown
    readonly property real ratio: {
        if (picture)
            return image.status === Image.Ready ? image.implicitHeight / Math.max(1, image.implicitWidth) : 0;
        if (shot.status === Image.Ready)
            return shot.implicitHeight / Math.max(1, shot.implicitWidth);
        return what.kind === "pdf" ? 1.414 : 0.5625;
    }
    readonly property real boxWidth: {
        if (dragWidth > 0)
            return dragWidth;
        if (what.width > 0)
            return Math.min(what.width, width);
        if (what.height > 0 && ratio > 0)
            return Math.min(what.height / ratio, width);
        if (picture)
            return Math.min(width, image.implicitWidth);
        return Math.min(width, what.kind === "pdf" ? 360 : 480);
    }
    readonly property real boxHeight: {
        if (dragHeight > 0)
            return dragHeight;
        // Narrower than asked (a small window): the height follows
        if (what.height > 0 && dragWidth === 0)
            return what.width > boxWidth ? what.height * boxWidth / what.width : what.height;
        return ratio > 0 ? Math.round(boxWidth * ratio) : 24;
    }

    implicitHeight: picture || framed ? Math.max(boxHeight, 24) : card.height

    Item {
        id: box
        visible: embed.picture || embed.framed
        width: embed.boxWidth
        height: embed.boxHeight
        Accessible.role: Accessible.Graphic
        Accessible.name: embed.what.name
        HoverHandler { id: over }

        Rectangle {
            anchors.fill: parent
            visible: embed.framed
            color: embed.what.kind === "pdf" ? "white" : "black"
            border.color: FiliTheme.border
            border.width: FiliTheme.borderWidth
        }
        Image {
            id: image
            anchors.fill: parent
            visible: embed.picture
            source: embed.what.kind === "image" && (embed.what.web ? embed.fetched : embed.path !== "") ? embed.address : ""
            // Decoded no larger than it is shown: a photo does not stay in memory at its full size
            sourceSize.width: Math.round(embed.what.width > 0 ? Math.min(embed.what.width, embed.width) : embed.width)
            fillMode: Image.PreserveAspectFit
            horizontalAlignment: Image.AlignLeft
            asynchronous: true
            autoTransform: true
        }
        Image {
            id: shot
            anchors.fill: parent
            anchors.margins: FiliTheme.borderWidth
            visible: embed.framed && !embed.playing
            source: embed.framed && embed.preview !== "" ? embed.fileUrl(embed.preview) : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: embed.opened()
        }
        Loader {
            anchors.fill: parent
            active: embed.playing && embed.what.kind === "video"
            sourceComponent: embed.player
            onLoaded: { item.video = true; item.source = embed.path; }
        }
        Rectangle {
            objectName: "play"
            anchors.centerIn: parent
            visible: embed.framed && embed.plays && !embed.playing
            width: 48
            height: 48
            radius: 24
            color: playArea.containsMouse ? FiliTheme.surfaceHover : FiliTheme.surface
            border.color: FiliTheme.border
            Accessible.role: Accessible.Button
            Accessible.name: FiliHost.tr("Play")
            FiliIcon { anchors.centerIn: parent; name: "play"; size: 22; color: FiliTheme.accentColor }
            MouseArea {
                id: playArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: embed.playing = true
            }
        }
        // Open in its application, while the video plays in the note
        Rectangle {
            anchors { top: parent.top; right: parent.right; margins: FiliTheme.space2 }
            visible: embed.playing && over.hovered
            width: 28
            height: 28
            radius: FiliTheme.radiusControl
            color: FiliTheme.surface
            Accessible.role: Accessible.Button
            Accessible.name: FiliHost.tr("Open")
            FiliIcon { anchors.centerIn: parent; name: "arrow-up-right"; size: 16; color: FiliTheme.text }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: { embed.playing = false; embed.opened(); }
            }
        }
        Rectangle {
            objectName: "grip"
            anchors { right: parent.right; bottom: parent.bottom }
            visible: over.hovered || grip.pressed
            width: 18
            height: 18
            radius: FiliTheme.radiusControl
            color: FiliTheme.surface
            border.color: FiliTheme.border
            FiliIcon { anchors.centerIn: parent; name: "resize"; size: 12; color: FiliTheme.text }
            MouseArea {
                id: grip
                anchors.fill: parent
                cursorShape: Qt.SizeFDiagCursor
                preventStealing: true
                property point from
                property real startWidth
                property real startHeight
                property bool free: false
                onPressed: mouse => {
                    from = mapToItem(embed, mouse.x, mouse.y);
                    startWidth = box.width;
                    startHeight = box.height;
                }
                onPositionChanged: mouse => {
                    const at = mapToItem(embed, mouse.x, mouse.y);
                    const ratio = embed.ratio > 0 ? embed.ratio : startHeight / startWidth;
                    free = (mouse.modifiers & Qt.ShiftModifier) !== 0;
                    const w = Math.round(Math.max(80, Math.min(embed.width, startWidth + at.x - from.x)));
                    embed.dragHeight = free ? Math.round(Math.max(48, startHeight + at.y - from.y)) : Math.round(w * ratio);
                    embed.dragWidth = w;
                }
                onReleased: {
                    if (embed.dragWidth > 0)
                        embed.resized(embed.dragWidth, free ? embed.dragHeight : 0);
                    embed.dragWidth = 0;
                    embed.dragHeight = 0;
                }
            }
        }
    }
    Rectangle {
        id: card
        visible: !embed.picture && !embed.framed
        width: Math.min(embed.what.width > 0 ? Math.max(240, embed.what.width) : 360, embed.width)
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
        // The icon of a sound plays it here
        MouseArea {
            objectName: "playSound"
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: 48
            visible: embed.plays && embed.what.kind === "audio"
            cursorShape: Qt.PointingHandCursor
            onClicked: embed.playing = true
        }
        Loader {
            anchors.fill: parent
            anchors.margins: FiliTheme.borderWidth
            active: embed.playing && embed.what.kind === "audio"
            sourceComponent: embed.player
            onLoaded: { item.video = false; item.source = embed.path; }
        }
    }
}
