// A Markdown table of a note as a grid of cells. A cell is typed in place; Tab and Enter move on (Tab at the last cell
// adds a row). Cells are selected by dragging, by Shift+click, by Esc then Shift+arrows, or a whole row or column by its
// handle; the right click (or the handle) opens the commands: insert, move, sort, merge, background, delete. "+" at the
// right and at the bottom add a column and a row. Every change writes the whole table back as aligned Markdown through
// the editor (one undo step each). Merged cells and backgrounds have no Markdown form: they go in the Fili Layout
// annotation above the table (`<!-- fili: merge=A1:B1 fill.yellow=A2 -->`, row 1 is the header), which other readers do
// not show; whatever else the annotation holds is kept (filigrane-os/fili-layout, SPEC.md). A text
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
    readonly property var hues: ["gray", "red", "orange", "yellow", "green", "cyan", "blue", "magenta"]
    function hueColor(h) {
        // An exact colour (#rrggbb, or #rrggbbaa: the alpha is the grid's own)
        if (h.startsWith("#"))
            return h.slice(0, 7);
        return h === "red" ? FiliTheme.red : h === "orange" ? FiliTheme.orange : h === "yellow" ? FiliTheme.yellow
            : h === "green" ? FiliTheme.green : h === "cyan" ? FiliTheme.cyan : h === "blue" ? FiliTheme.blue
            : h === "magenta" ? FiliTheme.magenta : FiliTheme.muted;
    }
    // "B3" is column 1, row 2 (the header is row 1)
    function refOf(r, c) {
        let col = "";
        for (let n = c + 1; n > 0; n = Math.floor((n - 1) / 26))
            col = String.fromCharCode(65 + (n - 1) % 26) + col;
        return col + (r + 1);
    }
    function cellAt(ref) {
        const m = ref.match(/^([A-Z]+)([0-9]+)$/);
        if (!m)
            return null;
        let c = 0;
        for (let i = 0; i < m[1].length; i++)
            c = c * 26 + m[1].charCodeAt(i) - 64;
        return { r: Number(m[2]) - 1, c: c - 1 };
    }
    // The annotations above a table: `<!-- fili: … -->`, but not the ones opening or closing a region
    function annotationBody(line) {
        const m = line.trim().match(/^<!-- fili:(.*)-->$/);
        return m && !/^(begin|end)(\s|$)/.test(m[1].trim()) ? m[1].trim() : null;
    }
    // [[key, source]] of an annotation body (a style is its own key), or null when it is malformed
    function itemsOf(body) {
        const value = '(?:"(?:\\\\"|[^"])*"|[^\\s,"=]+)';
        const item = new RegExp("^(?:(\\.[a-z][A-Za-z0-9-]*)|([a-z#][a-z0-9.#-]*)=" + value + "(?:," + value + ")*)(?:\\s+|$)");
        const out = [];
        while (body !== "") {
            const m = body.match(item);
            if (!m)
                return null;
            out.push([m[1] || m[2], m[0].trim()]);
            body = body.slice(m[0].length);
        }
        return out;
    }
    // The hue or exact colour of a `fill.<colour>` key this grid shows, or ""
    function fillColour(key) {
        const c = key.startsWith("fill.") ? key.slice(5) : "";
        return hues.indexOf(c) >= 0 || /^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(c) ? c : "";
    }
    // {head: [], align: ["", "left"|"center"|"right"], rows: [[]], merges: [{r, c, h, w}], fills: {A1: colour},
    // widths: [] (the `cols` key, empty when there is none), notes: [comment lines kept as they are], items: [[key,
    // source] of the other keys]} or null when the text is not a table
    function parse(text) {
        const lines = text.split("\n");
        const merges = [], fills = {}, notes = [], read = new Map();
        while (lines.length > 0 && (lines[0].trim() === "" || lines[0].trim().startsWith("<!--"))) {
            const line = lines.shift();
            const body = annotationBody(line);
            const items = body === null ? null : itemsOf(body);
            if (items !== null)
                items.forEach(x => read.set(x[0], x[1]));
            else if (line.trim() !== "")
                notes.push(line);
        }
        if (lines.length < 2 || lines[0].indexOf("|") < 0 || !isDelimiter(lines[1]))
            return null;
        const head = cellsOf(lines[0]);
        const n = head.length;
        const fit = cells => { const c = cells.slice(0, n); while (c.length < n) c.push(""); return c; };
        const align = fit(cellsOf(lines[1])).map(d => d.startsWith(":") && d.endsWith(":") ? "center" : d.endsWith(":") ? "right" : d.startsWith(":") ? "left" : "");
        const rows = lines.slice(2).filter(l => l.trim() !== "").map(l => fit(cellsOf(l)));
        const inside = p => p !== null && p.r >= 0 && p.r <= rows.length && p.c >= 0 && p.c < n;
        let widths = [];
        const items = [];
        for (const [key, source] of read) {
            const list = source.slice(key.length + 1).split(",");
            const colour = fillColour(key);
            if (key === "cols") {
                widths = list.slice(0, n);
                while (widths.length < n)
                    widths.push("auto");
            } else if (key === "merge" || colour !== "") {
                for (const range of list) {
                    const ends = range.split(":").map(x => cellAt(x));
                    if (ends.length > 2 || !ends.every(inside))
                        continue;
                    const a = ends[0], z = ends[ends.length - 1];
                    const r0 = Math.min(a.r, z.r), r1 = Math.max(a.r, z.r), c0 = Math.min(a.c, z.c), c1 = Math.max(a.c, z.c);
                    if (key === "merge") {
                        if (r1 > r0 || c1 > c0)
                            merges.push({ r: r0, c: c0, h: r1 - r0 + 1, w: c1 - c0 + 1 });
                    } else {
                        for (let r = r0; r <= r1; r++)
                            for (let c = c0; c <= c1; c++)
                                fills[refOf(r, c)] = colour;
                    }
                }
            } else {
                items.push([key, source]);
            }
        }
        return { head: head, align: align, rows: rows, merges: merges, fills: fills, widths: widths, notes: notes, items: items };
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
        // One annotation, in the order of the specification: styles, cols, merge, fills, the other keys
        const kept = t.items || [];
        const meta = kept.filter(x => x[0].startsWith(".")).map(x => x[1]);
        if (t.widths && t.widths.length > 0)
            meta.push("cols=" + t.widths.join(","));
        if (t.merges && t.merges.length > 0)
            meta.push("merge=" + t.merges.map(m => refOf(m.r, m.c) + ":" + refOf(m.r + m.h - 1, m.c + m.w - 1)).join(","));
        const colours = Object.values(t.fills || {});
        for (const h of hues.concat(colours.filter(x => x.startsWith("#")).sort())) {
            const at = Object.keys(t.fills || {}).filter(k => t.fills[k] === h).sort();
            if (at.length > 0 && !meta.some(x => x.startsWith("fill." + h + "=")))
                meta.push("fill." + h + "=" + at.join(","));
        }
        kept.filter(x => !x[0].startsWith(".")).forEach(x => meta.push(x[1]));
        const out = (t.notes || []).slice();
        if (meta.length > 0)
            out.push("<!-- fili: " + meta.join(" ") + " -->");
        return out.concat([line(t.head), "| " + rule.join(" | ") + " |"], t.rows.map(line)).join("\n");
    }
    readonly property var table: parse(source)
    readonly property bool valid: table !== null
    readonly property int cols: valid ? table.head.length : 0
    readonly property int nrows: valid ? table.rows.length + 1 : 0
    function show(s) { return s.replace(/\\\|/g, "|"); }
    // A pipe typed in a cell is escaped, one already escaped stays so
    function store(s) { return s.replace(/\n/g, " ").replace(/\\\|/g, "|").replace(/\|/g, "\\|").trim(); }
    function cellText(r, c) { return valid && r < nrows && c < cols ? show(r === 0 ? table.head[c] : table.rows[r - 1][c]) : ""; }
    // The merge holding a cell, or null
    function mergeAt(r, c) {
        return valid ? table.merges.find(m => r >= m.r && r < m.r + m.h && c >= m.c && c < m.c + m.w) || null : null;
    }
    function fillAt(r, c) { return valid ? table.fills[refOf(r, c)] || "" : ""; }

    // The table as a matrix of {s: text, f: background, g: merge, w: width of its column} (row 0 is the header): rows and columns move with
    // what they carry. `edit` changes it; it is written back when it differs.
    function matrix() {
        const lines = [table.head].concat(table.rows);
        const m = lines.map((row, r) => row.map((s, c) => ({ s: s, f: fillAt(r, c), g: 0, w: table.widths[c] })));
        table.merges.forEach((x, i) => {
            for (let r = x.r; r < x.r + x.h; r++)
                for (let c = x.c; c < x.c + x.w; c++)
                    if (m[r] && m[r][c])
                        m[r][c].g = i + 1;
        });
        return m;
    }
    function write(m, align) {
        const found = {};
        const fills = {};
        m.forEach((row, r) => row.forEach((x, c) => {
            if (x.f !== "")
                fills[refOf(r, c)] = x.f;
            if (x.g > 0) {
                const b = found[x.g] || (found[x.g] = { r0: r, c0: c, r1: r, c1: c, n: 0 });
                b.r1 = Math.max(b.r1, r);
                b.c0 = Math.min(b.c0, c);
                b.c1 = Math.max(b.c1, c);
                b.n++;
            }
        }));
        // A merge lives only while its cells still make a rectangle of two or more
        const merges = Object.values(found).filter(b => b.n > 1 && b.n === (b.r1 - b.r0 + 1) * (b.c1 - b.c0 + 1))
            .map(b => ({ r: b.r0, c: b.c0, h: b.r1 - b.r0 + 1, w: b.c1 - b.c0 + 1 }));
        const text = serialize({ head: m[0].map(x => x.s), align: align, rows: m.slice(1).map(row => row.map(x => x.s)), merges: merges, fills: fills,
            widths: table.widths.length > 0 ? m[0].map((x, c) => (m.find(row => row[c].w) || [])[c]?.w || "auto") : [],
            notes: table.notes, items: table.items });
        editor.editTable(blockIndex, text);
    }
    function edit(change) {
        if (!valid)
            return;
        const m = matrix(), align = table.align.slice();
        change(m, align);
        write(m, align);
    }

    function setCell(r, c, text) {
        if (!valid || r >= nrows || c >= cols || store(text) === (r === 0 ? table.head[c] : table.rows[r - 1][c]))
            return;
        edit(m => m[r][c].s = store(text));
    }
    // `at`: index among the body rows
    function addRow(at) {
        edit(m => {
            const line = m[0].map((x, c) => {
                const above = m[at][c], below = m[at + 1] ? m[at + 1][c] : null;
                return { s: "", f: "", g: below && above.g === below.g ? above.g : 0 };
            });
            m.splice(at + 1, 0, line);
        });
    }
    function addColumn(at) {
        edit((m, align) => {
            m.forEach(row => {
                const left = row[at - 1], right = row[at];
                row.splice(at, 0, { s: "", f: "", g: left && right && left.g === right.g ? left.g : 0 });
            });
            align.splice(at, 0, "");
        });
    }
    // A merged cell about to lose its first row or column hands its text to the next one
    function handOver(m, doomed) {
        m.forEach((row, r) => row.forEach((x, c) => {
            if (x.g === 0 || x.s === "" || !doomed(r, c))
                return;
            for (let i = 0; i < m.length; i++)
                for (let j = 0; j < m[i].length; j++)
                    if (m[i][j].g === x.g && !doomed(i, j) && x.s !== "") {
                        m[i][j].s = x.s;
                        x.s = "";
                    }
        }));
    }
    // The header stays: Markdown has no table without one
    function removeRows(a, b) {
        const from = Math.max(1, a), n = b - from + 1;
        if (n < 1)
            return;
        selection = null;
        edit(m => {
            handOver(m, r => r >= from && r <= b);
            m.splice(from, n);
        });
    }
    function removeColumns(a, b) {
        if (b - a + 1 >= cols)
            return;
        selection = null;
        edit((m, align) => {
            handOver(m, (r, c) => c >= a && c <= b);
            m.forEach(row => row.splice(a, b - a + 1));
            align.splice(a, b - a + 1);
        });
    }
    function moveRow(r, by) {
        const to = r + by;
        if (r < 1 || to < 1 || to >= nrows)
            return;
        edit(m => m.splice(to, 0, m.splice(r, 1)[0]));
    }
    function moveColumn(c, by) {
        const to = c + by;
        if (to < 0 || to >= cols)
            return;
        edit((m, align) => {
            m.forEach(row => row.splice(to, 0, row.splice(c, 1)[0]));
            align.splice(to, 0, align.splice(c, 1)[0]);
        });
    }
    // Body rows by one column, numbers as numbers, empty cells last. Not across cells merged over several rows.
    readonly property bool sortable: valid && nrows > 2 && !table.merges.some(x => x.h > 1)
    function sortBy(c, down) {
        if (!sortable)
            return;
        edit(m => {
            const body = m.slice(1).sort((a, b) => {
                const x = a[c].s, y = b[c].s;
                if (x === "" || y === "")
                    return (x === "") - (y === "");
                const p = Number(x.replace(",", ".")), q = Number(y.replace(",", "."));
                const order = isNaN(p) || isNaN(q) ? x.localeCompare(y) : p - q;
                return down ? -order : order;
            });
            m.splice(1, body.length, ...body);
        });
    }
    function setAlign(a, b, how) {
        edit((m, align) => {
            for (let c = a; c <= b; c++)
                align[c] = how;
        });
    }
    function setFill(box, hue) {
        edit(m => {
            for (let r = box.r0; r <= box.r1; r++)
                for (let c = box.c0; c <= box.c1; c++)
                    m[r][c].f = hue;
        });
    }
    // One cell out of a rectangle: the texts are joined into the first one
    function merge(box) {
        if (box.r0 === box.r1 && box.c0 === box.c1)
            return;
        edit(m => {
            const first = m[box.r0][box.c0], texts = [];
            const id = 1 + table.merges.length;
            for (let r = box.r0; r <= box.r1; r++)
                for (let c = box.c0; c <= box.c1; c++) {
                    const x = m[r][c];
                    if (x.s !== "")
                        texts.push(x.s);
                    x.s = "";
                    x.g = id;
                    x.f = first.f;
                }
            first.s = texts.join(" ");
        });
        selection = { r: box.r0, c: box.c0, r2: box.r0, c2: box.c0 };
    }
    function split(box) {
        edit(m => {
            for (let r = box.r0; r <= box.r1; r++)
                for (let c = box.c0; c <= box.c1; c++)
                    m[r][c].g = 0;
        });
    }
    function clearCells(box) {
        edit(m => {
            for (let r = box.r0; r <= box.r1; r++)
                for (let c = box.c0; c <= box.c1; c++)
                    m[r][c].s = "";
        });
    }
    // Cells as a spreadsheet takes them: tabs and lines
    function copyCells(box) {
        const out = [];
        for (let r = box.r0; r <= box.r1; r++) {
            const line = [];
            for (let c = box.c0; c <= box.c1; c++)
                line.push(cellText(r, c));
            out.push(line.join("\t"));
        }
        editor.copyPlain(out.join("\n"));
    }
    // Written from cell (r, c) on, the table grows to hold what comes
    function pasteCells(r, c, text) {
        const given = text.replace(/\r/g, "").replace(/\n$/, "").split("\n").map(l => l.split("\t"));
        edit((m, align) => {
            const width = Math.max(m[0].length, c + Math.max(...given.map(l => l.length)));
            while (align.length < width) {
                align.push("");
                m.forEach(row => row.push({ s: "", f: "", g: 0 }));
            }
            while (m.length < r + given.length)
                m.push(align.map(() => ({ s: "", f: "", g: 0 })));
            given.forEach((l, i) => l.forEach((s, j) => m[r + i][c + j].s = store(s)));
        });
    }

    // ---- Selected cells ----------------------------------------------------------------------------------------
    // {r, c} where it started, {r2, c2} where it goes; null: none
    property var selection: null
    // The rectangle of a selection, grown to hold whole merged cells
    function boxOf(s) {
        const box = { r0: Math.min(s.r, s.r2), c0: Math.min(s.c, s.c2), r1: Math.max(s.r, s.r2), c1: Math.max(s.c, s.c2) };
        if (!valid)
            return box;
        let grown = true;
        while (grown) {
            grown = false;
            for (const x of table.merges) {
                const r1 = x.r + x.h - 1, c1 = x.c + x.w - 1;
                if (x.r > box.r1 || r1 < box.r0 || x.c > box.c1 || c1 < box.c0)
                    continue;
                if (x.r < box.r0 || x.c < box.c0 || r1 > box.r1 || c1 > box.c1) {
                    box.r0 = Math.min(box.r0, x.r);
                    box.c0 = Math.min(box.c0, x.c);
                    box.r1 = Math.max(box.r1, r1);
                    box.c1 = Math.max(box.c1, c1);
                    grown = true;
                }
            }
        }
        box.r1 = Math.min(box.r1, nrows - 1);
        box.c1 = Math.min(box.c1, cols - 1);
        return box;
    }
    readonly property var box: selection ? boxOf(selection) : null
    function selected(r, c) { return box !== null && r >= box.r0 && r <= box.r1 && c >= box.c0 && c <= box.c1; }
    function select(r, c, r2, c2) {
        selection = { r: r, c: c, r2: r2, c2: c2 };
        keys.forceActiveFocus();
    }

    // ---- Moving between cells ----------------------------------------------------------------------------------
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

    // The commands for the selected cells when (r, c) is one of them, else for that cell
    function openMenu(r, c, at) {
        if (!selected(r, c))
            selection = null;
        const b = box || boxOf({ r: r, c: c, r2: r, c2: c });
        const a = table.align[c];
        const several = b.r0 !== b.r1 || b.c0 !== b.c1;
        const merged = table.merges.some(x => x.r >= b.r0 && x.r <= b.r1 && x.c >= b.c0 && x.c <= b.c1);
        const oneCell = mergeAt(b.r0, b.c0);
        const canMerge = several && !(oneCell && oneCell.h === b.r1 - b.r0 + 1 && oneCell.w === b.c1 - b.c0 + 1);
        const colour = { gray: FiliHost.tr("Gray"), red: FiliHost.tr("Red"), orange: FiliHost.tr("Orange"), yellow: FiliHost.tr("Yellow"), green: FiliHost.tr("Green"), cyan: FiliHost.tr("Cyan"), blue: FiliHost.tr("Blue"), magenta: FiliHost.tr("Magenta") };
        const entries = [
            { id: "cut", label: FiliHost.tr("Cut"), hint: "Ctrl+X" },
            { id: "copy", label: FiliHost.tr("Copy"), hint: "Ctrl+C" },
            { id: "paste", label: FiliHost.tr("Paste"), hint: "Ctrl+V" },
            { id: "clear", label: FiliHost.tr("Clear Cells") },
            { separator: true },
            { id: "merge", label: FiliHost.tr("Merge Cells"), enabled: canMerge },
            { id: "split", label: FiliHost.tr("Split Cells"), enabled: merged },
            { id: "fill", label: FiliHost.tr("Background"), children: [{ id: "fill:", label: FiliHost.tr("None"), swatch: "transparent" }]
                    .concat(hues.map(h => ({ id: "fill:" + h, label: colour[h], swatch: String(FiliTheme.alpha(hueColor(h), 0.7)) }))) },
            { separator: true },
            { id: "row-above", label: FiliHost.tr("Insert Row Above"), enabled: b.r0 > 0 },
            { id: "row-below", label: FiliHost.tr("Insert Row Below") },
            { id: "col-left", label: FiliHost.tr("Insert Column Left") },
            { id: "col-right", label: FiliHost.tr("Insert Column Right") },
            { id: "move", label: FiliHost.tr("Move"), children: [
                    { id: "row-up", label: FiliHost.tr("Row Up") }, { id: "row-down", label: FiliHost.tr("Row Down") },
                    { id: "col-back", label: FiliHost.tr("Column Left") }, { id: "col-on", label: FiliHost.tr("Column Right") }] },
            { id: "sort", label: FiliHost.tr("Sort Rows"), enabled: sortable, children: [
                    { id: "sort-up", label: FiliHost.tr("Ascending") }, { id: "sort-down", label: FiliHost.tr("Descending") }] },
            { separator: true },
            { id: "align-left", label: FiliHost.tr("Align Left"), iconName: "align-left", checked: a === "left" },
            { id: "align-center", label: FiliHost.tr("Align Center"), iconName: "align-center", checked: a === "center" },
            { id: "align-right", label: FiliHost.tr("Align Right"), iconName: "align-right", checked: a === "right" },
            { separator: true },
            { id: "row-delete", label: b.r1 > Math.max(1, b.r0) ? FiliHost.tr("Delete Rows") : FiliHost.tr("Delete Row"), enabled: b.r1 > 0, danger: true, iconName: "trash" },
            { id: "col-delete", label: b.c1 > b.c0 ? FiliHost.tr("Delete Columns") : FiliHost.tr("Delete Column"), enabled: b.c1 - b.c0 + 1 < cols, danger: true, iconName: "trash" },
            { id: "table-delete", label: FiliHost.tr("Delete Table"), danger: true, iconName: "trash" }
        ];
        editor.openTableMenu(at, entries, id => run(id, r, c, b));
    }
    function run(id, r, c, b) {
        if (id === "copy" || id === "cut")
            copyCells(b);
        if (id === "cut" || id === "clear") clearCells(b);
        else if (id === "paste") pasteCells(b.r0, b.c0, editor.plainClipboard());
        else if (id === "merge") merge(b);
        else if (id === "split") split(b);
        else if (id.startsWith("fill:")) setFill(b, id.slice(5));
        else if (id === "row-above") addRow(b.r0 - 1);
        else if (id === "row-below") addRow(b.r1);
        else if (id === "col-left") addColumn(b.c0);
        else if (id === "col-right") addColumn(b.c1 + 1);
        else if (id === "row-up") moveRow(r, -1);
        else if (id === "row-down") moveRow(r, 1);
        else if (id === "col-back") moveColumn(c, -1);
        else if (id === "col-on") moveColumn(c, 1);
        else if (id === "sort-up" || id === "sort-down") sortBy(c, id === "sort-down");
        else if (id === "row-delete") removeRows(b.r0, b.r1);
        else if (id === "col-delete") removeColumns(b.c0, b.c1);
        else if (id === "table-delete") editor.removeTable(blockIndex);
        else if (id.startsWith("align-")) setAlign(b.c0, b.c1, id.slice(6) === table.align[c] ? "" : id.slice(6));
    }

    // Keys while cells are selected
    Item {
        id: keys
        onActiveFocusChanged: if (!activeFocus && !(grid.editor && grid.editor.tableMenuOpen)) grid.selection = null
        Keys.onPressed: event => {
            const s = grid.selection, b = grid.box;
            if (!s)
                return;
            const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier;
            const dr = event.key === Qt.Key_Up ? -1 : event.key === Qt.Key_Down ? 1 : 0;
            const dc = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : 0;
            event.accepted = true;
            if (dr !== 0 || dc !== 0) {
                const clamp = (v, n) => Math.max(0, Math.min(n - 1, v));
                if (shift)
                    grid.selection = { r: s.r, c: s.c, r2: clamp(s.r2 + dr, grid.nrows), c2: clamp(s.c2 + dc, grid.cols) };
                else
                    grid.select(clamp(s.r + dr, grid.nrows), clamp(s.c + dc, grid.cols), clamp(s.r + dr, grid.nrows), clamp(s.c + dc, grid.cols));
            } else if (ctrl && (event.key === Qt.Key_C || event.key === Qt.Key_X)) {
                grid.copyCells(b);
                if (event.key === Qt.Key_X)
                    grid.clearCells(b);
            } else if (ctrl && event.key === Qt.Key_V) {
                grid.pasteCells(b.r0, b.c0, grid.editor.plainClipboard());
            } else if (ctrl && event.key === Qt.Key_Z) {
                if (shift) grid.editor.redo(); else grid.editor.undo();
            } else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                grid.clearCells(b);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                grid.selection = null;
                grid.focusCell(b.r0, b.c0);
            } else if (event.key === Qt.Key_Menu) {
                const it = grid.cellItem(b.r0, b.c0);
                grid.openMenu(b.r0, b.c0, it.mapToItem(null, it.width / 2, it.height / 2));
            } else if (event.key === Qt.Key_Escape) {
                grid.selection = null;
                grid.editor.selectBlocks(grid.blockIndex, grid.blockIndex);
            } else {
                event.accepted = false;
            }
        }
    }

    // ---- Look --------------------------------------------------------------------------------------------------
    readonly property int minCol: 96
    readonly property int tool: 24
    readonly property int handle: 12
    readonly property real colWidth: cols > 0 ? Math.max(minCol, (width - tool - handle) / cols) : minCol
    readonly property int pad: FiliTheme.space2
    // Height of each line: the tallest of its cells, a cell merged over several lines stretching the last one
    property var heights: []
    function lineHeight(r) { return heights[r] || 30; }
    function lineTop(r) {
        let y = 0;
        for (let i = 0; i < r; i++)
            y += lineHeight(i);
        return y;
    }
    function relayout() {
        const h = [], tall = [];
        for (let r = 0; r < nrows; r++)
            h.push(30);
        for (let i = 0; i < cells.count; i++) {
            const it = cells.itemAt(i);
            if (!it || it.covered || it.r >= nrows)
                continue;
            if (it.spanH === 1)
                h[it.r] = Math.max(h[it.r], it.need);
            else
                tall.push(it);
        }
        for (const it of tall) {
            let sum = 0;
            for (let r = it.r; r < it.r + it.spanH && r < nrows; r++)
                sum += h[r];
            if (it.need > sum)
                h[Math.min(nrows - 1, it.r + it.spanH - 1)] += it.need - sum;
        }
        heights = h;
    }
    onTableChanged: Qt.callLater(relayout)
    function cellItem(r, c) {
        const x = mergeAt(r, c);
        return x ? cells.itemAt(x.r * cols + x.c) : cells.itemAt(r * cols + c);
    }
    // The cell under a point of `body`
    function cellUnder(x, y) {
        let r = 0, top = 0;
        while (r < nrows - 1 && y >= top + lineHeight(r))
            top += lineHeight(r++);
        return { r: r, c: Math.max(0, Math.min(cols - 1, Math.floor((x - handle) / colWidth))) };
    }
    height: scroller.height + addBelow.height

    Flickable {
        id: scroller
        width: parent.width
        height: body.height + grid.handle
        clip: true
        contentWidth: body.width
        contentHeight: height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        interactive: contentWidth > width
        KineticScroll {}

        // Column handles
        Repeater {
            model: grid.cols
            delegate: Item {
                id: top
                required property int index
                x: grid.handle + grid.colWidth * index
                width: grid.colWidth
                height: grid.handle
                Rectangle {
                    anchors.centerIn: parent
                    width: 24
                    height: 4
                    radius: 2
                    color: topArea.containsMouse ? FiliTheme.accentColor : FiliTheme.muted
                    opacity: topArea.containsMouse || tableHover.hovered ? 1 : 0
                }
                MouseArea {
                    id: topArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        grid.select(0, top.index, grid.nrows - 1, top.index);
                        grid.openMenu(0, top.index, mapToItem(null, mouse.x, mouse.y));
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: FiliHost.tr("Column")
                }
            }
        }

        Item {
            id: body
            y: grid.handle
            width: grid.handle + grid.colWidth * grid.cols + grid.tool
            height: grid.lineTop(grid.nrows)

            // Row handles
            Repeater {
                model: grid.nrows
                delegate: Item {
                    id: side
                    required property int index
                    y: grid.lineTop(index)
                    width: grid.handle
                    height: grid.lineHeight(index)
                    Rectangle {
                        anchors.centerIn: parent
                        width: 4
                        height: 16
                        radius: 2
                        color: sideArea.containsMouse ? FiliTheme.accentColor : FiliTheme.muted
                        opacity: sideArea.containsMouse || tableHover.hovered ? 1 : 0
                    }
                    MouseArea {
                        id: sideArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            grid.select(side.index, 0, side.index, grid.cols - 1);
                            grid.openMenu(side.index, 0, mapToItem(null, mouse.x, mouse.y));
                        }
                        Accessible.role: Accessible.Button
                        Accessible.name: FiliHost.tr("Row")
                    }
                }
            }

            Repeater {
                id: cells
                model: grid.cols * grid.nrows
                onItemAdded: Qt.callLater(grid.relayout)
                delegate: Rectangle {
                    id: cell
                    required property int index
                    readonly property int r: grid.cols > 0 ? Math.floor(index / grid.cols) : 0
                    readonly property int c: grid.cols > 0 ? index % grid.cols : 0
                    readonly property var group: grid.mergeAt(r, c)
                    readonly property bool covered: group !== null && (group.r !== r || group.c !== c)
                    readonly property int spanW: group ? group.w : 1
                    readonly property int spanH: group ? group.h : 1
                    readonly property bool header: r === 0
                    readonly property string fill: grid.fillAt(r, c)
                    readonly property real need: input.contentHeight + 2 * 6
                    function focusIt() { input.forceActiveFocus(); input.cursorPosition = input.length; }
                    onNeedChanged: Qt.callLater(grid.relayout)
                    visible: !covered
                    x: grid.handle + grid.colWidth * c
                    y: grid.lineTop(r)
                    width: grid.colWidth * spanW
                    height: grid.lineTop(r + spanH) - y
                    color: fill !== "" ? FiliTheme.alpha(grid.hueColor(fill), 0.24) : header ? FiliTheme.surface : "transparent"
                    border.color: FiliTheme.divider
                    border.width: 1

                    Rectangle {
                        anchors.fill: parent
                        visible: grid.selected(cell.r, cell.c)
                        color: FiliTheme.alpha(FiliTheme.accentColor, 0.22)
                        border.color: FiliTheme.accentColor
                        border.width: 1
                    }

                    TextEdit {
                        id: input
                        anchors { fill: parent; leftMargin: grid.pad; rightMargin: grid.pad; topMargin: 6; bottomMargin: 6 }
                        readonly property string written: grid.cellText(cell.r, cell.c)
                        onWrittenChanged: if (text !== written) text = written
                        Component.onCompleted: text = written
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        color: FiliTheme.text
                        selectionColor: FiliTheme.selectionText
                        selectedTextColor: FiliTheme.text
                        font.family: FiliTheme.font
                        font.pixelSize: grid.editor ? grid.editor.bodySize : FiliTheme.size
                        font.weight: cell.header ? FiliTheme.weightAccent : Font.Normal
                        horizontalAlignment: {
                            const a = grid.valid && cell.c < grid.cols ? grid.table.align[cell.c] : "";
                            return a === "center" ? TextEdit.AlignHCenter : a === "right" ? TextEdit.AlignRight : TextEdit.AlignLeft;
                        }
                        function done() { grid.setCell(cell.r, cell.c, text); }
                        onActiveFocusChanged: {
                            if (activeFocus) {
                                grid.typing = { r: cell.r, c: cell.c };
                                grid.selection = null;
                            } else {
                                done();
                            }
                        }
                        readonly property bool oneLine: contentHeight < font.pixelSize * 2.2
                        Keys.onPressed: event => {
                            const r = cell.r, c = cell.c;
                            const last = r + cell.spanH >= grid.nrows, shift = event.modifiers & Qt.ShiftModifier;
                            const ctrl = event.modifiers & Qt.ControlModifier;
                            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                                event.accepted = true;
                                done();
                                const back = event.key === Qt.Key_Backtab || shift;
                                let k = cell.index;
                                // Cells hidden by a merge are skipped
                                do {
                                    k += back ? -1 : 1;
                                } while (k >= 0 && k < cells.count && cells.itemAt(k).covered);
                                if (k < 0)
                                    return;
                                const nr = Math.floor(k / grid.cols), nc = k % grid.cols;
                                if (k >= grid.cols * grid.nrows)
                                    grid.addRow(grid.nrows - 1);
                                Qt.callLater(() => grid.focusCell(nr, nc));
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                event.accepted = true;
                                done();
                                const nr = r + cell.spanH;
                                if (last)
                                    grid.addRow(grid.nrows - 1);
                                Qt.callLater(() => grid.focusCell(nr, c));
                            } else if (event.key === Qt.Key_Down && oneLine) {
                                event.accepted = true;
                                done();
                                if (last)
                                    grid.leave(true, input.mapToItem(grid.editor, 0, 0).x);
                                else
                                    Qt.callLater(() => grid.focusCell(r + cell.spanH, c));
                            } else if (event.key === Qt.Key_Up && oneLine) {
                                event.accepted = true;
                                done();
                                if (r === 0)
                                    grid.leave(false, input.mapToItem(grid.editor, 0, 0).x);
                                else
                                    Qt.callLater(() => grid.focusCell(r - 1, c));
                            } else if (ctrl && event.key === Qt.Key_V && grid.editor.plainClipboard().indexOf("\t") >= 0) {
                                event.accepted = true;
                                grid.pasteCells(r, c, grid.editor.plainClipboard());
                            } else if (ctrl && event.key === Qt.Key_Z && !(shift ? input.canRedo : input.canUndo)) {
                                // Nothing typed here to take back: the note's own history
                                event.accepted = true;
                                if (shift) grid.editor.redo(); else grid.editor.undo();
                            } else if (event.key === Qt.Key_Escape) {
                                event.accepted = true;
                                done();
                                grid.select(r, c, r, c);
                            }
                        }
                        Accessible.name: grid.refOf(cell.r, cell.c)
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onPressed: mouse => grid.openMenu(cell.r, cell.c, cell.mapToItem(null, mouse.x, mouse.y))
                    }
                }
            }

            // Dragging from a cell to another selects the cells between them; Shift+click does it from the cell typed in
            // Above the cells, to see the press before the cell takes it (a passive grab: the cell still gets it)
            Item {
                anchors.fill: parent
                z: 10
                PointHandler {
                    id: drag
                    acceptedButtons: Qt.LeftButton
                    acceptedModifiers: Qt.KeyboardModifierMask
                    property var from: null
                    onActiveChanged: {
                        if (!active) {
                            from = null;
                            return;
                        }
                        if (point.position.x < grid.handle || point.position.x >= grid.handle + grid.colWidth * grid.cols)
                            return;
                        const at = grid.cellUnder(point.position.x, point.position.y);
                        if (point.modifiers & Qt.ShiftModifier) {
                            const s = grid.selection || grid.typing;
                            if (s) {
                                Qt.callLater(() => grid.select(s.r, s.c, at.r, at.c));
                                return;
                            }
                        }
                        grid.selection = null;
                        from = at;
                    }
                    onPointChanged: {
                        if (!active || !from)
                            return;
                        const at = grid.cellUnder(point.position.x, point.position.y);
                        if (grid.selection || at.r !== from.r || at.c !== from.c)
                            grid.select(from.r, from.c, at.r, at.c);
                    }
                }
            }

            // Add a column
            Rectangle {
                x: grid.handle + grid.colWidth * grid.cols
                width: grid.tool
                height: grid.lineHeight(0)
                color: addColumnArea.containsMouse ? FiliTheme.surface : "transparent"
                FiliIcon { anchors.centerIn: parent; name: "plus"; size: 12; color: FiliTheme.muted; opacity: addColumnArea.containsMouse || tableHover.hovered ? 1 : 0 }
                MouseArea {
                    id: addColumnArea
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
    // Cell last typed in, where a Shift+click selects from
    property var typing: null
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
