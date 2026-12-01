import QtQuick

// Block (rectangular) selection of a read-only text: Ctrl + drag selects only the text inside the rectangle, line by line
// (a column of a table, the messages of a log without their times). The rule of every fili-* application (HIG §text).
//
//     TextEdit { id: edit; readOnly: true; selectByMouse: true }
//     FiliBlockSelect { id: block; target: edit; flick: flickable }
//
// A plain drag stays the text's own selection; a Ctrl+click without a drag stays a click (links). The highlight is drawn
// under the glyphs of `target`. Ctrl+C copies it, Esc or a plain click clears it; the window's Copy (menu, ctl action)
// asks first: `if (block.active) block.copy(); else edit.copy()`.
Item {
    id: block

    // The TextEdit (or TextArea) whose text is selected
    property Item target: null
    // The Flickable that holds it, if any: it scrolls along when the pointer is held near its top or bottom edge
    property Flickable flick: null
    property color color: FiliTheme.selectionText
    // Takes the keyboard focus when a block is selected (Ctrl+C and Esc then work); false where another field keeps it
    // (the message field of a chat): the window's own Copy then asks `text`, or `selected(text)` is used
    property bool takeFocus: true
    // The selected text, one line per line of the rectangle (empty: no block selection)
    readonly property string text: lines.join("\n")
    readonly property bool active: lines.length > 0
    // Being dragged
    readonly property bool dragging: drag.active

    property var lines: []
    property var boxes: []     // [{x, y, w, h}] in the target's coordinates
    property point from        // the corner where the drag started, in the target's coordinates
    property point to

    signal selected(string text)

    width: 0
    height: 0

    // Selects the text inside the rectangle between two corners (target's coordinates); also for tests and ctl actions
    function selectRect(x0, y0, x1, y1) {
        if (!target)
            return;
        const left = Math.min(x0, x1), right = Math.max(x0, x1), top = Math.min(y0, y1), bottom = Math.max(y0, y1);
        const ls = [], bs = [];
        let y = Math.max(0, top);
        // Visual line by visual line: the line at `y`, then the one just under it
        for (let guard = 0; guard < 100000 && y <= bottom && y < target.height; guard++) {
            const line = target.positionToRectangle(target.positionAt(left, y));
            if (line.height <= 0)
                break;
            const mid = line.y + line.height / 2;
            if (line.y + line.height > top && line.y < bottom) {
                let a = target.positionAt(left, mid), b = target.positionAt(right, mid);
                if (a > b)
                    [a, b] = [b, a];
                const ra = target.positionToRectangle(a), rb = target.positionToRectangle(b);
                // positionAt keeps to the line: past its end it gives the end of the line
                ls.push(b > a && Math.abs(rb.y - line.y) < line.height / 2 ? target.getText(a, b) : "");
                if (b > a && rb.x > ra.x)
                    bs.push({ x: ra.x, y: line.y, w: rb.x - ra.x, h: line.height });
            }
            y = line.y + line.height + 0.5;
        }
        // No text at all in the rectangle: nothing selected
        while (ls.length && ls[ls.length - 1].trim() === "")
            ls.pop();
        while (ls.length && ls[0].trim() === "")
            ls.shift();
        lines = ls.map(l => l.replace(/\s+$/, ""));
        boxes = lines.length ? bs : [];
        if (lines.length)
            selected(text);
    }
    function clear() {
        lines = [];
        boxes = [];
    }
    // Puts the selected text on the clipboard; false when there is no block selection
    function copy() {
        if (!active)
            return false;
        clip.text = text;
        clip.selectAll();
        clip.copy();
        clip.text = "";
        return true;
    }

    // Clipboard writer (TextEdit.copy is the only way from QML)
    TextEdit { id: clip; visible: false; textFormat: TextEdit.PlainText }

    // The highlight, under the glyphs of the target (a child with a negative z is drawn before its parent's content)
    Item {
        parent: block.target
        anchors.fill: parent
        z: -1
        Repeater {
            model: block.boxes
            Rectangle {
                required property var modelData
                x: modelData.x
                y: modelData.y
                width: modelData.w
                height: modelData.h
                color: block.color
            }
        }
        // The rectangle being drawn
        Rectangle {
            visible: drag.active
            x: Math.min(block.from.x, block.to.x)
            y: Math.min(block.from.y, block.to.y)
            width: Math.abs(block.to.x - block.from.x)
            height: Math.abs(block.to.y - block.from.y)
            color: "transparent"
            border.width: 1
            border.color: FiliTheme.textSecondary
        }
    }

    // Above the target: takes a press only with Ctrl (any other goes on to the text, its selection and its links)
    MouseArea {
        id: drag
        parent: block.target
        anchors.fill: parent
        z: 1
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        property bool active: false
        property point press
        onPressed: m => {
            if (!(m.modifiers & Qt.ControlModifier)) {
                m.accepted = false;
                block.clear();
                return;
            }
            press = Qt.point(m.x, m.y);
            active = false;
        }
        onPositionChanged: m => {
            if (!active) {
                if (Math.abs(m.x - press.x) < 4 && Math.abs(m.y - press.y) < 4)
                    return;
                active = true;
                block.from = press;
                if (block.target.deselect)
                    block.target.deselect();
                if (block.takeFocus)
                    block.forceActiveFocus();
            }
            block.to = Qt.point(m.x, m.y);
            block.selectRect(block.from.x, block.from.y, block.to.x, block.to.y);
            if (block.flick) {
                const q = mapToItem(block.flick, m.x, m.y);
                edge.dy = q.y < 24 ? -16 : q.y > block.flick.height - 24 ? 16 : 0;
            }
        }
        onReleased: m => {
            edge.dy = 0;
            if (active) {
                active = false;
                return;
            }
            // A Ctrl+click without a drag: still a click on a link
            block.clear();
            const link = block.target.linkAt ? block.target.linkAt(m.x, m.y) : "";
            if (link)
                block.target.linkActivated(link);
        }
        onCanceled: { active = false; edge.dy = 0; }
    }
    // Scrolls while the pointer is held at an edge; the rectangle follows the content
    Timer {
        id: edge
        property real dy: 0
        interval: 30
        repeat: true
        running: dy !== 0 && block.flick !== null
        onTriggered: {
            const f = block.flick;
            const y = Math.max(0, Math.min(f.contentHeight - f.height, f.contentY + dy));
            const moved = y - f.contentY;
            if (moved === 0)
                return;
            f.contentY = y;
            block.to = Qt.point(block.to.x, block.to.y + moved);
            block.selectRect(block.from.x, block.from.y, block.to.x, block.to.y);
        }
    }

    Keys.onPressed: e => {
        if (e.matches(StandardKey.Copy) && block.active) {
            block.copy();
            e.accepted = true;
        } else if (e.key === Qt.Key_Escape && block.active) {
            block.clear();
            e.accepted = true;
        }
    }
}
