// Horizontal scroll bar of a view that scrolls sideways, such as a strip of columns: always shown while there is something
// to scroll, absent (no height) when everything fits. The handle can be dragged; a click in the track moves by `step`.
// The bar may be wider than the view: the extra width counts as content already on screen (the columns that stay beside a
// scrolling strip). Place it under the view.
import QtQuick

Item {
    id: bar
    required property Flickable flick
    // Distance of one click in the track
    property real step: flick.width * 0.9
    readonly property real total: flick.contentWidth + Math.max(0, width - flick.width)
    readonly property real thumbWidth: Math.max(32, Math.min(width, width * width / Math.max(1, total)))
    readonly property real span: flick.contentWidth - flick.width
    readonly property real fraction: span > 0 ? Math.max(0, Math.min(1, (flick.contentX - flick.originX) / span)) : 0
    visible: span > 1
    height: visible ? 14 : 0
    z: 50

    function scrollTo(x) {
        flick.contentX = flick.originX + Math.max(0, Math.min(span, x));
    }

    Rectangle {
        id: thumb
        y: (parent.height - height) / 2
        x: bar.fraction * (bar.width - width)
        width: bar.thumbWidth
        height: grip.containsMouse || grip.pressed ? 8 : 6
        radius: height / 2
        color: FiliTheme.alpha(FiliTheme.text, grip.pressed ? 0.55 : grip.containsMouse ? 0.45 : 0.3)
    }
    // Track
    MouseArea {
        anchors.fill: parent
        onClicked: e => bar.scrollTo(bar.flick.contentX - bar.flick.originX + (e.x < thumb.x ? -bar.step : bar.step))
    }
    // Handle
    MouseArea {
        id: grip
        x: thumb.x
        width: thumb.width
        height: parent.height
        hoverEnabled: true
        property real startX: 0
        property real startContent: 0
        onPressed: e => {
            startX = mapToItem(bar, e.x, 0).x;
            startContent = bar.flick.contentX - bar.flick.originX;
        }
        onPositionChanged: e => {
            const room = bar.width - bar.thumbWidth;
            if (pressed && room > 0)
                bar.scrollTo(startContent + (mapToItem(bar, e.x, 0).x - startX) / room * bar.span);
        }
    }
}
