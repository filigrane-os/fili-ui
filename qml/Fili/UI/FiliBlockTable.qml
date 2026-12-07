// A Markdown table of a note as a grid of cells. A cell is typed in place; Tab and Enter move on (Tab at the last cell
// adds a row), a right click opens the row and column commands, "+" at the right and at the bottom add a column and a
// row. Every change writes the whole table back as aligned Markdown through the editor (one undo step each). A text
// that is not a table (a title underlined with dashes) stays source: `valid` is false and the row shows it as text.
import QtQuick
import Fili.UI

Item {
    id: grid
    property string source
    property var editor
    property int blockIndex: 0

    // ---- The table as data -------------------------------------------------------------------------------------
    // Cells of a line: the pipes at its ends dropped, an escaped pipe kept inside its cell
    function cellsOf(line) {
        let s = line.trim();
        if (s.startsWith("|"))
            s = s.slice(1);
        if (s.endsWith("|") && !s.endsWith("\\|"))
            s = s.slice(0, -1);
        // By hand: the JS engine of Qt has no look-behind
        const out = [];
        let cur = "";
        for (let i = 0; i < s.length; i++) {
            if (s[i] === "\\" && s[i + 1] === "|") {
                cur += "\\|";
                i++;
            } else if (s[i] === "|") {
                out.push(cur.trim());
                cur = "";
            } else {
                cur += s[i];
            }
        }
        out.push(cur.trim());
        return out;
    }
    function isDelimiter(line) {
        return /^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$/.test(line) && line.indexOf("-") >= 0;
    }
    // {head: [], align: ["", "left"|"center"|"right"], rows: [[]]} or null when the text is not a table
    function parse(text) {
        const lines = text.split("\n");
        if (lines.length < 2 || lines[0].indexOf("|") < 0 || !isDelimiter(lines[1]))
            return null;
        const head = cellsOf(lines[0]);
        const n = head.length;
        const fit = cells => { const c = cells.slice(0, n); while (c.length < n) c.push(""); return c; };
        const align = fit(cellsOf(lines[1])).map(d => d.startsWith(":") && d.endsWith(":") ? "center" : d.endsWith(":") ? "right" : d.startsWith(":") ? "left" : "");
        return { head: head, align: align, rows: lines.slice(2).filter(l => l.trim() !== "").map(l => fit(cellsOf(l))) };
    }
    function serialize(t) {
        const n = t.head.length;
        const w = [];
        for (let c = 0; c < n; c++)
            w.push(Math.max(3, t.head[c].length, ...t.rows.map(r => r[c].length)));
        const pad = (s, c) => s + " ".repeat(w[c] - s.length);
        const line = cells => "| " + cells.map((s, c) => pad(s, c)).join(" | ") + " |";
        const rule = t.align.map((a, c) => {
            const d = "-".repeat(w[c]);
            return a === "center" ? ":" + d.slice(2) + ":" : a === "right" ? d.slice(1) + ":" : a === "left" ? ":" + d.slice(1) : d;
        });
        return [line(t.head), "| " + rule.join(" | ") + " |"].concat(t.rows.map(line)).join("\n");
    }
    readonly property var table: parse(source)
    readonly property bool valid: table !== null
    readonly property int cols: valid ? table.head.length : 0
    readonly property int nrows: valid ? table.rows.length + 1 : 0
    function copy() { return JSON.parse(JSON.stringify(table)); }
    function show(s) { return s.replace(/\\\|/g, "|"); }
    // A pipe typed in a cell is escaped, one already escaped stays so
    function store(s) { return s.replace(/\n/g, " ").replace(/\\\|/g, "|").replace(/\|/g, "\\|").trim(); }
    function cellText(r, c) { return show(r === 0 ? table.head[c] : table.rows[r - 1][c]); }
    function commit(t) { editor.editTable(blockIndex, serialize(t)); }

    function setCell(r, c, text) {
        if (!valid || store(text) === (r === 0 ? table.head[c] : table.rows[r - 1][c]))
            return;
        const t = copy();
        (r === 0 ? t.head : t.rows[r - 1])[c] = store(text);
        commit(t);
    }
    function addRow(at) {
        const t = copy();
        t.rows.splice(at, 0, t.head.map(() => ""));
        commit(t);
    }
    function addColumn(at) {
        const t = copy();
        t.head.splice(at, 0, "");
        t.align.splice(at, 0, "");
        t.rows.forEach(r => r.splice(at, 0, ""));
        commit(t);
    }
    function removeRow(r) {
        if (r === 0)
            return;
        const t = copy();
        t.rows.splice(r - 1, 1);
        commit(t);
    }
    function removeColumn(c) {
        if (cols < 2)
            return;
        const t = copy();
        t.head.splice(c, 1);
        t.align.splice(c, 1);
        t.rows.forEach(r => r.splice(c, 1));
        commit(t);
    }
    function setAlign(c, a) {
        const t = copy();
        t.align[c] = a;
        commit(t);
    }

    // ---- Moving between cells ----------------------------------------------------------------------------------
    function cellItem(r, c) {
        const line = lines.itemAt(r);
        return line ? line.cell(c) : null;
    }
    function focusCell(r, c) {
        const it = cellItem(r, c);
        if (it)
            it.focusIt();
    }
    // The block above or below takes over
    function leave(down, x) {
        const i = blockIndex + (down ? 1 : -1);
        if (i >= 0 && i < editor.model.count)
            editor.focusBlockAtX(i, x, !down);
    }
    function focusFirst() { focusCell(0, 0); }
    function focusLast() { focusCell(nrows - 1, 0); }

    function openMenu(r, c, at) {
        const a = table.align[c];
        const entries = [
            { id: "row-above", label: FiliHost.tr("Insert Row Above"), enabled: r > 0 },
            { id: "row-below", label: FiliHost.tr("Insert Row Below") },
            { id: "col-left", label: FiliHost.tr("Insert Column Left") },
            { id: "col-right", label: FiliHost.tr("Insert Column Right") },
            { separator: true },
            { id: "align-left", label: FiliHost.tr("Align Left"), iconName: "align-left", checked: a === "left" },
            { id: "align-center", label: FiliHost.tr("Align Center"), iconName: "align-center", checked: a === "center" },
            { id: "align-right", label: FiliHost.tr("Align Right"), iconName: "align-right", checked: a === "right" },
            { separator: true },
            { id: "row-delete", label: FiliHost.tr("Delete Row"), enabled: r > 0, danger: true, iconName: "trash" },
            { id: "col-delete", label: FiliHost.tr("Delete Column"), enabled: cols > 1, danger: true, iconName: "trash" }
        ];
        editor.openTableMenu(at, entries, id => {
            if (id === "row-above") addRow(r - 1);
            else if (id === "row-below") addRow(r);
            else if (id === "col-left") addColumn(c);
            else if (id === "col-right") addColumn(c + 1);
            else if (id === "row-delete") removeRow(r);
            else if (id === "col-delete") removeColumn(c);
            else if (id.startsWith("align-")) setAlign(c, id.slice(6) === a ? "" : id.slice(6));
        });
    }

    // ---- Look --------------------------------------------------------------------------------------------------
    readonly property int minCol: 96
    readonly property int tool: 24
    readonly property real colWidth: cols > 0 ? Math.max(minCol, (width - tool) / cols) : minCol
    readonly property int pad: FiliTheme.space2
    height: scroller.height + addBelow.height

    Flickable {
        id: scroller
        width: parent.width
        height: body.height
        clip: true
        contentWidth: body.width
        contentHeight: body.height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        interactive: contentWidth > width
        KineticScroll {}

        Item {
            id: body
            width: grid.colWidth * grid.cols + grid.tool
            height: stack.height

            Column {
                id: stack
                Repeater {
                    id: lines
                    model: grid.nrows
                    delegate: Row {
                        id: line
                        required property int index
                        readonly property bool header: index === 0
                        // The tallest cell makes the height of the line
                        property real h: 30
                        function cell(c) { return cells.itemAt(c); }
                        function refit() {
                            let m = 30;
                            for (let k = 0; k < grid.cols; k++) {
                                const it = cells.itemAt(k);
                                if (it)
                                    m = Math.max(m, it.need);
                            }
                            h = m;
                        }
                        Repeater {
                            id: cells
                            model: grid.cols
                            onItemAdded: line.refit()
                            delegate: Rectangle {
                                id: cell
                                required property int index
                                readonly property real need: input.contentHeight + 2 * 6
                                function focusIt() { input.forceActiveFocus(); input.cursorPosition = input.length; }
                                onNeedChanged: line.refit()
                                width: grid.colWidth
                                height: line.h
                                color: line.header ? FiliTheme.surface : "transparent"
                                border.color: FiliTheme.divider
                                border.width: 1

                                TextEdit {
                                    id: input
                                    anchors { fill: parent; leftMargin: grid.pad; rightMargin: grid.pad; topMargin: 6; bottomMargin: 6 }
                                    // What the file says, until the cell is being typed
                                    readonly property string written: grid.valid && line.index < grid.nrows && cell.index < grid.cols ? grid.cellText(line.index, cell.index) : ""
                                    onWrittenChanged: if (text !== written && !activeFocus) text = written
                                    Component.onCompleted: text = written
                                    wrapMode: TextEdit.Wrap
                                    selectByMouse: true
                                    color: FiliTheme.text
                                    selectionColor: FiliTheme.selectionText
                                    selectedTextColor: FiliTheme.text
                                    font.family: FiliTheme.font
                                    font.pixelSize: grid.editor ? grid.editor.bodySize : FiliTheme.size
                                    font.weight: line.header ? FiliTheme.weightAccent : Font.Normal
                                    horizontalAlignment: {
                                        const a = grid.valid && cell.index < grid.cols ? grid.table.align[cell.index] : "";
                                        return a === "center" ? TextEdit.AlignHCenter : a === "right" ? TextEdit.AlignRight : TextEdit.AlignLeft;
                                    }
                                    function done() { grid.setCell(line.index, cell.index, text); }
                                    onActiveFocusChanged: if (!activeFocus) done()
                                    readonly property bool oneLine: contentHeight < font.pixelSize * 2.2
                                    Keys.onPressed: event => {
                                        const r = line.index, c = cell.index;
                                        const last = r === grid.nrows - 1, shift = event.modifiers & Qt.ShiftModifier;
                                        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                                            event.accepted = true;
                                            done();
                                            const back = event.key === Qt.Key_Backtab || shift;
                                            let nr = r, nc = c + (back ? -1 : 1);
                                            if (nc < 0) { nr--; nc = grid.cols - 1; }
                                            if (nc >= grid.cols) { nr++; nc = 0; }
                                            if (nr < 0)
                                                return;
                                            if (nr >= grid.nrows)
                                                grid.addRow(grid.nrows - 1);
                                            Qt.callLater(() => grid.focusCell(nr, nc));
                                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                            event.accepted = true;
                                            done();
                                            if (last)
                                                grid.addRow(grid.nrows - 1);
                                            Qt.callLater(() => grid.focusCell(r + 1, c));
                                        } else if (event.key === Qt.Key_Down && oneLine) {
                                            event.accepted = true;
                                            done();
                                            if (last)
                                                grid.leave(true, input.mapToItem(grid.editor, 0, 0).x);
                                            else
                                                Qt.callLater(() => grid.focusCell(r + 1, c));
                                        } else if (event.key === Qt.Key_Up && oneLine) {
                                            event.accepted = true;
                                            done();
                                            if (r === 0)
                                                grid.leave(false, input.mapToItem(grid.editor, 0, 0).x);
                                            else
                                                Qt.callLater(() => grid.focusCell(r - 1, c));
                                        } else if (event.key === Qt.Key_Escape) {
                                            event.accepted = true;
                                            done();
                                            grid.editor.selectBlocks(grid.blockIndex, grid.blockIndex);
                                        }
                                    }
                                    Accessible.name: grid.valid ? grid.table.head[cell.index] + ", " + (line.index + 1) : ""
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onPressed: mouse => grid.openMenu(line.index, cell.index, cell.mapToItem(null, mouse.x, mouse.y))
                                }
                            }
                        }
                    }
                }
            }

            // Add a column
            Rectangle {
                x: grid.colWidth * grid.cols
                width: grid.tool
                height: grid.valid ? stack.children.length > 0 ? 30 : 0 : 0
                color: addColumn.containsMouse ? FiliTheme.surface : "transparent"
                FiliIcon { anchors.centerIn: parent; name: "plus"; size: 12; color: FiliTheme.muted; opacity: addColumn.containsMouse || tableHover.hovered ? 1 : 0 }
                MouseArea {
                    id: addColumn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: grid.addColumn(grid.cols)
                    Accessible.role: Accessible.Button
                    Accessible.name: FiliHost.tr("Insert Column Right")
                }
            }
        }
    }
    HoverHandler { id: tableHover }

    // Add a row
    Rectangle {
        id: addBelow
        anchors.top: scroller.bottom
        width: parent.width
        height: 20
        color: addRowArea.containsMouse ? FiliTheme.surface : "transparent"
        radius: FiliTheme.radiusControl
        FiliIcon { anchors.centerIn: parent; name: "plus"; size: 12; color: FiliTheme.muted; opacity: addRowArea.containsMouse || tableHover.hovered ? 1 : 0 }
        MouseArea {
            id: addRowArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: grid.addRow(grid.nrows - 1)
            Accessible.role: Accessible.Button
            Accessible.name: FiliHost.tr("Insert Row Below")
        }
    }
}
