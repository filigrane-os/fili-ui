// The dividers of a FiliSplitView: a line, and a wider band around it that takes the drag (the cursor says which way).
// Laid over the view (same rectangle), above the panes and what the application draws on them. A double click shares
// the space evenly again.
import QtQuick

Item {
    id: dividers

    // The FiliSplitView whose dividers these are (null: none)
    property var view: null
    // Width of the band that takes the drag
    property int grab: 7
    // A divider was let go or reset (its { node, … }): the place to keep the ratios
    signal moved(var divider)

    Repeater {
        model: dividers.view ? dividers.view.dividerCount : 0
        Item {
            id: divider
            required property int index
            readonly property var d: dividers.view ? dividers.view.dividers[index] || null : null
            readonly property bool across: d !== null && d.dir === "right"
            x: d ? (across ? d.x - (dividers.grab - FiliTheme.borderWidth) / 2 : d.x) : 0
            y: d ? (across ? d.y : d.y - (dividers.grab - FiliTheme.borderWidth) / 2) : 0
            width: d ? (across ? dividers.grab : d.w) : 0
            height: d ? (across ? d.h : dividers.grab) : 0
            Rectangle {
                x: divider.across ? (dividers.grab - FiliTheme.borderWidth) / 2 : 0
                y: divider.across ? 0 : (dividers.grab - FiliTheme.borderWidth) / 2
                width: divider.across ? FiliTheme.borderWidth : parent.width
                height: divider.across ? parent.height : FiliTheme.borderWidth
                color: drag.pressed || drag.containsMouse ? FiliTheme.accentColor : FiliTheme.border
            }
            MouseArea {
                id: drag
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: divider.across ? Qt.SplitHCursor : Qt.SplitVCursor
                onPositionChanged: m => {
                    if (!pressed || !divider.d)
                        return;
                    const p = mapToItem(dividers.view, m.x, m.y);
                    dividers.view.setRatio(divider.d, divider.across ? p.x : p.y);
                }
                onDoubleClicked: if (divider.d) { divider.d.node.ratio = 0.5; dividers.view.layout(); dividers.moved(divider.d) }
                onPressed: dividers.view.dragging = true
                onReleased: { dividers.view.dragging = false; dividers.moved(divider.d); dividers.view.focusActive() }
                onCanceled: dividers.view.dragging = false
            }
        }
    }
}
