// The position bar of something that plays: the filled part is `value` (0..1), the bar grows under the pointer, a click or a drag
// seeks. While dragging, `fraction` follows the pointer (the owner shows the time it points at) and `seek(v)` is sent on
// release; Left/Right move by 5 %. `loading`: moving segments instead of the position (the only animation, only while it runs).
// `enabledState: false`: nothing to seek in.
import QtQuick

Item {
    id: s
    property real value: 0
    property bool loading: false
    property bool enabledState: true
    // The position under the pointer while dragging, -1 otherwise
    property real drag: -1
    readonly property real fraction: drag >= 0 ? drag : Math.max(0, Math.min(1, value))
    readonly property bool seekable: enabledState && !loading
    signal seek(real v)

    implicitWidth: 200
    implicitHeight: 18
    activeFocusOnTab: seekable
    Accessible.role: Accessible.Slider
    Accessible.name: Math.round(fraction * 100) + " %"
    Keys.onLeftPressed: s.nudge(-0.05)
    Keys.onRightPressed: s.nudge(0.05)
    function nudge(d) {
        if (!seekable)
            return;
        FiliHost.keyboard();
        s.seek(Math.max(0, Math.min(1, value + d)));
    }
    Rectangle {
        id: bar
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: area.containsMouse || s.drag >= 0 ? 6 : 4
        radius: 2
        color: FiliTheme.alpha(FiliTheme.muted, 0.35)
        clip: true
        FocusRing { gap: 2; shown: s.activeFocus }
        Rectangle {
            visible: !s.loading
            width: bar.width * s.fraction
            height: parent.height
            radius: 2
            color: FiliTheme.accentColor
        }
        Item {
            visible: s.loading
            anchors.fill: parent
            Repeater {
                model: s.loading ? Math.max(0, Math.ceil(bar.width / 30) + 2) : 0
                Rectangle {
                    required property int index
                    property real shift: 0
                    width: 20
                    height: bar.height
                    radius: 2
                    color: FiliTheme.alpha(FiliTheme.accentColor, 0.75)
                    x: index * 30 - 30 + shift
                    NumberAnimation on shift { from: 0; to: 30; duration: 500; loops: Animation.Infinite; running: s.loading && s.visible }
                }
            }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: s.seekable
        onPressed: e => s.drag = Math.max(0, Math.min(1, e.x / width))
        onPositionChanged: e => {
            if (pressed)
                s.drag = Math.max(0, Math.min(1, e.x / width));
        }
        onReleased: {
            if (s.drag >= 0)
                s.seek(s.drag);
            s.drag = -1;
        }
        onCanceled: s.drag = -1
    }
}
