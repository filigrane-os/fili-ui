// Header of a window (44): `leading` (the back/forward arrows), title (`sizeList` over a `sizeSmall` line when there is a second line, the pair centred vertically;
// the second line, counts and states, is in the `mono` font), `tools` of the view,
// then the close button at the far right when `closeButton` is on. Background `background`, a 1 px `border` line below. No
// title bar or menu is drawn in the window: the window title lives in the fili-bar.
// Children go to `tools` (right, before the close button); `leading` is for what sits left of the title.
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: h
    property string title
    property string subtitle
    property bool closeButton: false
    default property alias tools: toolsRow.data
    property alias leading: leadingRow.data
    signal closeRequested()

    implicitHeight: FiliTheme.toolbarHeight
    color: FiliTheme.background

    FiliWindowDecor {}
    RowLayout {
        id: leadingRow
        anchors { left: parent.left; leftMargin: FiliTheme.margin; verticalCenter: parent.verticalCenter }
        spacing: FiliTheme.space3
    }
    // The two lines are one block, centred vertically in the header: from the top of the tallest letters of the title to the baseline of
    // the second line, `linePitch` apart (baseline to baseline). Measured with the font (letter height, baseline), not with line
    // boxes, so it holds for any font of the theme. A title alone is centred too.
    readonly property int linePitch: FiliTheme.sizeList + 2
    readonly property real blockHeight: capHeight + linePitch
    readonly property bool twoLines: subtitle !== ""
    // Where the baselines are, in the header (tests); `capHeight` is the height of the tallest letters (capitals and ascenders)
    readonly property real titleBaseline: block.y + titleText.y + titleText.baselineOffset
    readonly property real subtitleBaseline: block.y + subtitleText.y + subtitleText.baselineOffset
    // The glyph box of "Hl", read again when the font arrives (a function call alone binds to nothing). In a running
    // application it can come back as 1 px (seen in Facteur): then 0.8 of the font size, the measure of Jost
    readonly property real capHeight: { const t = (titleMetrics.font, Math.ceil(titleMetrics.tightBoundingRect("Hl").height)); return t >= titleText.font.pixelSize * 0.5 ? t : Math.ceil(titleText.font.pixelSize * 0.8); }
    Item {
        id: block
        anchors { left: leadingRow.right; leftMargin: leadingRow.visibleChildren.length > 0 ? FiliTheme.space3 : 0; right: toolsRow.left; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
        height: h.twoLines ? h.blockHeight : titleText.height
        FontMetrics { id: titleMetrics; font: titleText.font }
        Text {
            id: titleText
            width: parent.width
            y: h.twoLines ? Math.ceil(h.capHeight - baselineOffset) : 0
            text: h.title
            elide: Text.ElideRight
            font.family: FiliTheme.font
            // A title alone is in `size`; with a second line the pair is `sizeList` + `sizeSmall`
            font.pixelSize: h.twoLines ? FiliTheme.sizeList : FiliTheme.size
            font.weight: FiliTheme.weightAccent
            color: FiliTheme.text
        }
        Text {
            id: subtitleText
            visible: h.twoLines
            width: parent.width
            y: h.blockHeight - baselineOffset
            text: h.subtitle
            elide: Text.ElideRight
            font.family: FiliTheme.mono
            font.pixelSize: FiliTheme.sizeSmall
            color: FiliTheme.textSecondary
        }
    }
    // A layout, not a Row: it centres each tool vertically whatever its height (a capsule of 30 beside buttons of 24)
    RowLayout {
        id: toolsRow
        anchors { right: closeRect.visible ? closeRect.left : parent.right; rightMargin: closeRect.visible ? FiliTheme.space3 : FiliTheme.margin; verticalCenter: parent.verticalCenter }
        spacing: FiliTheme.space3
    }
    Rectangle {
        id: closeRect
        visible: h.closeButton
        anchors { right: parent.right; rightMargin: (FiliTheme.toolbarHeight - 24) / 2; verticalCenter: parent.verticalCenter }
        width: 28
        height: 24
        radius: FiliTheme.radiusControl
        color: closeArea.pressed ? FiliTheme.danger : closeArea.containsMouse ? FiliTheme.alpha(FiliTheme.danger, 0.75) : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: "Close window"
        WindowGlyph {
            anchors.centerIn: parent
            kind: "close"
            width: 16
            height: 16
            color: closeArea.containsMouse ? "#ffffff" : FiliTheme.text
        }
        MouseArea {
            id: closeArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: h.closeRequested()
        }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: FiliTheme.borderWidth
        color: FiliTheme.divider
    }
}
