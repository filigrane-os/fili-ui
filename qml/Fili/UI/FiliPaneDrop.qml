// Where a pane (or a tab) dragged with the mouse would go, drawn over a FiliSplitView: the half of the pane under the
// pointer it would take (or all of it, for an exchange), a band for a new tab when the tab row is hidden, and a label
// that follows the pointer. The owner works out the target (with the view's paneAt and its own rules) and what a drop
// does; this only shows it. Laid over the view, same rectangle.
//
// target: null, { kind: "pane", view, side: left | right | up | down | middle }, { kind: "new-tab" }, or any other
// kind the owner uses (a tab of the row, a new window…): only "pane" and "new-tab" are drawn here.
import QtQuick
import QtQuick.Window

Item {
    id: drop

    // The FiliSplitView shown
    property var view: null
    // A pane is being dragged: the label follows the pointer, the band may show
    property bool dragging: false
    property var target: null
    // The pointer, in window coordinates
    property point point: Qt.point(0, 0)
    // The label under the pointer (the dragged pane's name, or what the drop would do)
    property string label: ""
    // The new-tab band shows (dragging, the tab row hidden, more than one pane)
    property bool band: false
    property string bandText: FiliHost.tr("New Tab")
    readonly property bool bandHot: target !== null && target.kind === "new-tab"

    // A point of the window on the band
    function onBand(x, y) {
        return newTab.visible && newTab.contains(newTab.mapFromItem(null, x, y));
    }

    Rectangle {
        readonly property rect r: drop.target && drop.target.kind === "pane" && drop.view
            ? drop.view.sideRect(drop.target.view, drop.target.side) : Qt.rect(0, 0, 0, 0)
        visible: r.width > 0
        x: r.x + FiliTheme.space1
        y: r.y + FiliTheme.space1
        width: Math.max(0, r.width - 2 * FiliTheme.space1)
        height: Math.max(0, r.height - 2 * FiliTheme.space1)
        radius: FiliTheme.radiusControl
        color: FiliTheme.alpha(FiliTheme.accentColor, 0.18)
        border.width: 2
        border.color: FiliTheme.accentColor
    }
    Rectangle {
        id: newTab
        visible: drop.dragging && drop.band
        width: parent.width
        height: FiliTheme.tabBarHeight
        color: drop.bandHot ? FiliTheme.alpha(FiliTheme.accentColor, 0.25) : FiliTheme.alpha(FiliTheme.backgroundDeep, 0.92)
        border.width: drop.bandHot ? 2 : 0
        border.color: FiliTheme.accentColor
        Text {
            anchors.centerIn: parent
            text: drop.bandText
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeList
            color: drop.bandHot ? FiliTheme.text : FiliTheme.textSecondary
        }
    }
    // Above everything of the window, wherever the pointer goes
    Rectangle {
        parent: drop.Window.window ? drop.Window.window.contentItem : drop
        visible: drop.dragging && drop.label !== ""
        z: 1000
        x: drop.point.x + 12
        y: drop.point.y + 12
        width: Math.min(ghostText.implicitWidth + 2 * FiliTheme.space3, 260)
        height: 24
        radius: FiliTheme.radiusControl
        color: FiliTheme.surface
        border.width: FiliTheme.borderWidth
        border.color: FiliTheme.border
        Text {
            id: ghostText
            anchors { fill: parent; leftMargin: FiliTheme.space3; rightMargin: FiliTheme.space3 }
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: drop.label
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeSmall
            color: FiliTheme.text
        }
    }
}
