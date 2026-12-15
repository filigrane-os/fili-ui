// The tools of a pane, laid at its top right while the pointer is over it: Split Right, Split Down, a grip that
// moves the pane with the mouse (FiliPaneDrop shows where it would go) and Close Pane (hidden when `closable` is false,
// as for the last pane of a tab). They are faded, so the text under them stays readable, until the pointer is on them. The owner shows them (`opacity`, from its own
// hover plus `hovered` here: a handler of their own on each pane costs CPU at rest) and decides what a drop does.
// The grip reports the pointer in window coordinates once it moved past a few pixels.
import QtQuick
import QtQuick.Window

Rectangle {
    id: tools

    // The grip shows (a pane that can go somewhere else)
    property bool movable: true
    // The close button shows (a pane that can go away)
    property bool closable: true
    // The pointer is over one of the tools
    readonly property bool hovered: splitRight.containsMouse || splitDown.containsMouse || grip.containsMouse || close.containsMouse
    // The grip is held: keep the tools on screen meanwhile (hiding the grip would end the drag)
    readonly property bool dragging: grip.pressed
    signal splitRequested(string dir)
    signal closeRequested()
    signal dragMoved(real x, real y)
    signal dragEnded()
    signal dragCanceled()

    width: row.width + 2 * FiliTheme.space1
    height: 28
    radius: FiliTheme.radiusControl
    color: FiliTheme.background
    border.width: FiliTheme.borderWidth
    border.color: FiliTheme.border
    opacity: over.hovered || dragging ? 1 : 0.3
    Behavior on opacity { NumberAnimation { duration: 120 } }
    HoverHandler { id: over }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: FiliTheme.space1
        FiliIconButton {
            id: splitRight
            name: "layout-right"
            tip: FiliHost.tr("Split Right")
            onClicked: tools.splitRequested("right")
        }
        FiliIconButton {
            id: splitDown
            name: "layout-below"
            tip: FiliHost.tr("Split Down")
            onClicked: tools.splitRequested("down")
        }
        Item {
            visible: tools.movable
            width: 24
            height: 24
            anchors.verticalCenter: parent.verticalCenter
            Accessible.role: Accessible.Button
            Accessible.name: FiliHost.tr("Move Pane")
            Rectangle {
                anchors.fill: parent
                radius: FiliTheme.radiusControl
                color: grip.containsMouse || grip.pressed ? FiliTheme.surfaceHover : "transparent"
            }
            FiliIcon {
                anchors.centerIn: parent
                name: "move"
                size: 14
                color: grip.containsMouse || grip.pressed ? FiliTheme.text : FiliTheme.textSecondary
            }
            MouseArea {
                id: grip
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point from: Qt.point(0, 0)
                property bool moved: false
                function tip(on) {
                    const w = tools.Window.window;
                    if (on && w && w.showTip)
                        w.showTip(grip, FiliHost.tr("Move Pane"));
                    else if (!on && w && w.hideTip)
                        w.hideTip(grip);
                }
                onPressed: m => { from = mapToItem(null, m.x, m.y); moved = false; tip(false) }
                onPositionChanged: m => {
                    if (!pressed)
                        return;
                    const p = mapToItem(null, m.x, m.y);
                    if (!moved && Math.abs(p.x - from.x) + Math.abs(p.y - from.y) < 6)
                        return;
                    moved = true;
                    tools.dragMoved(p.x, p.y);
                }
                onReleased: if (moved) tools.dragEnded()
                onCanceled: if (moved) tools.dragCanceled()
                onEntered: tip(true)
                onExited: tip(false)
            }
        }
        FiliIconButton {
            id: close
            visible: tools.closable
            name: "x"
            tip: FiliHost.tr("Close Pane")
            onClicked: tools.closeRequested()
        }
    }
}
