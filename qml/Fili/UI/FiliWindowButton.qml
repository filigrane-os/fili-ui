// The "Window" button of a header, at the far right next to the close button (28 x 24): one click toggles the maximized column
// (niri's Mod+F, `maximize-column`; outside niri Qt's maximize), and the glyph shows the state: a plain square, or a square with
// a bar down its middle once maximized. Resting the pointer on it for `hoverDelay` (1 s) opens the window panel, a right click opens
// it at once. A second segment to its left, 28 wide, puts the window aside (`minimizable`, on by default): under niri
// the backend's windowAction("minimize") (fili-window: the taskbar keeps it, a click there brings it back), elsewhere Qt's showMinimized().
// Use: FiliWindowButton { panel: windowPanel; anchors { right: closeButton.left; … } } next to a FiliWindowPanel.
import QtQuick
import QtQuick.Window

Rectangle {
    id: b
    // The FiliWindowPanel this button opens
    property FiliWindowPanel panel
    property color ink: FiliTheme.text
    property color hoverColor: FiliTheme.hoverFill
    property color pressedColor: FiliTheme.selectionPressed
    property int hoverDelay: 1000
    // The segment that puts the window aside (the whole control is then 56 wide)
    property bool minimizable: true
    readonly property bool niri: FiliHost.backend.windowControl()
    property bool maximized: false

    function refresh() {
        const w = Window.window;
        maximized = niri ? FiliHost.backend.windowState().split(",").includes("maximize-column") : !!w && w.visibility === Window.Maximized;
    }
    function toggle() {
        hover.stop();
        if (panel && panel.visible)
            panel.close();
        if (niri) {
            FiliHost.backend.windowAction("maximize-column");
        } else if (Window.window) {
            const w = Window.window;
            w.visibility = w.visibility === Window.Maximized ? Window.Windowed : Window.Maximized;
        }
        settle.restart();
    }

    function minimize() {
        hover.stop();
        if (niri)
            FiliHost.backend.windowAction("minimize");
        else if (Window.window)
            Window.window.showMinimized();
    }

    width: (minimizable ? 28 : 0) + 28
    height: 24
    color: "transparent"
    Component.onCompleted: refresh()
    // The state changes from outside too (the key, the panel): follow the size of the window
    Connections {
        target: b.Window.window
        function onWidthChanged() { settle.restart(); }
        function onVisibilityChanged() { settle.restart(); }
    }
    Timer { id: settle; interval: 150; onTriggered: b.refresh() }
    Timer {
        id: hover
        interval: b.hoverDelay
        onTriggered: if (b.panel && !b.panel.visible) b.panel.open()
    }
    Rectangle {
        id: minRect
        visible: b.minimizable
        width: 28
        height: parent.height
        radius: FiliTheme.radiusControl
        color: minArea.pressed ? b.pressedColor : minArea.containsMouse ? b.hoverColor : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: FiliHost.tr("Minimize")
        WindowGlyph { anchors.centerIn: parent; kind: "dash"; width: 16; height: 16; color: b.ink }
        MouseArea {
            id: minArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: b.minimize()
        }
    }
    Rectangle {
        id: maxRect
        x: b.minimizable ? 28 : 0
        width: 28
        height: parent.height
        radius: FiliTheme.radiusControl
        color: area.pressed ? b.pressedColor : area.containsMouse || (b.panel && b.panel.visible) ? b.hoverColor : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: b.maximized ? FiliHost.tr("Restore the width") : FiliHost.tr("Maximize the column")
    }
    WindowGlyph {
        x: maxRect.x + (maxRect.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        kind: b.maximized ? "window-maximized" : "window"
        width: 16
        height: 16
        color: b.ink
    }
    MouseArea {
        id: area
        x: maxRect.x
        width: maxRect.width
        height: parent.height
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: { b.refresh(); hover.restart(); }
        onExited: hover.stop()
        onClicked: e => {
            if (e.button === Qt.RightButton && b.panel) {
                hover.stop();
                b.panel.open();
            } else {
                b.toggle();
            }
        }
    }
}
