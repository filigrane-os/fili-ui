// What the theme in use draws around a window ([decor] window_top, window_frame): the window turns transparent, its content is
// inset, and the frame and the top ornament are drawn in the margin, so the window takes their outline. The header and the
// sidebar bring it: an application has nothing to do. Without such a theme, nothing changes. Not drawn full screen.
import QtQuick
import QtQuick.Window

Item {
    id: d
    // Only an ApplicationWindow has the padding that insets its content
    readonly property var win: Window.window && Window.window.topPadding !== undefined ? Window.window : null
    // One per window: the first of the header and the sidebar to arrive
    property bool owner: false
    onWinChanged: claim()
    function claim() {
        if (owner || !win)
            return;
        const root = win.contentItem.parent;
        for (const c of root.children)
            if (c.objectName === "fili-window-decor")
                return;
        layer.parent = root;
        layer.objectName = "fili-window-decor";
        owner = true;
    }
    readonly property var decor: FiliTheme.decor
    readonly property bool framed: owner && !!win && win.visibility !== Window.FullScreen && (!!decor.window_top || !!decor.window_frame)
    readonly property int side: framed && decor.window_frame ? decor.window_frame_width || 0 : 0
    readonly property int head: framed ? Math.max(decor.window_top ? decor.window_top_inset || 0 : 0, side) : 0

    // Qt picks the pixel format of a window when it is created, and a solid colour takes its transparency away for good. So the
    // colour is never quite solid (254/255, not visible): a theme with a frame can then be chosen while the window is open
    Binding { target: d.win; property: "color"; value: d.framed ? "transparent" : Qt.alpha(FiliTheme.background, 254 / 255); when: d.owner }
    Binding { target: d.win; property: "topPadding"; value: d.head; when: d.framed }
    Binding { target: d.win; property: "leftPadding"; value: d.side; when: d.framed }
    Binding { target: d.win; property: "rightPadding"; value: d.side; when: d.framed }
    Binding { target: d.win; property: "bottomPadding"; value: d.side; when: d.framed }

    Item {
        id: layer
        visible: d.framed
        anchors.fill: parent
        z: 1000
        // Behind the content of the application, which counted on the colour of the window
        Rectangle {
            parent: d.framed ? layer.parent : layer
            z: -1000
            visible: d.framed
            x: d.side
            y: d.head
            width: layer.width - 2 * d.side
            height: layer.height - d.head - d.side
            color: FiliTheme.background
        }
        // Nine slices drawn one by one: BorderImage repeats the whole image in the software renderer
        Item {
            id: frame
            readonly property int slice: d.decor.window_frame_slice || d.side
            readonly property url file: (d.win && !d.win.active && d.decor.window_frame_inactive) || d.decor.window_frame || ""
            readonly property int mid: Math.max(1, probe.natural.width - 2 * slice)
            // Pixels per unit of the image as drawn: Screen.devicePixelRatio is rounded up under Wayland, so it is measured on a cut
            readonly property real ratio: cut.implicitWidth > 0 ? cut.sourceClipRect.width / cut.implicitWidth : 1
            function px(v) { return Math.round(v * ratio); }
            visible: d.side > 0
            // On whole pixels of the screen: at a fractional scale, a side that starts on half a pixel covers one more row than
            // its image has, and Image.Tile fills it with the first row again (a dashed line across the header)
            function snap(v) { return Math.round(v * ratio) / ratio; }
            readonly property real edge: snap(slice)
            y: snap(d.head - d.side)
            width: Math.floor(layer.width * ratio) / ratio
            height: Math.floor((layer.height - y) * ratio) / ratio
            // A side repeats the middle a whole number of times, centred, so no motif is cut; the rest continues the edge of the corner
            function copies(length) { return Math.max(0, Math.floor((length - 2 * slice) / mid)) * mid; }
            function start(length) { return snap((length - copies(length)) / 2); }
            FiliImageSize { id: probe; source: frame.file }
            Image { id: cut; visible: false; source: probe.natural.width > 0 ? frame.file : ""; sourceSize: probe.asked; sourceClipRect: Qt.rect(0, 0, frame.slice, frame.slice) }
            Repeater {
                model: cut.status === Image.Ready ? [[1, 0, 1], [0, 1, 1], [2, 1, 1], [1, 2, 1], [0, 0], [1, 0], [2, 0], [0, 1], [2, 1], [0, 2], [1, 2], [2, 2]] : []
                Image {
                    required property var modelData
                    readonly property int col: modelData[0]
                    readonly property int row: modelData[1]
                    // The plain edge under the repeated middle: the last pixels of the corner, stretched
                    readonly property bool plain: modelData.length > 2
                    x: [0, plain ? frame.edge : frame.start(frame.width), frame.width - frame.edge][col]
                    y: [0, plain ? frame.edge : frame.start(frame.height), frame.height - frame.edge][row]
                    width: col === 1 ? (plain ? Math.max(0, frame.width - 2 * frame.edge) : frame.copies(frame.width)) : frame.edge
                    height: row === 1 ? (plain ? Math.max(0, frame.height - 2 * frame.edge) : frame.copies(frame.height)) : frame.edge
                    source: frame.file
                    sourceSize: probe.asked
                    // In pixels of the image as it is drawn for this screen
                    sourceClipRect: Qt.rect(frame.px([0, frame.slice, frame.slice + frame.mid][col]) - (plain && col === 1 ? 2 : 0),
                                            frame.px([0, frame.slice, frame.slice + frame.mid][row]) - (plain && row === 1 ? 2 : 0),
                                            plain && col === 1 ? 1 : frame.px(col === 1 ? frame.mid : frame.slice),
                                            plain && row === 1 ? 1 : frame.px(row === 1 ? frame.mid : frame.slice))
                    fillMode: plain ? Image.Stretch : Image.Tile
                    horizontalAlignment: Image.AlignLeft
                    verticalAlignment: Image.AlignTop
                }
            }
        }
        // The figures stand behind the strip, clear of its two ends
        FiliOrnament {
            slot: "window_figures"
            whole: true
            anchors { left: parent.left; right: parent.right; margins: strip.slice }
            anchors.topMargin: 0
        }
        FiliOrnament { id: strip; slot: "window_top"; tiled: true; anchors { left: parent.left; right: parent.right } }
    }
}
