// Text button (toolbars, status bar, confirmation): hover surfaceHover, pressed surfaceActive. Reachable with Tab,
// activated by Return, Enter or Space (the superset of the variants found in the applications).
// primary: text in accentColor (default action). `iconName`: a FiliIcon (plus, pencil…) before the label, in the text colour; use it
// for "New" or "Add" instead of typing a "+" in the label.
// Narrower than its label (a button under a card of a diagram): the label ends in "…" and stays inside, and the whole
// label shows as the tooltip of the owner if it gives one; it never runs out of the button.
// filled: the one main action of a window header (Write in Facteur): 30 high, radius 8, filled with the accent, label and icon in
// the window background colour; hover `accentBright`. One per window at most.
import QtQuick

Rectangle {
    id: b
    property string label
    property bool primary: false
    property bool filled: false
    property string iconName
    property bool enabledState: true
    signal clicked()

    readonly property int pad: filled ? FiliTheme.space4 : FiliTheme.space3
    readonly property real iconPart: iconName !== "" ? (filled ? 16 : 14) + content.spacing : 0
    // The label's own width, not the row's: the row is as wide as the label once it is cut
    readonly property bool cut: text.implicitWidth > width - 2 * pad - iconPart
    implicitWidth: iconPart + text.implicitWidth + 2 * pad
    implicitHeight: filled ? 30 : 22
    radius: filled ? 8 : FiliTheme.radiusControl
    color: filled ? (!enabledState ? FiliTheme.surface : area.pressed ? FiliTheme.alpha(FiliTheme.accentBright, 0.85) : area.containsMouse ? FiliTheme.accentBright : FiliTheme.accentColor)
                  : !enabledState ? "transparent" : area.pressed ? FiliTheme.surfaceActive : area.containsMouse ? FiliTheme.surfaceHover : "transparent"
    border.width: primary && !filled ? 1 : 0
    border.color: FiliTheme.accentColor
    activeFocusOnTab: enabledState
    Accessible.role: Accessible.Button
    Accessible.name: label
    Keys.onReturnPressed: if (enabledState) b.clicked()
    Keys.onEnterPressed: if (enabledState) b.clicked()
    Keys.onSpacePressed: if (enabledState) b.clicked()
    FocusRing {}

    FiliOrnament { slot: "button"; tiled: true; visible: present && b.filled; anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1; topMargin: -3 } }
    Row {
        id: content
        anchors.centerIn: parent
        spacing: b.filled ? FiliTheme.space2 : FiliTheme.space1 + 2
        FiliIcon {
            visible: b.iconName !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: b.iconName
            size: b.filled ? 16 : 14
            color: text.color
        }
        Text {
            id: text
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, Math.min(implicitWidth, b.width - 2 * b.pad - b.iconPart))
            elide: Text.ElideRight
            text: b.label
            font.family: FiliTheme.font
            font.pixelSize: b.filled ? FiliTheme.size : FiliTheme.sizeList
            font.weight: b.filled ? Font.Medium : Font.Normal
            color: !b.enabledState ? FiliTheme.muted : b.filled ? FiliTheme.background : b.primary ? FiliTheme.accentColor : FiliTheme.text
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: b.enabledState
        onClicked: b.clicked()
    }
}
