// One of a few choices that each need a sentence (a mode, a level), in its own frame so that they read apart: a radio
// dot, `label` and `text` under it. `selected` draws the frame in the accent on `surfaceActive`; `enabledState: false`
// greys it. `clicked()` on a click, Return or Space (the owner sets `selected`, as for FiliRadioButton). The height is
// the content's: give a width, the sentence wraps.
import QtQuick

Rectangle {
    id: c
    property string label
    property string text
    property bool selected: false
    property bool enabledState: true
    signal clicked()

    implicitWidth: 320
    implicitHeight: body.implicitHeight + 2 * FiliTheme.space3
    radius: FiliTheme.radiusControl
    color: selected ? FiliTheme.surfaceActive : area.containsMouse && enabledState ? FiliTheme.surfaceHover : FiliTheme.surface
    border.width: FiliTheme.borderWidth
    border.color: selected ? FiliTheme.accentColor : FiliTheme.border
    opacity: enabledState ? 1 : 0.4
    activeFocusOnTab: enabledState
    Accessible.role: Accessible.RadioButton
    Accessible.name: label
    Accessible.description: text
    Accessible.checked: selected
    Keys.onReturnPressed: { FiliHost.keyboard(); c.press(); }
    Keys.onSpacePressed: { FiliHost.keyboard(); c.press(); }
    function press() {
        if (enabledState)
            clicked();
    }
    FocusRing { gap: 2 }
    Rectangle {
        id: dot
        x: FiliTheme.space3
        y: FiliTheme.space3 + (title.implicitHeight - height) / 2
        width: 16
        height: 16
        radius: 8
        color: "transparent"
        border.width: FiliTheme.borderWidth
        border.color: c.selected ? FiliTheme.accentColor : FiliTheme.muted
        Rectangle {
            visible: c.selected
            anchors.centerIn: parent
            width: 8
            height: 8
            radius: 4
            color: FiliTheme.accentColor
        }
    }
    Column {
        id: body
        anchors { left: dot.right; leftMargin: FiliTheme.space2; right: parent.right; rightMargin: FiliTheme.space3 }
        y: FiliTheme.space3
        spacing: FiliTheme.space1
        Text {
            id: title
            width: parent.width
            elide: Text.ElideRight
            text: c.label
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.size
            font.weight: FiliTheme.weightAccent
            color: FiliTheme.text
        }
        Text {
            width: parent.width
            visible: text !== ""
            wrapMode: Text.Wrap
            text: c.text
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeSmall
            color: FiliTheme.textSecondary
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: c.enabledState
        cursorShape: Qt.PointingHandCursor
        onClicked: c.press()
    }
}
