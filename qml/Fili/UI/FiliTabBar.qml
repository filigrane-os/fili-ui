// The tab row of every Filigrane application (view filters, categories, folders, conversations): a band `tabBarHeight` (40) high,
// `background`, a 1 px `divider` line below; tabs the full height of the band from `margin`, square, equal widths between 80 and
// 180, a 1 px `divider` between them, label in `sizeList`. The current tab is on `selection` (a lighter tone, never the accent)
// with its label in `text`; the others transparent in `textSecondary`; hover `hoverFill`. No pill, no underline.
//
// A tab can always be moved, closed and detached, the same way everywhere:
//  - move: drag it sideways, it follows the pointer and the others make room; `reordered(from, to)` on release (the owner reorders
//    its model). Keyboard: Ctrl+Shift+Left / Right.
//  - close: the × that shows on hover and on the current tab, a middle click, or Delete; `closeRequested(index)`.
//  - detach: drag it far from the bar (it turns half transparent) and release: `detachRequested(index)`, the owner makes a window of it.
//    Before that, `dropInto(index, x, y)` (a function, window coordinates) may take the tab where it was let go, such as a split of
//    the owner's view; `tabDragMoved(index, x, y)` follows the pointer meanwhile (to show where it would go), `tabDragEnded()` after.
//  - many tabs: below 80 each the row scrolls with the wheel (`overflows`) and keeps the current tab in view.
//  - also: `contextRequested(index, x, y)` on right click, `addRequested()` for the + button (`addable`), files dragged over a tab
//    (`tabDropped(index, drop)`; hovering one for `springDelay` ms selects it, so the target can be chosen in the view).
//  - something of the owner dragged over the row (such as a pane): `indexAt(x, y)` (window coordinates) says which tab is under the
//    pointer (`count` past the last one, -1 off the row) and `dropTarget` marks it (`count`: the + button or the space after the tabs).
// model = [label, …] or [{ label, count, icon, iconColor, spin, closable, compact }, …] (`count`: a muted figure after the label, such as unread
// messages; `icon`: the name of a FiliIcon shown before the label, in `iconColor` (a colour, `textSecondary` by default), turning
// while `spin` is true and the window is active: a command running, a conversation loading; `dots`: colours of small discs shown
// before the label, such as the platforms of a conversation; `compact`: the tab is only its icon, `compactWidth` wide, its label
// in the tooltip and no ×, such as a pinned tab: it still closes with a middle click or Delete when `closable`).
// Tab and Left / Right choose a tab, Return or Space too.
import QtQuick
import QtQuick.Window

Rectangle {
    id: bar
    property var model: []
    property int currentIndex: 0
    property bool closable: true
    property bool detachable: true
    property bool addable: false
    property int springDelay: 700
    // function(index, x, y): true when the owner takes the tab let go far from the bar at that point of the window (no detach then)
    property var dropInto: null
    // A tab (or `count`: the end of the row) marked as the target of something dragged over the row; -1 none
    property int dropTarget: -1
    function indexAt(x, y) {
        const p = strip.mapFromItem(null, x, y);
        if (!visible || p.y < 0 || p.y > bar.height || p.x < 0 || p.x > strip.width)
            return -1;
        const at = p.x + scrollX;
        for (let i = 0; i < count; i++)
            if (at < lefts[i + 1])
                return i;
        return count;
    }
    signal tabClicked(int index)
    signal closeRequested(int index)
    signal detachRequested(int index)
    signal reordered(int from, int to)
    signal addRequested()
    signal contextRequested(int index, real x, real y)
    signal tabDropped(int index, var drop)
    signal tabDragMoved(int index, real x, real y)
    signal tabDragEnded()

    // The tab picked up and the place it would take (-1: no drag), the sideways move of the picked tab, and whether it is far
    // enough from the bar to become a window
    property int dragFrom: -1
    property int dragTo: -1
    property real dragDx: 0
    property bool leaving: false

    readonly property int count: model.length
    readonly property int addWidth: addable ? 36 + FiliTheme.borderWidth : 0
    // A compact tab (`compact: true`): its icon alone, square with the band
    property real compactWidth: FiliTheme.tabBarHeight
    function compactOf(m) { return typeof m === "object" && m !== null && !!m.compact; }
    readonly property var compacts: (model || []).map(m => bar.compactOf(m))
    readonly property int compactCount: compacts.filter(c => c).length
    // Equal widths for the other tabs, like Casier's tabs: the row shrinks to 80 before it overflows
    property real maxTabWidth: 180
    readonly property real tabWidth: Math.max(80, Math.min(maxTabWidth, (width - 2 * FiliTheme.margin - addWidth - compactCount * (compactWidth + FiliTheme.borderWidth)) / Math.max(1, count - compactCount) - FiliTheme.borderWidth))
    // The room of a tab that is not compact, its line included
    readonly property real slot: tabWidth + FiliTheme.borderWidth
    function widthOf(i) { return compacts[i] ? compactWidth : tabWidth; }
    function slotOf(i) { return widthOf(i) + FiliTheme.borderWidth; }
    // Where each tab starts in the row; lefts[count] is the end of the last one
    readonly property var lefts: {
        const l = [];
        let x = 0;
        for (let i = 0; i < count; i++) {
            l.push(x);
            x += compacts[i] ? compactWidth + FiliTheme.borderWidth : slot;
        }
        l.push(x);
        return l;
    }
    function leftOf(i) { return lefts[Math.max(0, Math.min(i, count))]; }
    // The place a tab picked at `from` takes when moved by `dx`: once its leading edge is past the middle of a tab, it takes that
    // tab's place (an edge, not its middle: a wide tab still passes a compact one at the start of the row)
    function placeOf(from, dx) {
        const left = leftOf(from) + dx, right = left + slotOf(from);
        let to = from;
        for (let j = 0; j < count; j++) {
            const mid = leftOf(j) + slotOf(j) / 2;
            if (j > from && dx > 0 && right >= mid)
                to++;
            else if (j < from && dx < 0 && left <= mid)
                to--;
        }
        return to;
    }

    // More tabs than room (each tab keeps 80 at least): the wheel scrolls the row, and the current tab is brought into view
    property real scrollX: 0
    readonly property real viewWidth: width - 2 * FiliTheme.margin
    readonly property real contentWidth: lefts[count] + addWidth
    readonly property bool overflows: contentWidth - FiliTheme.space3 > viewWidth + 0.5
    function clampScroll(v) { return Math.max(0, Math.min(v, Math.max(0, contentWidth - FiliTheme.space3 - viewWidth))); }
    function showCurrent() {
        if (!overflows) { scrollX = 0; return; }
        const left = leftOf(currentIndex), right = left + widthOf(currentIndex);
        if (left < scrollX) scrollX = clampScroll(left);
        else if (right > scrollX + viewWidth) scrollX = clampScroll(right - viewWidth);
        else scrollX = clampScroll(scrollX);
    }
    onCurrentIndexChanged: showCurrent()
    onWidthChanged: showCurrent()
    onCountChanged: showCurrent()

    implicitHeight: FiliTheme.tabBarHeight
    color: FiliTheme.background

    function labelOf(m) { return typeof m === "string" ? m : m.label; }
    function countOf(m) { return typeof m === "string" ? "" : (m.count ?? ""); }
    function dotsOf(m) { return typeof m === "string" ? [] : (m.dots ?? []); }
    // A tab can opt out of closing (`closable: false`, such as the fixed categories of a mailbox)
    function closableOf(m) { return bar.closable && (typeof m === "string" || m.closable !== false); }
    function iconOf(m) { return typeof m === "string" ? "" : (m.icon ?? ""); }
    // Sideways shift of a tab that is not the picked one: it makes room for it
    function shiftOf(i) {
        if (dragFrom < 0 || i === dragFrom)
            return 0;
        if (dragFrom < i && i <= dragTo)
            return -slotOf(dragFrom);
        if (dragTo <= i && i < dragFrom)
            return slotOf(dragFrom);
        return 0;
    }

    Item {
        id: strip
        x: FiliTheme.margin
        width: parent.width - 2 * FiliTheme.margin
        // The tabs take the whole band, down to its line
        height: parent.height - FiliTheme.borderWidth
        clip: bar.overflows && bar.dragFrom < 0
        WheelHandler {
            enabled: bar.overflows
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => bar.scrollX = bar.clampScroll(bar.scrollX - (event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y))
        }
        Repeater {
            id: rep
            model: bar.model
            Rectangle {
                id: tab
                required property var modelData
                required property int index
                readonly property bool current: index === bar.currentIndex
                readonly property bool picked: bar.dragFrom === index
                readonly property bool compact: bar.compacts[index] === true
                x: bar.leftOf(index) - bar.scrollX + (picked ? bar.dragDx : bar.shiftOf(index))
                width: bar.widthOf(index)
                height: strip.height
                z: picked ? 10 : 0
                opacity: picked && bar.leaving ? 0.45 : picked ? 0.9 : 1
                color: current ? FiliTheme.selection : area.containsMouse || drop.containsDrag || bar.dropTarget === index ? FiliTheme.hoverFill : "transparent"
                border.width: drop.containsDrag || bar.dropTarget === index ? 1 : 0
                border.color: FiliTheme.accentColor
                activeFocusOnTab: true
                Accessible.role: Accessible.PageTab
                Accessible.name: bar.labelOf(modelData)
                Accessible.selected: current
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) {
                        const d = e.key === Qt.Key_Left ? -1 : 1, to = index + d;
                        FiliHost.keyboard();
                        if (to >= 0 && to < bar.count) {
                            if (e.modifiers & Qt.ShiftModifier && e.modifiers & Qt.ControlModifier)
                                bar.reordered(index, to);
                            else
                                bar.tabClicked(to);
                        }
                    } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
                        FiliHost.keyboard();
                        bar.tabClicked(index);
                    } else if (e.key === Qt.Key_Delete && bar.closableOf(modelData)) {
                        FiliHost.keyboard();
                        bar.closeRequested(index);
                    } else {
                        return;
                    }
                    e.accepted = true;
                }
                FocusRing { gap: 0 }
                // Files dragged over a tab: they can be dropped on it; resting on it for a moment selects it. Not on the current
                // tab: that would be its own view
                DropArea {
                    id: drop
                    anchors.fill: parent
                    enabled: !tab.current
                    keys: ["text/uri-list"]
                    onEntered: spring.restart()
                    onExited: spring.stop()
                    onDropped: d => {
                        spring.stop();
                        bar.tabDropped(tab.index, d);
                    }
                    Timer {
                        id: spring
                        interval: bar.springDelay
                        onTriggered: bar.tabClicked(tab.index)
                    }
                }
                FiliIcon {
                    id: tabIcon
                    visible: name !== ""
                    anchors { left: tab.compact ? undefined : parent.left; leftMargin: FiliTheme.space3; horizontalCenter: tab.compact ? parent.horizontalCenter : undefined; verticalCenter: parent.verticalCenter }
                    name: bar.iconOf(tab.modelData)
                    size: tab.compact ? 16 : 12
                    color: typeof tab.modelData === "object" && tab.modelData.iconColor ? tab.modelData.iconColor : tab.compact && tab.current ? FiliTheme.text : FiliTheme.textSecondary
                    RotationAnimator on rotation {
                        running: typeof tab.modelData === "object" && !!tab.modelData.spin && !!Window.window && Window.window.active
                        from: 0; to: 360; duration: 1400; loops: Animation.Infinite
                    }
                }
                // A compact tab without icon: the first letter of its label
                Text {
                    visible: tab.compact && !tabIcon.visible
                    anchors.centerIn: parent
                    text: bar.labelOf(tab.modelData).charAt(0).toUpperCase()
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeList
                    font.weight: FiliTheme.weightAccent
                    color: tab.current ? FiliTheme.text : FiliTheme.textSecondary
                }
                // The label of a compact tab, in the window's tooltip (its `showTip`, as FiliIconButton)
                Timer {
                    id: tipTimer
                    interval: 450
                    onTriggered: {
                        const w = tab.Window.window;
                        if (w && w.showTip)
                            w.showTip(tab, bar.labelOf(tab.modelData));
                    }
                }
                function hideTip() {
                    tipTimer.stop();
                    const w = tab.Window.window;
                    if (w && w.hideTip)
                        w.hideTip(tab);
                }
                readonly property bool tipWanted: compact && area.containsMouse && bar.dragFrom < 0
                onTipWantedChanged: tipWanted ? tipTimer.restart() : hideTip()
                Component.onDestruction: hideTip()
                Row {
                    id: tabDots
                    visible: !tab.compact && bar.dotsOf(tab.modelData).length > 0
                    anchors { left: parent.left; leftMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Repeater {
                        model: bar.dotsOf(tab.modelData)
                        Rectangle { required property string modelData; width: 8; height: 8; radius: 4; color: modelData }
                    }
                }
                // The line between two tabs (on the right of each, the first one also on its left)
                Rectangle {
                    visible: tab.index === 0
                    x: -FiliTheme.borderWidth
                    width: FiliTheme.borderWidth
                    height: parent.height
                    color: FiliTheme.divider
                }
                Rectangle {
                    x: parent.width
                    width: FiliTheme.borderWidth
                    height: parent.height
                    color: FiliTheme.divider
                }
                Text {
                    id: label
                    visible: !tab.compact
                    anchors { left: tabDots.visible ? tabDots.right : tabIcon.visible ? tabIcon.right : parent.left; leftMargin: tabDots.visible || tabIcon.visible ? FiliTheme.space2 : FiliTheme.space4; right: countText.visible ? countText.left : closeX.left; rightMargin: FiliTheme.space1; verticalCenter: parent.verticalCenter }
                    text: bar.labelOf(tab.modelData)
                    elide: Text.ElideRight
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeList
                    font.weight: tab.current ? FiliTheme.weightAccent : Font.Normal
                    color: tab.current ? FiliTheme.text : FiliTheme.textSecondary
                }
                Text {
                    id: countText
                    visible: text !== "" && !closeX.visible && !tab.compact
                    anchors { right: parent.right; rightMargin: FiliTheme.space4; verticalCenter: parent.verticalCenter }
                    text: bar.countOf(tab.modelData)
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                    color: FiliTheme.muted
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    property real pressX: 0
                    property bool wasDrag: false
                    preventStealing: wasDrag
                    cursorShape: bar.dragFrom === tab.index ? Qt.ClosedHandCursor : Qt.ArrowCursor
                    // Far from the bar (above, well below it, or outside the window): the tab will become a window
                    function outsideAt(p) {
                        const w = Window.window;
                        return p.y < -24 || p.y > bar.mapToItem(null, 0, bar.height).y + 48 || p.x < -24 || (!!w && p.x > w.width + 24);
                    }
                    onPressed: e => {
                        tab.hideTip();
                        pressX = area.mapToItem(bar, e.x, 0).x;
                        wasDrag = false;
                    }
                    onPositionChanged: e => {
                        if (!pressed || !(pressedButtons & Qt.LeftButton))
                            return;
                        // Window point taken before the tab moves: the event is relative to where the tab was
                        const dx = area.mapToItem(bar, e.x, 0).x - pressX, p = area.mapToItem(null, e.x, e.y);
                        if (bar.dragFrom < 0 && Math.abs(dx) < 8 && !outsideAt(p))
                            return;
                        bar.dragFrom = tab.index;
                        wasDrag = true;
                        // Stays in the row: from the first to the last tab
                        bar.dragDx = Math.max(-bar.leftOf(tab.index), Math.min(bar.leftOf(bar.count) - bar.slotOf(tab.index) - bar.leftOf(tab.index), dx));
                        bar.dragTo = Math.max(0, Math.min(bar.count - 1, bar.placeOf(tab.index, bar.dragDx)));
                        bar.leaving = (bar.detachable || !!bar.dropInto) && outsideAt(p);
                        bar.tabDragMoved(tab.index, p.x, p.y);
                    }
                    onReleased: e => {
                        if (bar.dragFrom !== tab.index)
                            return;
                        const from = bar.dragFrom, to = bar.dragTo, detach = bar.leaving;
                        bar.dragFrom = -1;
                        bar.dragTo = -1;
                        bar.dragDx = 0;
                        bar.leaving = false;
                        bar.tabDragEnded();
                        const p = area.mapToItem(null, e.x, e.y);
                        if (detach && bar.dropInto && bar.dropInto(from, p.x, p.y))
                            return;
                        if (detach && bar.detachable)
                            bar.detachRequested(from);
                        else if (!detach && to !== from)
                            bar.reordered(from, to);
                    }
                    onCanceled: {
                        bar.dragFrom = -1;
                        bar.dragTo = -1;
                        bar.dragDx = 0;
                        bar.leaving = false;
                        bar.tabDragEnded();
                    }
                    onClicked: e => {
                        if (wasDrag) {
                            wasDrag = false;
                            return;
                        }
                        if (e.button === Qt.MiddleButton) {
                            if (bar.closableOf(tab.modelData))
                                bar.closeRequested(tab.index);
                        } else if (e.button === Qt.RightButton) {
                            const p = area.mapToItem(null, e.x, e.y);
                            bar.contextRequested(tab.index, p.x, p.y);
                        } else {
                            FiliHost.backend && (FiliHost.backend.keyNav = false);
                            bar.tabClicked(tab.index);
                        }
                    }
                }
                // The ×: on hover and on the current tab
                Text {
                    id: closeX
                    visible: !tab.compact && bar.closableOf(tab.modelData) && (area.containsMouse || xHit.containsMouse || tab.current)
                    anchors { right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                    text: "×"
                    font.pixelSize: 16
                    color: xHit.containsMouse ? FiliTheme.danger : FiliTheme.muted
                    Accessible.role: Accessible.Button
                    Accessible.name: "Close tab"
                    MouseArea {
                        id: xHit
                        anchors { fill: parent; margins: -5 }
                        hoverEnabled: true
                        onClicked: bar.closeRequested(tab.index)
                    }
                }
            }
        }
        // The + button after the last tab
        Rectangle {
            visible: bar.addable
            x: bar.leftOf(bar.count) - bar.scrollX
            width: 36
            height: strip.height
            color: addArea.containsMouse || bar.dropTarget === bar.count ? FiliTheme.surfaceHover : "transparent"
            border.width: bar.dropTarget === bar.count ? 1 : 0
            border.color: FiliTheme.accentColor
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "New tab"
            Keys.onReturnPressed: { FiliHost.keyboard(); bar.addRequested(); }
            Keys.onSpacePressed: { FiliHost.keyboard(); bar.addRequested(); }
            FocusRing { gap: 0 }
            Text { anchors.centerIn: parent; text: "+"; font.pixelSize: 16; color: addArea.containsMouse ? FiliTheme.text : FiliTheme.muted }
            MouseArea { id: addArea; anchors.fill: parent; hoverEnabled: true; onClicked: bar.addRequested() }
        }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: FiliTheme.borderWidth
        color: FiliTheme.divider
    }
}
