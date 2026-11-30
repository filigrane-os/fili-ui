// Back / forward arrows at the left of a header (a window with a history): two buttons of 30 x 30 side by side, no frame; hover
// `surfaceHover`, pressed `surfaceActive`; an arrow greys out (`muted`) when it has nowhere to go. On the accent band of a header
// that waits for the user, `accented` with `ink` draws them in tints of it.
import QtQuick

Item {
    id: c
    property bool canBack: false
    property bool canForward: false
    property bool accented: false
    property color ink: FiliTheme.text
    // Names of the two buttons (tooltips and accessibility): "Back" / "Forward", or "Previous message" / "Next message"
    property string backTip: "Back"
    property string forwardTip: "Forward"
    signal back()
    signal forward()

    implicitWidth: 2 * 30 + FiliTheme.space1
    implicitHeight: 30

    FiliIconButton {
        width: 30
        height: 30
        iconSize: 18
        accented: c.accented
        ink: c.ink
        name: "chevron-left"
        tip: c.backTip
        enabledState: c.canBack
        onClicked: c.back()
    }
    FiliIconButton {
        x: 30 + FiliTheme.space1
        width: 30
        height: 30
        iconSize: 18
        accented: c.accented
        ink: c.ink
        name: "chevron-right"
        tip: c.forwardTip
        enabledState: c.canForward
        onClicked: c.forward()
    }
}
