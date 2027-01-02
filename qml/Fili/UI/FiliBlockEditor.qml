// The block editor: a Markdown file as a list of blocks (src/markdown reads and writes it, FiliBlockRow.qml shows one
// block). It owns every change, so that undo and redo cover the whole file: typing (grouped while it goes on in one
// block), splitting with Enter, merging with Backspace, Markdown shortcuts ("# ", "- ", "1. ", "[] ", "> ", "```", "---"),
// the "/" menu, indenting lists, moving blocks by their handle, block selection (a drag across blocks, Esc, Shift+Up/Down
// at the edge of a block) with copy, cut, delete, paste of Markdown. The file is saved shortly after each change.
// Needs the `editor` feature of the crate (docs/host-contract.md, "Block editor").
import QtQuick
// FiliMarkdown is a Rust type: seen through the module, not as a file beside this one
import Fili.UI

FocusScope {
    id: ed
    property string path
    // The text lives in memory (openText), not in a file: nothing is read or written, the host asks for text()
    property bool inMemory: false
    readonly property string name: path.split("/").pop().replace(/\.md$/, "")
    property string error: ""
    property bool pending: false
    // The blocks are those of the file at `path`: nothing is written otherwise
    property bool loaded: false
    // Date and size of the file as last read or written here
    property string stamp: ""
    // The name of the note above its blocks, edited to rename it
    property bool showTitle: true
    // The text is one field of a form (a message being written): its column takes the width of the form, but the
    // room of the + and the handle; Tab outside a list goes to the next field (`leaving` 1, or -1 back) and Esc is the form's
    property bool inForm: false
    signal leaving(int direction)
    // What the application shows under the text, scrolled with it (the message answered): a component as wide as the
    // column, its height its own. `underTop`: where it starts, from the top of the view
    property Component under: null
    readonly property real underTop: list.footerItem ? list.footerItem.y + list.footerItem.underY - list.contentY : 0
    // Names offered after "[[", and the notes that link to this one: [{path, title, folder}]
    property var titles: []
    property var backlinks: []
    signal renameRequested(string name)
    signal openLink(string target)
    signal openNote(string path)
    signal saved()
    // Every change of the content
    signal edited()
    // What the application adds around the text, each optional:
    // the people offered after "@": function (prefix) → [{name, insert (Markdown)}]; null: dates only
    property var people: null
    // Dates are links in the preview, `dayClicked` says which one
    property bool linkDays: false
    signal dayClicked(string day)
    // A mention clicked: "mailto:…" or "tel:…"
    signal personClicked(string link)
    // The types of the properties and the colours of their values, kept by the application:
    // {key: {type (FiliPropertyTypes, "" none chosen), options: [{name, color}]}}; null: the front matter says all
    property var propertySchema: null
    signal propertyTypeChosen(string key, string type)
    // An option made or coloured ("" no colour of its own), or forgotten
    signal optionChanged(string key, string name, string color)
    signal optionRemoved(string key, string name)
    // An e-mail or a phone number: the uid of the contact that has it ("" none), made by the application
    property var contactOf: null
    // The uid of the person of the address book with this name ("" none), for the button that opens them; null: none
    property var personOf: null
    // The address book behind the fields of type person, email and phone: function (type, text) → [{name, hint, person,
    // photo}], `name` what the field takes (a name, an address, a number), `hint` whose it is, `person` their name and
    // `photo` the path of their picture ("" none); "" text: the people seen lately. null: none
    property var contacts: null
    signal contactRequested(string type, string value)
    signal contactOpened(string uid)
    // A date (and time) written in a property, valid, `before` "" when it is new and `after` "" when it was erased
    signal dateChanged(string key, string before, string after)
    // "Add" on a property of type files: answered with addPropertyFiles(prop, urls)
    signal filesRequested(int prop)
    // The file changed outside while edits were waiting: they were kept in `copy`
    signal conflicted(string copy)

    // ---- What the host offers to insert (docs/host-contract.md) ----------------------------------------------
    // Its entries of the "/" menu: [{id, label, hint, pick}]. `pick`: a list to search (rowsRequested with the id), else
    // insertRequested
    property var inserts: []
    // The host takes the files dropped, pasted or chosen: insertRequested("files" | "clipboard-image", urls, ticket)
    property bool importsFiles: false
    signal insertRequested(string what, var urls, int ticket)
    // The drag formats the host takes when dropped on the text (a note of its list): itemDropped(key, drop, ticket) at
    // the place under the pointer, answered with insertAt(ticket, markdown)
    property var dropKeys: []
    signal itemDropped(string key, var drop, int ticket)
    // The triggers the host has rows for: "@", "#", "heading" (query "Note#typed"). Answered with offerRows
    property var rowSources: []
    signal rowsRequested(string trigger, string query, int ticket)
    // The file an embed names (function: target → path, "" when there is none); else beside the note
    property var resolveFile: null
    // Opens an embed (function: (embed, path)); else the application of the session for the file
    property var openEmbed: null
    // Raised when files appear: the embeds look again
    property int embedRev: 0
    // A picture of a PDF page or of a video (function: (embed, path) → file, "" while there is none: raise embedRev)
    property var previewFor: null
    // Plays audio and video in the note: an Item with `source` (path) and `video`. Without it a click opens the file
    property Component player: null
    // What the card of a link shows (function: target → {title, subtitle, lines, picture, day, month}, null while unknown:
    // raise embedRev). Without it the link stays text
    property var cardFor: null
    property var meta: ({ lead: "", no_final_newline: false, tail: null })
    property int uidSeq: 0

    // Block selection, from block selA to block selB (either order); -1 when there is none
    property int selA: -1
    property int selB: -1
    readonly property int selFrom: Math.min(selA, selB)
    readonly property int selTo: Math.max(selA, selB)
    readonly property bool blockMode: selA >= 0
    // The block last edited
    property int current: -1
    // Blocks being dragged by their handle, and where they would land
    property int dropAt: -1
    property bool dragging: false

    readonly property int bodySize: FiliTheme.size + 2
    // A readable column in the middle, with room for the handles on its left
    readonly property int columnWidth: inForm ? list.width - columnX - FiliTheme.margin : Math.min(list.width - 2 * 64, 760)
    // In a form, just the room of the + and the handle (FiliBlockRow, gutter)
    readonly property int columnX: inForm ? 44 : Math.round((list.width - columnWidth) / 2)
    // The most a wide block takes: the handles keep their room
    readonly property int pageWidth: inForm ? columnWidth : Math.max(columnWidth, list.width - 2 * 48)

    // The rows floating on a side
    property var floatRows: []
    function setFloat(row, on) {
        const at = floatRows.indexOf(row);
        if (on === (at >= 0))
            return;
        const rows = floatRows.slice();
        if (on)
            rows.push(row);
        else
            rows.splice(at, 1);
        floatRows = rows;
    }
    // What the floats above the block `i`, whose top is `y`, take of each side, and where the lowest one ends
    function floatsAt(i, y) {
        let left = 0, right = 0, bottom = 0;
        for (const row of floatRows) {
            if (!row || row.index >= i || row.floatBottom <= y)
                continue;
            bottom = Math.max(bottom, row.floatBottom);
            if (row.side === "left")
                left = Math.max(left, row.floatWidth + row.floatGap);
            else
                right = Math.max(right, row.floatWidth + row.floatGap);
        }
        return { left: left, right: right, bottom: bottom };
    }
    // The media or card a block is: how it is drawn (`side`, `share`), or null
    function floatable(i) {
        if (i < 0 || i >= blocks.count || blocks.get(i).kind !== "para")
            return null;
        const text = blocks.get(i).text;
        return FiliMarkdown.embed(text) !== "" || FiliMarkdown.card(text) !== "" ? frameOf(blocks.get(i).above, false) : null;
    }
    function floatBlock(i, side) {
        if (!floatable(i))
            return;
        const above = FiliMarkdown.floated(blocks.get(i).above, side, 0);
        if (above === blocks.get(i).above)
            return;
        setFields(i, { above: above });
        changed("struct", i);
    }

    function floatCurrent(side) {
        floatBlock(blockMode ? selFrom : current, side);
    }

    readonly property var fields: ["kind", "text", "level", "indent", "depth", "marker", "number", "checked", "lang", "fence", "title", "fold", "blanks", "raw", "dirty", "region", "col", "keys", "pre", "above"]
    readonly property var listKinds: ["bullet", "number", "todo"]
    readonly property var sourceKinds: ["code", "table", "front"]

    ListModel { id: blocks }
    // Which blocks are in which column, and where they are drawn
    readonly property alias columns: columns
    FiliColumns {
        id: columns
        editor: ed
        blocks: blocks
        view: list
    }
    onColumnWidthChanged: Qt.callLater(columns.arrange)
    onColumnXChanged: Qt.callLater(columns.arrange)
    // For the tests (tests/editor.qml)
    readonly property alias model: blocks
    readonly property alias view: list

    // ---- Blocks ------------------------------------------------------------------------------------------
    function blank(kind) {
        return { kind: kind, text: "", level: 1, indent: "", depth: 0, marker: "-", number: 1, checked: false, lang: "", fence: "", title: "", fold: "", blanks: -1, raw: "", dirty: true,
            // -1: where the block before it is
            region: -1, col: 0, keys: "", pre: "", above: "", uid: ++uidSeq };
    }
    function normalize(b) {
        const o = blank(b.kind || "para");
        for (const k of fields)
            if (b[k] !== undefined && b[k] !== null)
                o[k] = b[k];
        return o;
    }
    function rows(from, to) {
        const out = [];
        for (let i = from; i < to; i++) {
            const g = blocks.get(i), o = {};
            for (const k of fields)
                o[k] = g[k];
            o.uid = g.uid;
            out.push(o);
        }
        return out;
    }
    function docJson(list, whole) {
        return JSON.stringify({ lead: whole ? meta.lead : "", no_final_newline: whole ? meta.no_final_newline : false, tail: whole ? meta.tail : null, blocks: list });
    }
    // Coloured text and styles (Fili Layout, `<!--fili: color=red-->text<!--/fili-->`): the colours are those of the theme,
    // the styles those of the front matter, of the style sheets it names and the built-in ones
    readonly property var hues: ({ gray: FiliTheme.muted, red: FiliTheme.red, orange: FiliTheme.orange, yellow: FiliTheme.yellow,
        green: FiliTheme.green, cyan: FiliTheme.cyan, blue: FiliTheme.blue, magenta: FiliTheme.magenta })
    property var styles: []
    property string stylesFront: ""
    readonly property string look: JSON.stringify({
        hues: Object.keys(hues).reduce((o, h) => Object.assign(o, { [h]: hues[h].toString() }), {}),
        styles: styles.map(s => [s.name, s.keys])
    })
    function readStyles(again) {
        const front = hasProperties ? blocks.get(0).text : "";
        if (!again && front === stylesFront)
            return;
        stylesFront = front;
        const sheets = [];
        for (const link of JSON.parse(FiliMarkdown.sheetLinks(front))) {
            const file = embedPath(link + ".md");
            if (file !== "")
                sheets.push([link, FiliMarkdown.readText(file)]);
        }
        styles = JSON.parse(FiliMarkdown.styles(front, JSON.stringify(sheets)));
    }
    function setFields(i, o) {
        for (const k in o)
            blocks.setProperty(i, k, o[k]);
        blocks.setProperty(i, "dirty", true);
    }
    function isList(i) {
        return i >= 0 && i < blocks.count && listKinds.indexOf(blocks.get(i).kind) >= 0;
    }

    // ---- The look of a block (Fili Layout, `<!-- fili: .boxed width=wide -->` above it) -----------------------------
    // The annotations of a block: `above`, but for a table those at the top of its text (merged cells are there too)
    readonly property var tableNotes: /^(?:[ \t]*(?:<!--\s*fili:.*-->[ \t]*)?\n)+/
    function isGrid(kind, text) {
        return kind === "table" && /^[ \t]*\|?[ \t]*:?-+/.test(text.replace(tableNotes, "").split("\n")[1] || "");
    }
    function notesIn(kind, above, text) {
        if (above !== "" || !isGrid(kind, text))
            return above;
        const m = text.match(tableNotes);
        return m ? m[0].trim() : "";
    }
    function notesAt(i) {
        const b = blocks.get(i);
        return notesIn(b.kind, b.above, b.text);
    }
    function setNotes(i, notes) {
        const b = blocks.get(i);
        if (b.above === "" && isGrid(b.kind, b.text))
            setFields(i, { text: (notes === "" ? "" : notes + "\n") + b.text.replace(tableNotes, "") });
        else
            setFields(i, { above: notes });
    }
    function frameOf(notes, table) {
        return JSON.parse(FiliMarkdown.frame(notes, table, look));
    }
    // The annotation above the first item of a list is for the list, above another one for that item and what is under it
    function sameList(i, j) {
        const a = blocks.get(i), b = blocks.get(j);
        return (a.kind === "number") === (b.kind === "number") && a.marker === b.marker;
    }
    function firstItem(i) {
        const depth = blocks.get(i).depth;
        let first = i;
        for (let j = i - 1; j >= 0 && isList(j) && columns.together(j, i) && blocks.get(j).depth >= depth; j--) {
            if (blocks.get(j).depth > depth)
                continue;
            if (!sameList(i, j))
                break;
            first = j;
        }
        return first;
    }
    // The last block the annotation above `i` is for
    function extent(i) {
        if (!isList(i))
            return i;
        const depth = blocks.get(i).depth, whole = firstItem(i) === i;
        let j = i + 1;
        while (j < blocks.count && isList(j) && columns.together(i, j) && blocks.get(j).depth >= depth) {
            if (blocks.get(j).depth === depth && (!whole || !sameList(i, j)))
                break;
            j++;
        }
        return j - 1;
    }
    // uid of an item: the frames it is in, from the outside [{notes, first, last, depth}]
    property var groups: ({})
    // The lists with an annotation: {uid, notes, depth, items: uids}, and the items of all the lists
    property var framedLists: []
    property var listItems: ({})
    function regroup() {
        const now = {}, lists = [], items = {};
        for (let i = 0; i < blocks.count; i++) {
            if (!isList(i))
                continue;
            const b = blocks.get(i);
            items[b.uid] = true;
            if (b.above === "")
                continue;
            const last = extent(i), all = [];
            for (let j = i; j <= last; j++) {
                const uid = blocks.get(j).uid;
                all.push(uid);
                (now[uid] = now[uid] || []).push({ notes: b.above, first: j === i, last: j === last, depth: b.depth });
            }
            if (firstItem(i) === i)
                lists.push({ uid: b.uid, notes: b.above, depth: b.depth, items: all });
        }
        framedLists = lists;
        listItems = lists.length > 0 ? items : {};
        if (JSON.stringify(now) !== JSON.stringify(groups))
            groups = now;
    }
    // After a change: the look of a list stays that of the list when its first item is gone or is no longer the first
    function keepLists() {
        for (const l of framedLists) {
            const holder = indexOfUid(l.uid);
            if (holder >= 0 && (blocks.get(holder).above !== l.notes || isList(holder) && blocks.get(holder).depth === l.depth && firstItem(holder) === holder))
                continue;
            const left = l.items.map(indexOfUid).filter(i => i >= 0 && isList(i) && blocks.get(i).depth === l.depth);
            if (left.length === 0)
                continue;
            const first = firstItem(Math.min(...left)), uid = blocks.get(first).uid;
            // It joined another list: it stays above its item
            if (blocks.get(first).above !== "" || listItems[uid] && l.items.indexOf(uid) < 0)
                continue;
            if (holder >= 0)
                setFields(holder, { above: "" });
            setFields(first, { above: l.notes });
        }
    }
    // One key for the blocks from..to (FiliMarkdown.framed); a list is changed as a whole. One undo step
    function setFrame(from, to, key, value) {
        let first = -1;
        for (let i = from; i <= to; i = extent(i) + 1) {
            if (blocks.get(i).kind === "front")
                continue;
            const notes = notesAt(i), made = FiliMarkdown.framed(notes, key, value);
            if (made === notes)
                continue;
            setNotes(i, made);
            if (first < 0)
                first = i;
        }
        if (first >= 0)
            changed("struct", first);
    }

    // Number shown for a numbered item: the first of its run keeps its own, the next ones count on
    function displayNumber(i, own, depth) {
        let first = i, n = 0;
        for (let j = i - 1; j >= 0 && isList(j); j--) {
            const b = blocks.get(j);
            if (b.depth < depth || !columns.together(j, i))
                break;
            if (b.depth > depth)
                continue;
            if (b.kind !== "number")
                break;
            first = j;
            n++;
        }
        return n === 0 ? own : blocks.get(first).number + n;
    }

    // ---- File --------------------------------------------------------------------------------------------
    function load() {
        forgetInserts();
        slash.visible = false;
        linkMenu.visible = false;
        atMenu.visible = false;
        clearSelection();
        current = -1;
        loaded = false;
        error = "";
        if (path === "") {
            blocks.clear();
            return;
        }
        stamp = FiliMarkdown.stamp(path);
        const d = JSON.parse(FiliMarkdown.load(path));
        if (d.error) {
            blocks.clear();
            error = d.error;
            return;
        }
        meta = { lead: d.lead, no_final_newline: d.no_final_newline, tail: d.tail };
        blocks.clear();
        for (const b of columns.adopt(d.blocks))
            blocks.append(normalize(b));
        if (blocks.count === 0)
            blocks.append(blank("para"));
        columns.settle();
        regroup();
        readStyles(true);
        loaded = true;
        stable = snapshot();
    }
    Component.onCompleted: if (!inMemory) load()
    // Markdown to edit without a file (a message being written); text() gives it back, FiliMarkdown.convert() its HTML.
    // Whatever file was open is saved first; false when it could not be
    function openText(markdown) {
        forgetInserts();
        saveNow();
        if (pending)
            return false;
        discard();
        inMemory = true;
        const d = JSON.parse(FiliMarkdown.parse(markdown));
        meta = { lead: d.lead, no_final_newline: d.no_final_newline, tail: d.tail };
        for (const b of columns.adopt(d.blocks))
            blocks.append(normalize(b));
        if (blocks.count === 0)
            blocks.append(blank("para"));
        columns.settle();
        regroup();
        error = "";
        current = -1;
        readStyles(true);
        loaded = true;
        stable = snapshot();
        Qt.callLater(list.positionViewAtBeginning);
        return true;
    }
    function text() {
        return loaded ? FiliMarkdown.markdown(docJson(rows(0, blocks.count), true)) : "";
    }
    // The file changed under the editor (the Markdown source view): read again, the change is one undo step
    function reload() {
        const before = stable;
        load();
        if (before && loaded) {
            undoStack.push(before);
            redoStack = [];
        }
    }
    // Another note: what waits is written first; false when it could not be, and the note stays
    function open(file) {
        saveNow();
        if (pending)
            return false;
        discard();
        path = file;
        load();
        Qt.callLater(list.positionViewAtBeginning);
        return true;
    }
    // Leaves the note without writing (it goes to the trash)
    function discard() {
        saveTimer.stop();
        pending = false;
        loaded = false;
        undoStack = [];
        redoStack = [];
        lastKind = "";
        stable = null;
        inMemory = false;
        path = "";
        blocks.clear();
    }
    // The file was renamed: same blocks, same history
    function moved(file) {
        path = file;
        stamp = FiliMarkdown.stamp(file);
    }
    // Called when the window comes back: another program may have changed the file
    function checkDisk() {
        if (!inMemory && loaded && !pending && FiliMarkdown.stamp(path) !== stamp) {
            if (FiliMarkdown.stamp(path) === "")
                discard();
            else
                reload();
        }
    }
    function focusTitle() {
        list.positionViewAtBeginning();
        if (list.headerItem)
            list.headerItem.edit();
    }

    Timer {
        id: saveTimer
        interval: 600
        onTriggered: ed.saveNow()
    }
    function saveNow() {
        if (!pending || !loaded)
            return;
        const now = FiliMarkdown.stamp(path);
        // Changed by another program since it was read: theirs stays, ours goes to a copy beside it
        if (now !== "" && now !== stamp) {
            const copy = FiliMarkdown.conflictPath(path, FiliHost.tr("conflict"));
            error = FiliMarkdown.save(copy, docJson(rows(0, blocks.count), true));
            if (error !== "")
                return;
            pending = false;
            reload();
            conflicted(copy);
            return;
        }
        error = FiliMarkdown.save(path, docJson(rows(0, blocks.count), true));
        pending = error !== "";
        if (!pending) {
            stamp = FiliMarkdown.stamp(path);
            saved();
        }
    }

    // ---- Undo --------------------------------------------------------------------------------------------
    // The state after the last change; a change pushes it on the undo stack first, unless it carries on the typing
    // of the same block (one undo step per burst of typing)
    property var stable: null
    property var undoStack: []
    property var redoStack: []
    property string lastKind: ""
    property int lastIndex: -1
    property double lastTime: 0

    function snapshot() {
        const it = list.itemAtIndex(current);
        return { rows: rows(0, blocks.count), focus: current, pos: it ? it.cursor() : 0 };
    }
    // To be written to the file, if there is one
    function touched() {
        readStyles(false);
        if (!inMemory) {
            pending = true;
            saveTimer.restart();
        }
        edited();
    }
    function changed(kind, i) {
        if (kind === "struct") {
            columns.settle();
            keepLists();
            regroup();
        }
        const now = Date.now();
        if (!(kind === "type" && lastKind === "type" && lastIndex === i && now - lastTime < 1500)) {
            undoStack.push(stable);
            if (undoStack.length > 500)
                undoStack.shift();
            redoStack = [];
        }
        lastKind = kind;
        lastIndex = i;
        lastTime = now;
        stable = snapshot();
        touched();
    }
    function restore(s) {
        slash.visible = false;
        blocks.clear();
        for (const r of s.rows)
            blocks.append(Object.assign({}, r));
        columns.arrange();
        regroup();
        clearSelection();
        stable = s;
        lastKind = "";
        touched();
        focusBlock(Math.max(0, Math.min(s.focus, blocks.count - 1)), s.pos);
    }
    function undo() {
        if (undoStack.length === 0)
            return;
        redoStack.push(snapshot());
        restore(undoStack.pop());
    }
    function redo() {
        if (redoStack.length === 0)
            return;
        undoStack.push(snapshot());
        restore(redoStack.pop());
    }

    // ---- Focus -------------------------------------------------------------------------------------------
    property var pendingFocus: null
    function focusBlock(i, pos) {
        pendingFocus = { i: i, pos: pos, x: -1 };
        columns.reveal(i);
        Qt.callLater(applyFocus);
    }
    function focusBlockAtX(i, x, last) {
        pendingFocus = { i: i, pos: 0, x: x, last: last };
        columns.reveal(i);
        Qt.callLater(applyFocus);
    }
    function applyFocus() {
        if (!pendingFocus)
            return;
        const f = pendingFocus, it = list.itemAtIndex(f.i);
        if (!it)
            return;
        pendingFocus = null;
        if (f.x >= 0)
            it.focusAtX(f.x, f.last);
        else
            it.focusAt(f.pos);
    }
    function ensureVisible(item, rect) {
        // Mid-drag selection: scrolling moves the text under the still mouse, which extends the selection, which scrolls...
        if (watcher.active)
            return;
        const top = item.drawnY + rect.y - list.contentY, bottom = top + rect.height;
        if (top < 0)
            list.contentY += top - 12;
        else if (bottom > list.height)
            list.contentY += bottom - list.height + 12;
    }

    // ---- Changes -----------------------------------------------------------------------------------------
    function typed(i, text, edit) {
        // Half of a coloured text gone with what was cut: its comments are put right
        const mended = sourceKinds.indexOf(blocks.get(i).kind) < 0 ? FiliMarkdown.mended(blocks.get(i).text, text) : "";
        if (mended !== "") {
            const m = JSON.parse(mended), it = list.itemAtIndex(i);
            setFields(i, { text: m.text });
            changed("type", i);
            // The row still shows what was typed when the text is the one it had
            Qt.callLater(() => {
                if (it && it.index === i && blocks.count > i && blocks.get(i).text === m.text) {
                    it.render();
                    edit.cursorPosition = Math.min(m.pos, edit.length);
                }
            });
            return;
        }
        blocks.setProperty(i, "text", text);
        blocks.setProperty(i, "dirty", true);
        if (!shortcut(i, text))
            changed("type", i);
        updateSlash(i, text);
        updateLink(i, text, edit);
        updateComplete(i, text, edit);
    }
    function setTitle(i, text) {
        setFields(i, { title: text });
        changed("type", -1 - i);
    }
    function setChecked(i, on) {
        setFields(i, { checked: on });
        changed("struct", i);
    }
    function convert(i, spec, pos) {
        setFields(i, spec);
        changed("struct", i);
        focusBlock(i, pos === undefined ? 0 : pos);
        return true;
    }
    // Markdown typed at the start of a paragraph turns it into another kind of block
    function shortcut(i, text) {
        const b = blocks.get(i);
        let m;
        if (b.kind === "bullet" && (m = text.match(/^\[( |x|X)?\] /)))
            return convert(i, { kind: "todo", checked: m[1] === "x" || m[1] === "X", text: text.slice(m[0].length) });
        if (b.kind !== "para")
            return false;
        if ((m = text.match(/^(#{1,6}) /)))
            return convert(i, { kind: "heading", level: m[1].length, text: text.slice(m[0].length) });
        if ((m = text.match(/^([-*+]) \[( |x|X)\] /)) || (m = text.match(/^()\[( |x|X)?\] /)))
            return convert(i, { kind: "todo", marker: m[1] || "-", checked: m[2] === "x" || m[2] === "X", text: text.slice(m[0].length), indent: "", depth: 0 });
        if ((m = text.match(/^([-*+]) /)))
            return convert(i, { kind: "bullet", marker: m[1], text: text.slice(m[0].length), indent: "", depth: 0 });
        if ((m = text.match(/^(\d{1,9})([.)]) /)))
            return convert(i, { kind: "number", number: parseInt(m[1]), marker: m[2], text: text.slice(m[0].length), indent: "", depth: 0 });
        if (text.startsWith("> "))
            return convert(i, { kind: "quote", text: text.slice(2) });
        if ((m = text.match(/^(```|~~~)(\S*)$/)) && b.text === text)
            return convert(i, { kind: "code", fence: m[1], lang: m[2], text: "" });
        if (text === "---" || text === "***" || text === "___") {
            setFields(i, { kind: "rule", text: "" });
            blocks.insert(i + 1, blank("para"));
            changed("struct", i);
            focusBlock(i + 1, 0);
            return true;
        }
        return false;
    }
    // Enter: the text after the cursor goes to a new block below, of the same kind for a list
    function split(i, edit) {
        const b = blocks.get(i);
        if (sourceKinds.indexOf(b.kind) >= 0)
            return false;
        if (edit.selectionStart !== edit.selectionEnd)
            edit.remove(edit.selectionStart, edit.selectionEnd);
        const pos = edit.cursorPosition, text = blocks.get(i).text;
        const listy = isList(i);
        if ((listy || b.kind === "quote") && text === "") {
            if (listy && b.depth > 0)
                return indent(i, -1);
            return convert(i, { kind: "para", indent: "", depth: 0 });
        }
        const nb = blank(listy ? b.kind : "para");
        if (listy) {
            nb.indent = b.indent;
            nb.depth = b.depth;
            nb.marker = b.marker;
            nb.number = b.kind === "number" ? b.number + 1 : 1;
        }
        // A coloured text cut in two is coloured on both sides
        const halves = JSON.parse(FiliMarkdown.cut(text, pos));
        if (halves[0] === "" && text !== "") {
            // At the start: an empty block above, the cursor stays with the text
            Object.assign(nb, columns.place(i));
            blocks.insert(i, nb);
            changed("struct", i);
            focusBlock(i + 1, 0);
            return true;
        }
        setFields(i, { text: halves[0] });
        nb.text = halves[1];
        blocks.insert(i + 1, nb);
        changed("struct", i);
        focusBlock(i + 1, nb.text.match(/^(<!--fili:.*?-->)*/)[0].length);
        return true;
    }
    // Backspace at the start of a block: a list item, heading or quote becomes a paragraph; a paragraph joins the block above
    function mergeUp(i) {
        const b = blocks.get(i);
        if (b.kind === "front" || b.kind === "table")
            return false;
        if (b.kind !== "para") {
            if (isList(i) && b.depth > 0)
                return indent(i, -1);
            return convert(i, { kind: "para", indent: "", depth: 0 });
        }
        if (i === 0)
            return true;
        // The first block of a column, or under columns: nothing to join. An empty one goes, and its column with it
        if (!columns.together(i, i - 1)) {
            const stays = columns.together(i, i + 1);
            if (b.text === "" && blocks.count > 1) {
                blocks.remove(i);
                changed("struct", i - 1);
                focusBlock(stays ? i : i - 1, stays ? 0 : -1);
            } else {
                focusBlock(i - 1, -1);
            }
            return true;
        }
        const p = blocks.get(i - 1);
        if (p.kind === "rule") {
            blocks.remove(i - 1);
            changed("struct", i - 1);
            focusBlock(i - 1, 0);
            return true;
        }
        if (sourceKinds.indexOf(p.kind) >= 0) {
            if (b.text === "")
                blocks.remove(i);
            changed("struct", i - 1);
            focusBlock(i - 1, -1);
            return true;
        }
        const one = JSON.parse(FiliMarkdown.joined(p.text, b.text));
        setFields(i - 1, p.text === "" && p.kind === "para" ? { text: one.text, above: b.above } : { text: one.text });
        blocks.remove(i);
        changed("struct", i - 1);
        focusBlock(i - 1, one.pos);
        return true;
    }
    // Delete at the end of a block: the block below joins it
    function mergeDown(i) {
        if (i + 1 >= blocks.count || sourceKinds.indexOf(blocks.get(i).kind) >= 0)
            return false;
        if (!columns.together(i, i + 1))
            return true;
        const b = blocks.get(i), n = blocks.get(i + 1);
        if (n.kind === "rule") {
            blocks.remove(i + 1);
        } else if (sourceKinds.indexOf(n.kind) >= 0) {
            return true;
        } else {
            const one = JSON.parse(FiliMarkdown.joined(b.text, n.text));
            setFields(i, b.text === "" && b.kind === n.kind && !isList(i) ? { text: one.text, above: n.above } : { text: one.text });
            blocks.remove(i + 1);
            changed("struct", i);
            focusBlock(i, one.pos);
            return true;
        }
        changed("struct", i);
        return true;
    }
    // Tab / Shift+Tab on a list item: one level deeper or higher, never deeper than one under the item above
    function indent(i, delta) {
        if (!isList(i))
            return false;
        const b = blocks.get(i);
        const max = isList(i - 1) && columns.together(i - 1, i) ? blocks.get(i - 1).depth + 1 : 0;
        const depth = Math.max(0, Math.min(b.depth + delta, max));
        if (depth === b.depth)
            return true;
        // The indentation of a sibling at that depth, else one tab per level (Obsidian's default)
        let ws = "\t".repeat(depth);
        for (let j = i - 1; j >= 0 && isList(j) && columns.together(j, i); j--)
            if (blocks.get(j).depth === depth) {
                ws = blocks.get(j).indent;
                break;
            }
        const it = list.itemAtIndex(i), pos = it ? it.cursor() : 0;
        setFields(i, { depth: depth, indent: ws });
        changed("struct", i);
        if (!blockMode)
            focusBlock(i, pos);
        return true;
    }
    // A paragraph at the end of the note, under the columns that would end it
    function addLast() {
        blocks.append(Object.assign(blank("para"), columns.outside));
        changed("struct", blocks.count - 1);
        focusBlock(blocks.count - 1, 0);
    }
    function addBelow(i) {
        const nb = blank("para");
        nb.text = "/";
        blocks.insert(i + 1, nb);
        changed("struct", i + 1);
        focusBlock(i + 1, 1);
        Qt.callLater(() => updateSlash(i + 1, "/"));
    }
    // `place`: the column they go to (columns.place), that of the blocks around `to` by default
    function moveBlocks(from, n, to, place) {
        // The properties stay first
        if (hasProperties && (from === 0 || to === 0))
            return;
        const still = to >= from && to <= from + n;
        if (still && !place)
            return;
        const inner = to > 0 && to < blocks.count && columns.together(to - 1, to);
        const goal = place || (inner || columns.place(to).region > 0 && to > 0 ? columns.place(to - 1) : columns.outside);
        if (goal.region > 0 || !columns.whole(from, from + n - 1))
            for (let i = from; i < from + n; i++)
                columns.put(i, goal);
        else if (still)
            return;
        const dest = still ? from : to > from ? to - n : to;
        if (!still)
            blocks.move(from, dest, n);
        changed("struct", dest);
        selectBlocks(dest, dest + n - 1);
    }
    // One step up or down; at the edge of a column, into the next one or out of the region
    function stepBlocks(from, n, delta) {
        const j = delta < 0 ? from - 1 : from + n;
        const mine = columns.whole(from, from + n - 1) ? columns.outside : columns.place(from);
        if (j < 0 || j >= blocks.count) {
            if (mine.region > 0)
                moveBlocks(from, n, from, columns.outside);
            return;
        }
        const its = columns.place(j);
        if (its.region > 0 && mine.region === 0 && blocks.get(from).region > 0) {
            // Columns do not go into others: past them
            const s = columns.span(j);
            moveBlocks(from, n, delta < 0 ? s.from : s.to + 1, columns.outside);
        } else if (its.region === mine.region && its.col === mine.col) {
            moveBlocks(from, n, delta < 0 ? from - 1 : from + n + 1, mine);
        } else {
            moveBlocks(from, n, from, mine.region > 0 && its.region !== mine.region ? columns.outside : its);
        }
    }

    // ---- Clipboard ---------------------------------------------------------------------------------------
    function markdownOf(from, to) {
        const place = columns.whole(from, to - 1) ? {} : columns.outside;
        return FiliMarkdown.markdown(docJson(rows(from, to).map(r => Object.assign(r, { blanks: -1 }, place)), false)).replace(/\n+$/, "\n");
    }
    // `place`: the column they go to, that of the block before them by default
    function insertBlocks(at, list, place) {
        const goal = place || columns.place(at - 1);
        columns.adopt(list).forEach((b, k) => {
            const o = normalize(b);
            o.blanks = -1;
            if (goal.region > 0 || o.region <= 0)
                Object.assign(o, goal);
            blocks.insert(at + k, o);
        });
    }
    // Several lines pasted in a block become blocks; one line is pasted by the TextEdit itself
    function paste(i, edit) {
        const t = FiliMarkdown.clipboardText();
        const kind = blocks.get(i).kind;
        if (t === "" && importsFiles && sourceKinds.indexOf(kind) < 0 && FiliMarkdown.clipboardHasImage()) {
            insertRequested("clipboard-image", [], ticketFor(i, edit.cursorPosition));
            return true;
        }
        // An address pasted over words makes them a link
        const address = FiliMarkdown.webAddress(t);
        const from = edit.selectionStart, to = edit.selectionEnd;
        if (address !== "" && from !== to && sourceKinds.indexOf(kind) < 0) {
            const chosen = blocks.get(i).text.slice(from, to);
            if (FiliMarkdown.webAddress(chosen) === "" && chosen.indexOf("](") < 0 && chosen.indexOf("\n") < 0) {
                replaceRange(i, from, to, FiliMarkdown.link(chosen, address));
                return true;
            }
        }
        // A callout, a quote and code hold several lines: what is pasted stays in them, as text
        if (t !== "" && (kind === "callout" || kind === "quote" || sourceKinds.indexOf(kind) >= 0)) {
            const lines = t.replace(/\r\n?/g, "\n").replace(/\n+$/, "");
            const a = edit.selectionStart, b = edit.selectionEnd;
            const from = a === b ? edit.cursorPosition : a, to = a === b ? from : b;
            const text = blocks.get(i).text;
            setFields(i, { text: text.slice(0, from) + lines + text.slice(to) });
            changed("struct", i);
            focusBlock(i, from + lines.length);
            return true;
        }
        if (t.indexOf("\n") < 0)
            return false;
        const parsed = JSON.parse(FiliMarkdown.blocks(t));
        if (parsed.length === 0)
            return false;
        if (edit.selectionStart !== edit.selectionEnd)
            edit.remove(edit.selectionStart, edit.selectionEnd);
        const pos = edit.cursorPosition, b = blocks.get(i), before = b.text.slice(0, pos), after = b.text.slice(pos);
        const place = columns.place(i);
        let at = i + 1;
        if (b.text === "" && b.kind === "para") {
            blocks.remove(i);
            at = i;
        } else if (pos === 0) {
            at = i;
        } else {
            setFields(i, { text: before });
        }
        insertBlocks(at, parsed, place);
        if (pos > 0 && after !== "") {
            const rest = Object.assign(blank(b.kind), place);
            rest.text = after;
            blocks.insert(at + parsed.length, rest);
        }
        changed("struct", at);
        focusBlock(at + parsed.length - 1, -1);
        return true;
    }

    // ---- Block selection ---------------------------------------------------------------------------------
    function selectBlocks(a, b) {
        slash.visible = false;
        selA = Math.max(0, Math.min(a, blocks.count - 1));
        selB = Math.max(0, Math.min(b, blocks.count - 1));
        anchorBlock = selA;
        // An item of its own: giving the focus to the editor (a scope) would give it back to the text being typed in,
        // and Delete would then erase a character instead of the blocks
        blockKeys.forceActiveFocus();
        // Under the mouse the page scrolls at its edges (edgeScroll): a jump here would leave the pointer on another block
        if (watcher.anchor < 0)
            columns.reveal(selB);
    }
    // Where Shift+click starts its selection: the block being edited, or the first one of the last block selection (kept when
    // the selection is cleared by the same click)
    property int anchorBlock: -1
    // Shift+click on the block `i`: whole blocks from the anchor to it. False when there is no anchor or it is the same
    // block (the text selection of that block is then the right one)
    function extendSelection(i) {
        const a = anchorBlock >= 0 && anchorBlock < blocks.count ? anchorBlock : current;
        if (a < 0 || (a === i && !blockMode))
            return false;
        selectBlocks(a, i);
        anchorBlock = a;
        return true;
    }
    function clearSelection() {
        selA = -1;
        selB = -1;
        turnMenu.visible = false;
    }
    // Unhandled keys go on to the editor (below)
    Item { id: blockKeys }
    function deleteSelection() {
        const from = selFrom;
        blocks.remove(from, selTo - from + 1);
        if (blocks.count === 0)
            blocks.append(blank("para"));
        clearSelection();
        changed("struct", from);
        focusBlock(Math.min(from, blocks.count - 1), from < blocks.count ? 0 : -1);
    }
    // The copy of the first item of a list goes into the list, whose look it is
    function copies(from, to) {
        return rows(from, to).map((r, k) => isList(from + k) && firstItem(from + k) === from + k && extent(from + k) >= to - 1 ? Object.assign(r, { above: "" }) : r);
    }
    function duplicateSelection() {
        const copy = copies(selFrom, selTo + 1);
        const n = copy.length, at = selTo + 1;
        insertBlocks(at, copy, columns.whole(selFrom, selTo) ? columns.outside : columns.place(selTo));
        changed("struct", at);
        selectBlocks(at, at + n - 1);
    }

    // The selected blocks, or the block last edited, become one block of another kind (one undo step): "text", "h1",
    // "h2", "h3", "bullet", "number", "todo", "quote", "callout", "code". Several blocks are merged first, their texts
    // line after line (on one line for a heading). A divider, a table and the properties stay what they are, apart
    function turnInto(id) {
        const item = turnMenu.all.find(x => x.id === id);
        const from = blockMode ? selFrom : current, to = blockMode ? selTo : current;
        if (!item || !loaded || from < 0 || from >= blocks.count)
            return false;
        const keep = blockMode;
        const kind = item.spec.kind;
        const listy = listKinds.indexOf(kind) >= 0;
        const solid = i => ["rule", "table", "front"].indexOf(blocks.get(i).kind) >= 0;
        let gone = 0, first = -1;
        // Run by run of blocks that can be merged, from the last: what comes before does not move
        for (let end = to; end >= from; end--) {
            if (solid(end))
                continue;
            let start = end;
            while (start - 1 >= from && !solid(start - 1) && columns.together(start - 1, start))
                start--;
            const run = rows(start, end + 1);
            const head = run[0];
            const wasList = listKinds.indexOf(head.kind) >= 0;
            let lines = run.map(r => r.text).join("\n").split("\n");
            // An empty line ends a paragraph, an item or a heading: only code and boxes keep theirs
            if (["code", "quote", "callout"].indexOf(kind) < 0)
                lines = lines.filter(l => l.trim() !== "");
            const spec = Object.assign({ level: 1, marker: "-", number: 1, checked: head.kind === "todo" && head.checked, lang: "", fence: "", title: "", fold: "", indent: wasList && listy ? head.indent : "", depth: wasList && listy ? head.depth : 0 }, item.spec);
            if (kind === "callout" && head.kind === "callout")
                Object.assign(spec, { lang: head.lang, title: head.title, fold: head.fold });
            // Replaced, not changed in place: a text field that changes of format would report it as typing
            const made = Object.assign(blank(kind), spec, { text: lines.join(kind === "heading" ? " " : "\n"), blanks: run[run.length - 1].blanks,
                // That of a list stays with the items left
                above: wasList && !listy && extent(start) > end ? "" : head.above }, columns.place(start));
            blocks.remove(start, run.length);
            blocks.insert(start, made);
            gone += run.length - 1;
            first = start;
            end = start;
        }
        turnMenu.visible = false;
        if (first < 0)
            return false;
        changed("struct", first);
        if (keep)
            selectBlocks(from, to - gone);
        else
            focusBlock(first, -1);
        return true;
    }
    // The list of kinds, beside the selected blocks ("/" while they are selected)
    function openTurnMenu() {
        const it = list.itemAtIndex(selFrom);
        if (!blockMode || !it)
            return;
        const p = it.foot(ed);
        turnMenu.current = 0;
        turnMenu.x = Math.max(8, Math.min(p.x, ed.width - turnMenu.width - 8));
        turnMenu.y = Qt.binding(() => Math.max(8, Math.min(p.y, ed.height - turnMenu.height - 8)));
        turnMenu.visible = true;
    }
    FiliBlockMenu {
        id: turnMenu
        visible: false
        maxHeight: Math.min(320, ed.height - 24)
        all: slash.kinds.filter(x => x.id !== "divider" && x.id !== "property" && x.id !== "table")
        // From the bar over a selection, the selection is put back on the new block
        onPicked: item => {
            const s = ed.textSel;
            turnMenu.visible = false;
            ed.turnInto(item.id);
            if (s)
                Qt.callLater(() => Qt.callLater(ed.reselect, s));
        }
    }
    function reselect(s) {
        const it = s.i < blocks.count ? list.itemAtIndex(s.i) : null;
        if (!it || sourceKinds.indexOf(blocks.get(s.i).kind) >= 0)
            return;
        it.editItem.forceActiveFocus();
        it.editItem.select(Math.min(s.a, it.editItem.length), Math.min(s.b, it.editItem.length));
    }

    // ---- Context menu (right click) ------------------------------------------------------------------------
    // On the text being edited: the commands of the text; elsewhere on a block: those of the block, or of the selection
    property var menuTarget: null
    // The block whose text keeps its source and its selection while the menu has the keyboard
    property int menuRow: -1
    function turnEntries() {
        return { id: "turn", label: FiliHost.tr("Turn Into"), children: turnMenu.all.map(x => ({ id: "turn:" + x.id, label: x.label })) };
    }
    readonly property var hueNames: ({ gray: FiliHost.tr("Gray"), red: FiliHost.tr("Red"), orange: FiliHost.tr("Orange"), yellow: FiliHost.tr("Yellow"),
        green: FiliHost.tr("Green"), cyan: FiliHost.tr("Cyan"), blue: FiliHost.tr("Blue"), magenta: FiliHost.tr("Magenta") })
    // What the characters a..b of block i have (a === b: the coloured text around the cursor)
    function lookAt(i, a, b) {
        return JSON.parse(FiliMarkdown.lookAt(blocks.get(i).text, a, b, look));
    }
    // A colour as the menus show it: the background is the tint drawn behind the text
    function swatch(key, value) {
        if (value.startsWith("#"))
            return value.length === 9 ? "#" + value.slice(7) + value.slice(1, 7) : value;
        const c = hues[value];
        return !c ? "" : (key === "fill" ? FiliTheme.alpha(c, 0.24) : c).toString();
    }
    // `key`: "color" (of the text) or "fill" (behind it)
    function colourEntries(key, value) {
        const own = value.startsWith("#");
        return Object.keys(hues).map(h => ({ id: key + ":" + h, label: hueNames[h], swatch: swatch(key, h), checked: value === h })).concat([
            { separator: true },
            { id: key + ":", label: key === "fill" ? FiliHost.tr("No Background") : FiliHost.tr("Default Colour"), checked: value === "" },
            { id: key + "-other", label: FiliHost.tr("Other Colour…"), swatch: own ? swatch(key, value) : "", hint: own ? value : "", checked: own }
        ]);
    }
    function styleLabel(s) {
        const known = { important: FiliHost.tr("Important"), muted: FiliHost.tr("Muted"), boxed: FiliHost.tr("Boxed"), quiet: FiliHost.tr("Quiet"), caption: FiliHost.tr("Caption") };
        const words = s.name.replace(/-/g, " ");
        return known[s.name] || words.charAt(0).toUpperCase() + words.slice(1);
    }
    function styleEntries(now) {
        const list = styles.filter(s => s.text.length > 0).map(s => {
            const value = key => (s.text.find(k => k[0] === key) || ["", [""]])[1][0];
            const text = value("color"), fill = value("fill");
            return { id: "style:" + s.name, label: styleLabel(s), swatch: text !== "" ? swatch("color", text) : swatch("fill", fill), checked: now.style === s.name };
        });
        return list.concat([
            { separator: true },
            { id: "style:", label: FiliHost.tr("No Style"), checked: now.style === "" },
            { id: "style-new", label: FiliHost.tr("New Style from Selection…"), enabled: now.keys.length > 0 }
        ]);
    }
    function lookEntries(i, a, b) {
        const now = lookAt(i, a, b);
        return [
            { id: "colour", label: FiliHost.tr("Text Colour"), enabled: now.ok, children: colourEntries("color", now.color) },
            { id: "fill", label: FiliHost.tr("Background"), enabled: now.ok, children: colourEntries("fill", now.fill) },
            { id: "style", label: FiliHost.tr("Style"), enabled: now.ok, children: styleEntries(now) }
        ];
    }
    // `key`: "color", "fill" or "style"; an empty value takes it away. One undo step
    function setLook(i, a, b, key, value) {
        const text = blocks.get(i).text;
        const made = FiliMarkdown.colour(text, a, b, key, value, look);
        if (made === "")
            return false;
        const m = JSON.parse(made);
        if (m.text !== text) {
            setFields(i, { text: m.text });
            changed("struct", i);
        }
        selectText(i, a === b ? m.b : m.a, m.b);
        return true;
    }
    function selectText(i, a, b) {
        const uid = blocks.get(i).uid;
        focusBlock(i, b);
        Qt.callLater(() => {
            const at = indexOfUid(uid), it = at >= 0 ? list.itemAtIndex(at) : null;
            if (it)
                it.editItem.select(a, b);
        });
    }
    // The look of the blocks from..to, as a menu: what is checked is that of the first one
    function layoutEntries(from, to) {
        const f = frameOf(notesAt(from), blocks.get(from).kind === "table"), k = f.keys;
        const inColumn = blocks.get(from).region > 0, floats = f.side !== "";
        const has = key => k[key] || "";
        const choice = (key, list) => list.map(x => x === null ? { separator: true } : ({ id: "frame:" + key + "=" + x[0], label: x[1], checked: has(key) === x[0] }));
        const sizes = [["", FiliHost.tr("Default")], ["none", FiliHost.tr("None")], ["xs", FiliHost.tr("Extra Small")], ["s", FiliHost.tr("Small")],
            ["m", FiliHost.tr("Medium")], ["l", FiliHost.tr("Large")], ["xl", FiliHost.tr("Extra Large")]];
        const shares = ["75%", "66%", "50%", "33%", "25%"];
        if (/%$/.test(has("width")) && shares.indexOf(has("width")) < 0)
            shares.unshift(has("width"));
        const widths = floats ? [] : [["", FiliHost.tr("Text Column")]].concat(inColumn ? [] : [["wide", FiliHost.tr("Wide")], ["full", FiliHost.tr("Full Width")]], [null]);
        const line = has("border").split(","), drawn = line[0] === "thin" || line[0] === "thick";
        const styled = styles.map(s => {
            const value = key => (s.keys.find(x => x[0] === key) || ["", [""]])[1][0];
            return { id: "frame:style=" + s.name, label: styleLabel(s), swatch: swatch("fill", value("fill")) || swatch("color", value("color")), checked: f.styles.indexOf(s.name) >= 0 };
        });
        const words = sourceKinds.concat(["rule"]).indexOf(blocks.get(from).kind) < 0;
        return [
            { id: "frame-styles", label: FiliHost.tr("Style"), children: styled.concat([{ separator: true },
                { id: "frame:style=", label: FiliHost.tr("No Style"), checked: f.styles.length === 0 },
                { id: "frame-style", label: FiliHost.tr("New Style from Block…"), enabled: styleKeys(f).length > 0 }]) },
            { id: "frame-fills", label: FiliHost.tr("Background"), children: colourEntries("fill", has("fill") === "none" ? "" : has("fill")).map(e =>
                e.separator ? e : Object.assign(e, { id: e.id === "fill-other" ? "frame-fill" : "frame:fill=" + e.id.slice(5) })) },
            { separator: true },
            { id: "frame-width", label: FiliHost.tr("Width"), children: choice("width", widths.concat(shares.map(x => [x, x]))) },
            { id: "frame-align", label: FiliHost.tr("Align Block"), enabled: !floats && (f.share > 0 || floatable(from) !== null),
                children: choice("align", [["", FiliHost.tr("Left")], ["center", FiliHost.tr("Center")], ["right", FiliHost.tr("Right")]]) },
            { id: "frame-text", label: FiliHost.tr("Align Text"), enabled: words,
                children: choice("text", [["", FiliHost.tr("Left")], ["center", FiliHost.tr("Center")], ["right", FiliHost.tr("Right")], ["justify", FiliHost.tr("Justify")]]) },
            { id: "frame-padding", label: FiliHost.tr("Padding"), children: choice("padding", sizes) },
            { id: "frame-margin", label: FiliHost.tr("Margin"), children: choice("margin", sizes) },
            { id: "frame-border", label: FiliHost.tr("Border"), children: [
                { id: "frame:border=", label: FiliHost.tr("Default"), checked: line[0] === "" },
                { id: "frame:border=none", label: FiliHost.tr("None"), checked: line[0] === "none" },
                { id: "frame:border=" + ["thin"].concat(line.slice(1)).join(","), label: FiliHost.tr("Thin"), checked: line[0] === "thin" },
                { id: "frame:border=" + ["thick"].concat(line.slice(1)).join(","), label: FiliHost.tr("Thick"), checked: line[0] === "thick" },
                { separator: true }
            ].concat(drawn ? [{ id: "frame:border=" + line[0] + ",", label: FiliHost.tr("Default Colour"), checked: line.length < 2 }] : []).concat(Object.keys(hues).map(h => ({ id: "frame:border=" + (drawn ? line[0] : "thin") + "," + h, label: hueNames[h], swatch: swatch("color", h), checked: drawn && line[1] === h }))) },
            { id: "frame-radius", label: FiliHost.tr("Corners"), children: choice("radius", [["", FiliHost.tr("Default")], ["none", FiliHost.tr("Square")],
                ["s", FiliHost.tr("Slightly Rounded")], ["m", FiliHost.tr("Rounded")]]) },
            { separator: true },
            { id: "frame:clear-look=", label: FiliHost.tr("Clear Layout"), enabled: notesAt(from) !== "" && FiliMarkdown.framed(notesAt(from), "clear-look", "") !== notesAt(from) }
        ];
    }
    // What a new style takes of a block: how it looks, not where it is
    function styleKeys(f) {
        return Object.keys(f.keys).filter(k => /^(align|text|fill|border|radius)$|^(margin|padding)(\.|$)/.test(k) || k === "width" && f.side === "").map(k => [k, f.keys[k].split(",")]);
    }
    // `id`: of an entry of layoutEntries, for the blocks from..to
    function runLayout(id, from, to) {
        if (id.startsWith("frame:")) {
            const cut = id.indexOf("=");
            // "thin,": the border without its colour (each entry has its own id)
            setFrame(from, to, id.slice(6, cut), id.slice(cut + 1).replace(/,$/, ""));
            return;
        }
        // A colour or a name to type
        const f = frameOf(notesAt(from), blocks.get(from).kind === "table"), own = f.keys.fill || "";
        const uids = rows(from, to + 1).map(r => r.uid);
        valueFor = { uid: uids[0], uids: uids, what: id.slice(6), keys: styleKeys(f), base: f.styles[0] || "", pos: menuTarget && menuTarget.i >= 0 ? menuTarget.p : 0 };
        menuRow = -1;
        const it = list.itemAtIndex(from), p = it ? it.foot(ed) : Qt.point(columnX, 0);
        valueField.open(p.x, p.y, valueFor.what === "fill" && own.startsWith("#") ? own : "");
    }
    // The look of a block becomes a style of this document, and the blocks take it: one undo step
    function defineFrameStyle(uids, typed, base, keys) {
        const name = FiliMarkdown.styleName(typed);
        const front = FiliMarkdown.defineStyle(hasProperties ? blocks.get(0).text : "", name, base, JSON.stringify(keys));
        if (front === "")
            return false;
        if (hasProperties) {
            setFields(0, { text: front });
        } else {
            blocks.insert(0, Object.assign(blank("front"), { text: front }));
            current++;
            if (blockMode)
                selectBlocks(selFrom + 1, selTo + 1);
        }
        readStyles(false);
        const at = uids.map(indexOfUid).filter(i => i >= 0);
        for (let i = Math.min(...at); i <= Math.max(...at); i = extent(i) + 1)
            setNotes(i, FiliMarkdown.framed(FiliMarkdown.framed(notesAt(i), "clear-look", ""), "style", name));
        changed("struct", Math.min(...at));
        return true;
    }
    // The menu of the application: the colours or the styles (`what`: "colour", "style") of the selection, or the look of
    // the block ("layout")
    function openLookMenu(what) {
        if (what === "layout")
            return openLayoutMenu();
        const edit = currentEdit();
        if (!edit || sourceKinds.indexOf(blocks.get(current).kind) >= 0)
            return false;
        const a = edit.selectionStart, b = edit.selectionEnd;
        const list = lookList(what, current, a, b);
        if (!list)
            return false;
        menuTarget = { i: current, a: a, b: b, p: edit.cursorPosition };
        menuRow = current;
        const p = cursorPoint(current, a);
        contextMenu.open(p.x, p.y, list);
        return true;
    }
    function openLayoutMenu() {
        const edit = currentEdit();
        if (!blockMode && !edit) {
            if (current < 0 || current >= blocks.count)
                return false;
            selectBlocks(current, current);
        }
        const from = blockMode ? selFrom : current, it = list.itemAtIndex(from);
        if (!it || blocks.get(from).kind === "front")
            return false;
        menuTarget = blockMode ? { i: -1 } : { i: current, a: edit.selectionStart, b: edit.selectionEnd, p: edit.cursorPosition };
        menuRow = blockMode ? -1 : current;
        const p = blockMode ? it.foot(ed) : cursorPoint(current, edit.selectionStart);
        contextMenu.open(p.x, p.y, layoutEntries(from, blockMode ? selTo : current));
        return true;
    }
    function lookList(what, i, a, b) {
        const now = lookAt(i, a, b);
        if (!now.ok)
            return null;
        if (what === "style")
            return styleEntries(now);
        return colourEntries("color", now.color).concat([{ separator: true },
            { id: "fill", label: FiliHost.tr("Background"), children: colourEntries("fill", now.fill) }]);
    }
    // An exact colour, or the name of a new style, for the characters a..b of block i
    property var valueFor: null
    function openValueField(i, a, b, what) {
        pendingFocus = null;
        const now = lookAt(i, a, b);
        const own = what === "fill" ? now.fill : now.color;
        valueFor = { uid: blocks.get(i).uid, a: a, b: b, what: what, keys: now.keys, base: now.style };
        menuRow = -1;
        const p = cursorPoint(i, a);
        valueField.open(p.x, p.y, what !== "style" && own.startsWith("#") ? own : "");
    }
    // "f80", "#FF8800" → "#ff8800", "" when it is not a colour
    function exactColour(typed) {
        const m = typed.toLowerCase().match(/^#?([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/);
        return !m ? "" : "#" + (m[1].length === 3 ? m[1].replace(/./g, "$&$&") : m[1]);
    }
    function styleProblem(typed) {
        const name = FiliMarkdown.styleName(typed);
        if (name === "")
            return FiliHost.tr("Start with a letter");
        return styles.some(s => s.name === name) ? FiliHost.tr("This style exists already") : "";
    }
    // The look of the selection becomes a style of this document, and the selection takes it: one undo step
    function defineStyle(i, a, b, typed, base, keys) {
        const name = FiliMarkdown.styleName(typed);
        const front = FiliMarkdown.defineStyle(hasProperties ? blocks.get(0).text : "", name, base, JSON.stringify(keys));
        if (front === "")
            return false;
        if (hasProperties) {
            setFields(0, { text: front });
        } else {
            blocks.insert(0, Object.assign(blank("front"), { text: front }));
            i++;
        }
        readStyles(false);
        const made = FiliMarkdown.colour(blocks.get(i).text, a, b, "style", name, look);
        const m = made !== "" ? JSON.parse(made) : { text: blocks.get(i).text, a: a, b: b };
        setFields(i, { text: m.text });
        current = i;
        changed("struct", i);
        selectText(i, m.a, m.b);
        return true;
    }
    FiliValueField {
        id: valueField
        readonly property bool named: ed.valueFor !== null && ed.valueFor.what === "style"
        placeholder: named ? FiliHost.tr("Name of the style") : FiliHost.tr("Colour (#ff8800)")
        action: named ? FiliHost.tr("Add Style") : FiliHost.tr("Apply")
        check: typed => named ? ed.styleProblem(typed) : ed.exactColour(typed) === "" ? FiliHost.tr("Six digits or letters a to f") : ""
        onAccepted: value => {
            const t = ed.valueFor, i = t ? ed.indexOfUid(t.uid) : -1;
            if (i < 0)
                return;
            if (t.uids && t.what === "style")
                ed.defineFrameStyle(t.uids, value, t.base, t.keys);
            else if (t.uids)
                ed.setFrame(i, i + t.uids.length - 1, "fill", ed.exactColour(value));
            else if (t.what === "style")
                ed.defineStyle(i, t.a, t.b, value, t.base, t.keys);
            else
                ed.setLook(i, t.a, t.b, t.what, ed.exactColour(value));
        }
        onClosed: {
            const t = ed.valueFor, i = t ? ed.indexOfUid(t.uid) : -1;
            if (i >= 0 && t.uids && ed.blockMode)
                blockKeys.forceActiveFocus();
            else if (i >= 0 && t.uids)
                ed.focusBlock(i, t.pos);
            else if (i >= 0)
                ed.selectText(i, t.a, t.b);
        }
    }
    readonly property alias valueCard: valueField
    function textEntries(i, selected) {
        const list = [
            { id: "cut", label: FiliHost.tr("Cut"), hint: "Ctrl+X", enabled: selected },
            { id: "copy", label: FiliHost.tr("Copy"), hint: "Ctrl+C", enabled: selected },
            { id: "paste", label: FiliHost.tr("Paste"), hint: "Ctrl+V" },
            { id: "select-all", label: FiliHost.tr("Select All"), hint: "Ctrl+A" },
            { separator: true }
        ];
        if (sourceKinds.indexOf(blocks.get(i).kind) < 0)
            list.push({ id: "format", label: FiliHost.tr("Format"), children: [
                    { id: "mark:**", label: FiliHost.tr("Bold") }, { id: "mark:_", label: FiliHost.tr("Italic") },
                    { id: "mark:~~", label: FiliHost.tr("Strikethrough") }, { id: "mark:==", label: FiliHost.tr("Highlight") },
                    { id: "mark:`", label: FiliHost.tr("Inline Code") }] },
                ...lookEntries(i, menuTarget.a, menuTarget.b),
                { id: "link", label: FiliHost.tr("Add Link") }, { id: "note-link", label: FiliHost.tr("Link to a Note") });
        list.push({ id: "layout", label: FiliHost.tr("Block Layout"), children: layoutEntries(i, i) });
        list.push(turnEntries(), { id: "table", label: FiliHost.tr("Insert Table") }, { separator: true },
            { id: "duplicate", label: FiliHost.tr("Duplicate Block") },
            { id: "delete", label: FiliHost.tr("Delete Block"), danger: true });
        return list;
    }
    function floatEntries() {
        const p = selFrom === selTo ? floatable(selFrom) : null;
        if (!p)
            return [];
        return [
            { id: "float:left", label: FiliHost.tr("Float Left") },
            { id: "float:right", label: FiliHost.tr("Float Right") },
            { id: "float:none", label: FiliHost.tr("No Float") }
        ].filter(e => e.id !== "float:" + (p.side || "none")).concat([{ separator: true }]);
    }
    function columnEntries() {
        if (blocks.get(selFrom).region <= 0 || blocks.get(selFrom).region !== blocks.get(selTo).region)
            return [];
        return [
            { id: "columns:add", label: FiliHost.tr("Add Column"), enabled: columns.count(selFrom) < columns.most },
            { id: "columns:none", label: FiliHost.tr("Remove Columns") },
            { separator: true }
        ];
    }
    function blockEntries() {
        return floatEntries().concat(columnEntries(), [
            { id: "block-cut", label: FiliHost.tr("Cut"), hint: "Ctrl+X" },
            { id: "block-copy", label: FiliHost.tr("Copy"), hint: "Ctrl+C" },
            { id: "duplicate", label: FiliHost.tr("Duplicate"), hint: "Ctrl+D" },
            { separator: true },
            { id: "layout", label: FiliHost.tr("Block Layout"), enabled: blocks.get(selFrom).kind !== "front", children: layoutEntries(selFrom, selTo) },
            turnEntries(),
            { id: "table", label: FiliHost.tr("Insert Table") },
            { id: "up", label: FiliHost.tr("Move Up"), hint: "Ctrl+Shift+↑" },
            { id: "down", label: FiliHost.tr("Move Down"), hint: "Ctrl+Shift+↓" },
            { separator: true },
            { id: "delete", label: FiliHost.tr("Delete"), danger: true }
        ]);
    }
    // `at`: a point of the window
    function openContextMenu(i, at) {
        if (!loaded || i < 0 || i >= blocks.count)
            return;
        const p = ed.mapFromItem(null, at.x, at.y);
        const it = list.itemAtIndex(i);
        slash.visible = false;
        turnMenu.visible = false;
        if (!blockMode && it && it.editItem.activeFocus) {
            const edit = it.editItem;
            menuTarget = { i: i, a: edit.selectionStart, b: edit.selectionEnd, p: edit.cursorPosition };
            menuRow = i;
            contextMenu.open(p.x, p.y, textEntries(i, edit.selectionStart !== edit.selectionEnd));
            return;
        }
        if (!(blockMode && i >= selFrom && i <= selTo))
            selectBlocks(i, i);
        menuTarget = { i: -1 };
        contextMenu.open(p.x, p.y, blockEntries());
    }
    function runContext(id) {
        const t = menuTarget;
        if (!t)
            return;
        if (id === "table") {
            insertTable(t.i < 0 ? selTo : t.i);
            return;
        }
        if (t.i < 0) {
            if (id === "block-copy" || id === "block-cut")
                FiliMarkdown.copyText(markdownOf(selFrom, selTo + 1));
            if (id === "block-cut" || id === "delete")
                deleteSelection();
            else if (id === "duplicate")
                duplicateSelection();
            else if (id === "up" || id === "down")
                moveCurrent(id === "up" ? -1 : 1);
            else if (id.startsWith("turn:"))
                turnInto(id.slice(5));
            else if (id.startsWith("float:"))
                floatBlock(selFrom, id.slice(6));
            else if (id.startsWith("frame"))
                runLayout(id, selFrom, selTo);
            else if (id === "columns:add")
                columns.add(selFrom);
            else if (id === "columns:none")
                columns.dissolve(selFrom);
            return;
        }
        const it = list.itemAtIndex(t.i);
        if (!it)
            return;
        const edit = it.editItem;
        edit.forceActiveFocus();
        edit.cursorPosition = t.p;
        if (t.a !== t.b)
            edit.select(t.p === t.a ? t.b : t.a, t.p);
        current = t.i;
        const chosen = () => edit.getText(t.a, t.b).replace(/[\u2028\u2029]/g, "\n").replace(/\u00a0/g, " ");
        if (id === "copy" || id === "cut") {
            FiliMarkdown.copyText(chosen());
            if (id === "cut")
                edit.remove(t.a, t.b);
        } else if (id === "paste") {
            if (!paste(t.i, edit))
                edit.paste();
        } else if (id === "select-all") {
            edit.selectAll();
        } else if (id.startsWith("mark:")) {
            wrapInline(edit, id.slice(5));
        } else if (id === "clear" || id.startsWith("case:")) {
            rewriteSelection(t.i, t.a, t.b, id);
        } else if (/^(color|fill|style):/.test(id)) {
            const cut = id.indexOf(":");
            setLook(t.i, t.a, t.b, id.slice(0, cut), id.slice(cut + 1));
        } else if (/^(color|fill)-other$|^style-new$/.test(id)) {
            openValueField(t.i, t.a, t.b, id.split("-")[0]);
        } else if (id.startsWith("frame")) {
            runLayout(id, t.i, t.i);
        } else if (id === "link") {
            openLinkField(t.i, t.a, t.b);
        } else if (id === "note-link") {
            if (t.a === t.b) {
                edit.insert(t.a, "[[");
            } else {
                edit.insert(t.b, "]]");
                edit.insert(t.a, "[[");
                edit.cursorPosition = t.b + 4;
            }
        } else if (id.startsWith("turn:")) {
            turnInto(id.slice(5));
        } else if (id === "duplicate") {
            insertBlocks(t.i + 1, copies(t.i, t.i + 1));
            changed("struct", t.i + 1);
            focusBlock(t.i + 1, -1);
        } else if (id === "delete") {
            selectBlocks(t.i, t.i);
            deleteSelection();
        }
    }
    FiliPropertyTypes { id: propertyTypes }
    // The values of a select, a status or a list
    FiliOptionPicker {
        id: optionPicker
        onPicked: values => {
            const t = target;
            // An address or a number typed must look like one
            if (t.type === "email" && values.length > 0 && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(values[0]))
                return;
            if (t.type === "phone" && values.length > 0 && !/^\+?[\d\s().\/-]{3,}$/.test(values[0]))
                return;
            if (t.single)
                ed.editProperties(t.i, { text: [t.prop, values.length > 0 ? values[0] : ""] });
            else
                ed.editProperties(t.i, { items: [t.prop, values] });
        }
        onOptionChanged: (name, color) => ed.optionChanged(target.key, name, color)
        onOptionRemoved: name => ed.optionRemoved(target.key, name)
    }
    // The calendar of a date property
    FiliDatePicker {
        id: datePicker
        onPicked: value => {
            const t = target;
            ed.editProperties(t.i, { value: [t.prop, value] });
            ed.dateChanged(t.key, t.before, value);
        }
    }
    function openDate(i, prop, key, value, at) {
        const p = ed.mapFromItem(null, at.x, at.y);
        datePicker.target = { i: i, prop: prop, key: key, before: value };
        datePicker.open(p.x, p.y, value);
    }
    // Under `at` (window coordinates): the options of property `prop` (its key, its type), `values` chosen now
    function openOptions(i, prop, key, type, values, at) {
        const p = ed.mapFromItem(null, at.x, at.y);
        // An address or a number is not an option: what was kept from another type is not offered
        const addressed = type === "email" || type === "phone";
        const known = addressed ? [] : ((propertySchema || {})[key] || {}).options || [];
        // The address book offers its people, addresses (e-mail) or numbers (phone)
        const booked = contacts !== null && (type === "person" || type === "email" || type === "phone");
        const asOption = x => ({ name: x.name, color: "", hint: x.hint || "", person: x.person || x.name, photo: x.photo || "" });
        const book = booked ? contacts(type, "").map(asOption) : [];
        const options = known.concat(book.filter(b => !known.some(o => o.name === b.name))).concat(values.filter(v => !known.some(o => o.name === v) && !book.some(b => b.name === v)).map(v => ({ name: v, color: "" })));
        const single = type === "select" || type === "status" || type === "email" || type === "phone";
        optionPicker.target = { i: i, prop: prop, key: key, single: single, type: type };
        optionPicker.multi = !single;
        optionPicker.dot = type === "status";
        optionPicker.editable = propertySchema !== null && type !== "status" && type !== "email" && type !== "phone";
        optionPicker.canCreate = type !== "status";
        optionPicker.lookup = booked ? q => contacts(type, q).map(asOption) : null;
        optionPicker.open(p.x, p.y, options, values);
    }
    // Files added to a property of type files, as Markdown links
    function addPropertyFiles(prop, urls) {
        if (!hasProperties)
            return;
        const p = JSON.parse(FiliMarkdown.properties(blocks.get(0).text))[prop];
        if (!p)
            return;
        const links = urls.map(u => {
            const url = String(u);
            const name = decodeURIComponent(url.split("/").pop()).replace(/[\[\]]/g, "");
            return "[" + name + "](" + url.replace(/\(/g, "%28").replace(/\)/g, "%29") + ")";
        });
        const had = p.kind === "list" ? p.items : p.value !== "" ? [p.value] : [];
        editProperties(0, { items: [prop, had.concat(links)] });
    }

    // The people of a field of type person, when there are several: the one chosen is opened in the address book
    FiliMenu {
        id: peopleMenu
        overWindow: true
        onActivated: uid => ed.contactOpened(uid)
    }
    function openPeople(people, at) {
        const p = ed.mapFromItem(null, at.x, at.y);
        peopleMenu.open(p.x, p.y, people.map(x => ({ id: x.uid, label: x.name, iconName: "user" })));
    }

    PointHandler {
        acceptedButtons: Qt.LeftButton
        target: null
        // A press on the bar or its lists is a command, not a new selection
        onActiveChanged: ed.selecting = active && ![selBar, turnMenu].some(x => x.visible && x.contains(x.mapFromItem(ed, point.position.x, point.position.y)))
    }
    FiliSelectionBar {
        id: selBar
        visible: ed.textSel !== null && !ed.selecting && !ed.blockMode && !contextMenu.visible
        kind: ed.textSel ? ed.kindName(ed.textSel.i) : ""
        active: ed.marksOn(ed.textSel)
        tooltip: barTip
        onPicked: (id, item) => ed.runBar(id, item)
        onVisibleChanged: if (!visible) barTip.hide(barTip.target)
        onWidthChanged: Qt.callLater(ed.placeBar)
    }
    FiliTooltip { id: barTip }
    // Draws the comments of the colours and the styles: glyphs without a width (scripts/make-hidden-font.py)
    FiliHiddenFont { id: hiddenFont }
    readonly property bool hiddenReady: hiddenFont.status === FontLoader.Ready

    FiliMenu {
        id: contextMenu
        overWindow: true
        onActivated: id => id.startsWith("type:") ? ed.setPropertyType(id.slice(5)) : ed.runContext(id)
        // Closed: the keyboard goes back where it was, after the command chosen (if any) has run
        onVisibleChanged: if (!visible) Qt.callLater(ed.menuClosed)
    }
    function menuClosed() {
        if (contextMenu.visible)
            return;
        if (linkField.visible || valueField.visible) {
            menuRow = -1;
            return;
        }
        if (blockMode) {
            blockKeys.forceActiveFocus();
        } else if (menuRow >= 0 && menuRow < blocks.count) {
            const it = list.itemAtIndex(menuRow);
            if (it && current === menuRow)
                it.editItem.forceActiveFocus();
        }
        menuRow = -1;
    }

    // ---- The type of a property ----------------------------------------------------------------------------
    property var typeTarget: null
    function openTypeMenu(i, prop, kind, at) {
        const p = ed.mapFromItem(null, at.x, at.y);
        const read = JSON.parse(FiliMarkdown.properties(blocks.get(i).text))[prop];
        const key = read ? read.key : "";
        // The names Obsidian reads as lists stay lists
        if (propertySchema !== null && (key === "tags" || key === "aliases"))
            return;
        typeTarget = { i: i, prop: prop };
        menuTarget = null;
        const chosen = propertySchema === null ? kind : (propertySchema[key] || {}).type || propertyTypes.inferred(kind);
        const types = propertySchema === null ? propertyTypes.plain : propertyTypes.all;
        contextMenu.open(p.x, p.y, types.map(t => ({ id: "type:" + t.id, label: t.label, iconName: t.icon, checked: t.id === chosen })));
    }
    // The value follows as far as it can: a list from its commas, a box ticked for "true" or "yes", today for a date
    function setPropertyType(type) {
        const t = typeTarget;
        if (!t || t.i >= blocks.count)
            return;
        const p = JSON.parse(FiliMarkdown.properties(blocks.get(t.i).text))[t.prop];
        if (!p || p.kind === "raw")
            return;
        const known = propertySchema !== null;
        const kind = known ? propertyTypes.of(type).yaml : type;
        if (known)
            propertyTypeChosen(p.key, type);
        const text = p.kind === "list" ? p.items.join(", ") : p.value;
        if (p.kind === kind)
            return;
        if (kind === "text") {
            // Several values are not joined into one nobody chose: the list stays until one is picked
            if (!known || p.items.length <= 1 || type === "text")
                editProperties(t.i, { text: [t.prop, text] });
            else if (type === "select")
                editProperties(t.i, { text: [t.prop, p.items[0]] });
        } else if (kind === "list") {
            editProperties(t.i, { items: [t.prop, text.split(",").map(x => x.trim()).filter(x => x !== "")] });
        } else if (kind === "check") {
            editProperties(t.i, { check: [t.prop, /^(true|yes|1|x)$/i.test(text.trim())] });
        } else if (/^\d{4}-\d\d-\d\d$/.test(text)) {
            editProperties(t.i, { value: [t.prop, text] });
        } else if (!known || text === "") {
            editProperties(t.i, { value: [t.prop, Qt.formatDate(new Date(), "yyyy-MM-dd")] });
        }
    }

    Keys.onPressed: e => {
        if (!blockMode)
            return;
        if (turnMenu.visible) {
            e.accepted = true;
            if (e.key === Qt.Key_Up || e.key === Qt.Key_Down)
                turnMenu.step(e.key === Qt.Key_Up ? -1 : 1);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Tab)
                turnMenu.pick();
            else if (e.key === Qt.Key_Escape)
                turnMenu.visible = false;
            return;
        }
        if (e.text === "/") {
            e.accepted = true;
            openTurnMenu();
            return;
        }
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
        e.accepted = true;
        if (e.key === Qt.Key_Escape) {
            const i = selTo;
            clearSelection();
            // Back in the text: the next Esc is the form's
            if (inForm)
                focusBlock(i, -1);
        } else if (ctrl && shift && (e.key === Qt.Key_Up || e.key === Qt.Key_Down))
            moveCurrent(e.key === Qt.Key_Up ? -1 : 1);
        else if (e.key === Qt.Key_Up)
            shift ? selectBlocks(selA, selB - 1) : selectBlocks(selFrom - 1, selFrom - 1);
        else if (e.key === Qt.Key_Down)
            shift ? selectBlocks(selA, selB + 1) : selectBlocks(selTo + 1, selTo + 1);
        else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete)
            deleteSelection();
        else if (ctrl && e.key === Qt.Key_C)
            FiliMarkdown.copyText(markdownOf(selFrom, selTo + 1));
        else if (ctrl && e.key === Qt.Key_X) {
            FiliMarkdown.copyText(markdownOf(selFrom, selTo + 1));
            deleteSelection();
        } else if (ctrl && e.key === Qt.Key_V) {
            const parsed = JSON.parse(FiliMarkdown.blocks(FiliMarkdown.clipboardText()));
            if (parsed.length > 0) {
                const from = selFrom;
                const place = columns.whole(from, selTo) ? columns.outside : columns.place(from);
                blocks.remove(from, selTo - from + 1);
                insertBlocks(from, parsed, place);
                clearSelection();
                changed("struct", from);
                focusBlock(from + parsed.length - 1, -1);
            }
        } else if (ctrl && e.key === Qt.Key_A)
            selectBlocks(0, blocks.count - 1);
        else if (ctrl && e.key === Qt.Key_D)
            duplicateSelection();
        else if (ctrl && e.key === Qt.Key_Z)
            shift ? redo() : undo();
        else if (ctrl && e.key === Qt.Key_Y)
            redo();
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
            const d = e.key === Qt.Key_Backtab || shift ? -1 : 1;
            const [a, b] = [selA, selB];
            for (let i = selFrom; i <= selTo; i++)
                indent(i, d);
            selA = a;
            selB = b;
        } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            const i = selFrom;
            clearSelection();
            focusBlock(i, -1);
        } else
            e.accepted = false;
    }

    // ---- Keys in a block ---------------------------------------------------------------------------------
    // Called by the TextEdit of block i before it handles a key; true when the editor took it
    function key(i, e, edit) {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
        const k = e.key;
        if (slash.visible && slash.index === i && slash.open) {
            if (k === Qt.Key_Up || k === Qt.Key_Down) {
                slash.step(k === Qt.Key_Up ? -1 : 1);
                return true;
            }
            if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Tab) {
                slash.pick();
                return true;
            }
            if (k === Qt.Key_Escape) {
                slash.visible = false;
                return true;
            }
        }
        if (atMenu.visible && atMenu.index === i && atMenu.open) {
            if (k === Qt.Key_Up || k === Qt.Key_Down) {
                atMenu.step(k === Qt.Key_Up ? -1 : 1);
                return true;
            }
            if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Tab) {
                atMenu.pick();
                return true;
            }
            if (k === Qt.Key_Escape) {
                atMenu.visible = false;
                return true;
            }
        }
        if (linkMenu.visible && linkMenu.index === i && linkMenu.open) {
            if (k === Qt.Key_Up || k === Qt.Key_Down) {
                linkMenu.step(k === Qt.Key_Up ? -1 : 1);
                return true;
            }
            if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Tab) {
                linkMenu.pick();
                return true;
            }
            if (k === Qt.Key_Escape) {
                linkMenu.visible = false;
                return true;
            }
        }
        if (ctrl && k === Qt.Key_Z) {
            shift ? redo() : undo();
            return true;
        }
        if (ctrl && k === Qt.Key_Y) {
            redo();
            return true;
        }
        if (ctrl && k === Qt.Key_A && edit.selectionEnd - edit.selectionStart >= edit.length) {
            selectBlocks(0, blocks.count - 1);
            return true;
        }
        if (ctrl && k === Qt.Key_V && !shift)
            return paste(i, edit);
        if (ctrl && !shift && k === Qt.Key_K && sourceKinds.indexOf(blocks.get(i).kind) < 0) {
            const a = edit.selectionStart, b = edit.selectionEnd;
            openLinkField(i, a === b ? edit.cursorPosition : a, a === b ? edit.cursorPosition : b);
            return true;
        }
        if (ctrl && !shift && (k === Qt.Key_B || k === Qt.Key_I || k === Qt.Key_E) && sourceKinds.indexOf(blocks.get(i).kind) < 0) {
            wrapInline(edit, k === Qt.Key_B ? "**" : k === Qt.Key_I ? "_" : "`");
            return true;
        }
        if (ctrl && shift && (k === Qt.Key_Up || k === Qt.Key_Down)) {
            const pos = edit.cursorPosition;
            const uid = blocks.get(i).uid;
            stepBlocks(i, 1, k === Qt.Key_Up ? -1 : 1);
            clearSelection();
            focusBlock(indexOfUid(uid), pos);
            return true;
        }
        if (k === Qt.Key_Escape) {
            if (inForm)
                return false;
            selectBlocks(i, i);
            return true;
        }
        const noSel = edit.selectionStart === edit.selectionEnd;
        const firstLine = edit.cursorRectangle.y < edit.cursorRectangle.height / 2;
        const lastLine = edit.cursorRectangle.y + edit.cursorRectangle.height > edit.contentHeight - edit.cursorRectangle.height / 2;
        const b = blocks.get(i);
        if ((k === Qt.Key_Return || k === Qt.Key_Enter) && !shift)
            return split(i, edit);
        if (passHidden(i, k, edit, noSel, shift, ctrl))
            return true;
        if (k === Qt.Key_Backspace && noSel && edit.cursorPosition === 0)
            return mergeUp(i);
        if (k === Qt.Key_Delete && noSel && edit.cursorPosition === edit.length)
            return mergeDown(i);
        if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
            if (isList(i))
                return indent(i, k === Qt.Key_Backtab || shift ? -1 : 1);
            if (inForm && b.kind !== "code") {
                leaving(k === Qt.Key_Backtab || shift ? -1 : 1);
                return true;
            }
            return b.kind !== "code";
        }
        if (shift && k === Qt.Key_Up && firstLine && (noSel || edit.selectionStart === 0)) {
            selectBlocks(i, i - 1 >= 0 && edit.cursorPosition === 0 ? i - 1 : i);
            return true;
        }
        if (shift && k === Qt.Key_Down && lastLine && (noSel || edit.selectionEnd === edit.length)) {
            selectBlocks(i, edit.cursorPosition === edit.length && i + 1 < blocks.count ? i + 1 : i);
            return true;
        }
        if (shift || ctrl)
            return false;
        const it = list.itemAtIndex(i);
        const x = it ? it.cursorX() : 0;
        if (k === Qt.Key_Up && firstLine) {
            const j = columns.next(i, true, x);
            if (showTitle && (j < 0 || j === 0 && hasProperties)) {
                focusTitle();
                return true;
            }
            if (j >= 0) {
                focusBlockAtX(j, x, true);
                return true;
            }
        }
        if (k === Qt.Key_Down && lastLine) {
            const j = columns.next(i, false, x);
            if (j >= 0) {
                focusBlockAtX(j, x, false);
                return true;
            }
            // Under the columns that end the note, a paragraph to go on
            if (b.region > 0) {
                addLast();
                return true;
            }
        }
        if (k === Qt.Key_Left && noSel && edit.cursorPosition === 0 && i > 0) {
            focusBlock(i - 1, -1);
            return true;
        }
        if (k === Qt.Key_Right && noSel && edit.cursorPosition === edit.length && i + 1 < blocks.count) {
            focusBlock(i + 1, 0);
            return true;
        }
        return false;
    }

    // An arrow, Backspace or Delete beside a hidden comment: the cursor passes it first, for the key to reach the text that is
    // seen. True when there is none on that side
    function passHidden(i, k, edit, noSel, shift, ctrl) {
        const arrow = k === Qt.Key_Left || k === Qt.Key_Right;
        const row = list.itemAtIndex(i);
        if (!row || !arrow && k !== Qt.Key_Backspace && k !== Qt.Key_Delete || !noSel && !(arrow && shift))
            return false;
        const back = k === Qt.Key_Left || k === Qt.Key_Backspace;
        if (arrow && ctrl) {
            row.heading = back ? -1 : 1;
            Qt.callLater(() => { if (row) row.heading = 0; });
        }
        const to = row.across(back);
        if (to < 0)
            return false;
        const edge = to === 0 || to === edit.length;
        if (arrow && shift) {
            if (!edge)
                edit.moveCursorSelection(to, TextEdit.SelectCharacters);
            return edge;
        }
        edit.cursorPosition = to;
        // The end of a coloured text that ends the block: one press goes out of the colour, the next to the block after
        return edge && k === Qt.Key_Right;
    }

    // Ctrl+B, Ctrl+I, Ctrl+E: the selection between marks (bold, italic, code), or a pair of marks around the cursor.
    // A selection already between those marks loses them
    function wrapInline(edit, mark) {
        let a = edit.selectionStart, b = edit.selectionEnd;
        const n = mark.length;
        // Marks do not take the spaces around the words
        const chosen = edit.getText(a, b);
        if (chosen.trim() !== "") {
            a += chosen.match(/^\s*/)[0].length;
            b -= chosen.match(/\s*$/)[0].length;
        }
        if (a !== b && marked(edit, a, b, mark)) {
            edit.remove(b, b + n);
            edit.remove(a - n, a);
            edit.select(a - n, b - n);
            return;
        }
        if (b - a > 2 * n && edit.getText(a, a + n) === mark && edit.getText(b - n, b) === mark) {
            edit.remove(b - n, b);
            edit.remove(a, a + n);
            edit.select(a, b - 2 * n);
            return;
        }
        edit.insert(b, mark);
        edit.insert(a, mark);
        if (a !== b)
            edit.select(a + n, b + n);
        else
            edit.cursorPosition = a + n;
    }
    function marked(edit, a, b, mark) {
        const n = mark.length;
        return a >= n && b + n <= edit.length && edit.getText(a - n, a) === mark && edit.getText(b, b + n) === mark;
    }
    // "clear": the selection without its marks and links; "case:upper", "case:lower", "case:title". One undo step
    function rewriteSelection(i, a, b, how) {
        if (a === b)
            return;
        const made = JSON.parse(FiliMarkdown.rewrite(blocks.get(i).text, a, b, how, look));
        if (made.text === blocks.get(i).text)
            return;
        setFields(i, { text: made.text });
        changed("struct", i);
        Qt.callLater(() => {
            const it = list.itemAtIndex(i);
            if (it)
                it.editItem.select(made.a, made.b);
        });
    }

    // ---- Bar over a selection of text ------------------------------------------------------------------------
    // {i, a, b} of the text selected in the block being edited, or null
    property var textSel: null
    // The mouse is still choosing: the bar waits for the release
    property bool selecting: false
    readonly property alias selectionBar: selBar
    readonly property alias menu: contextMenu
    function selectionMoved(i, edit) {
        const on = edit.activeFocus && edit.selectionStart !== edit.selectionEnd && i >= 0 && i < blocks.count
            && sourceKinds.indexOf(blocks.get(i).kind) < 0;
        if (on) {
            textSel = { i: i, a: edit.selectionStart, b: edit.selectionEnd };
            Qt.callLater(placeBar);
        } else if (textSel && (textSel.i === i || i < 0)) {
            // -1: its row is going away
            textSel = null;
            turnMenu.visible = false;
        }
    }
    // Above the start of the selection, or under its end when there is no room
    function placeBar() {
        const s = textSel, it = s ? list.itemAtIndex(s.i) : null;
        if (!it)
            return;
        const edit = it.editItem;
        const from = edit.positionToRectangle(s.a), to = edit.positionToRectangle(s.b);
        const top = edit.mapToItem(ed, from.x, from.y), end = edit.mapToItem(ed, to.x, to.y + to.height);
        const above = top.y - selBar.height - FiliTheme.space2;
        selBar.x = Math.round(Math.max(FiliTheme.space2, Math.min(top.x - FiliTheme.space2, ed.width - selBar.width - FiliTheme.space2)));
        selBar.y = Math.round(above >= FiliTheme.space2 ? above : end.y + FiliTheme.space2);
    }
    function kindName(i) {
        const b = i >= 0 && i < blocks.count ? blocks.get(i) : null;
        const x = b ? turnMenu.all.find(x => x.spec.kind === b.kind && (b.kind !== "heading" || x.spec.level === Math.min(b.level, 3))) : null;
        return x ? x.label : "";
    }
    // The marks around the selection, shown pressed
    function marksOn(s) {
        const it = s ? list.itemAtIndex(s.i) : null;
        if (!it)
            return [];
        const now = lookAt(s.i, s.a, s.b);
        return ["**", "_", "~~", "==", "`"].filter(m => marked(it.editItem, s.a, s.b, m)).map(m => "mark:" + m)
            .concat(now.color + now.fill !== "" ? ["colour"] : [], now.style !== "" ? ["style"] : []);
    }
    function runBar(id, item) {
        const s = textSel;
        const it = s ? list.itemAtIndex(s.i) : null;
        if (!it)
            return;
        const under = item.mapToItem(ed, 0, item.height + FiliTheme.space2);
        if (id === "turn") {
            turnMenu.current = 0;
            // Under the button, else over the bar, else beside the button: never over it
            const below = under.y + turnMenu.height <= ed.height - 8;
            const above = !below && selBar.y - turnMenu.height - FiliTheme.space1 >= 8;
            const beside = !below && !above;
            turnMenu.x = Math.max(8, Math.min(under.x + (beside ? item.width : 0), ed.width - turnMenu.width - 8));
            turnMenu.y = below ? under.y : above ? selBar.y - turnMenu.height - FiliTheme.space1 : Math.max(8, ed.height - turnMenu.height - 8);
            current = s.i;
            turnMenu.visible = !turnMenu.visible;
            return;
        }
        turnMenu.visible = false;
        if (id === "more") {
            openContextMenu(s.i, item.mapToItem(null, 0, item.height + FiliTheme.space1));
            return;
        }
        menuTarget = { i: s.i, a: s.a, b: s.b, p: it.editItem.cursorPosition };
        if (id === "case") {
            menuRow = s.i;
            contextMenu.open(under.x, under.y, [{ id: "case:upper", label: FiliHost.tr("UPPERCASE") },
                { id: "case:lower", label: FiliHost.tr("lowercase") }, { id: "case:title", label: FiliHost.tr("Title Case") }]);
            return;
        }
        if (id === "colour" || id === "style") {
            const entries = lookList(id, s.i, s.a, s.b);
            if (entries) {
                menuRow = s.i;
                contextMenu.open(under.x, under.y, entries);
            }
            return;
        }
        runContext(id);
    }

    // The commands of the menu, on the block last edited (its own keys do the same while typing)
    function currentEdit() {
        const it = list.itemAtIndex(current);
        return it && it.editItem.activeFocus ? it.editItem : null;
    }
    function format(mark) {
        const edit = currentEdit();
        if (edit && sourceKinds.indexOf(blocks.get(current).kind) < 0)
            wrapInline(edit, mark);
    }
    function moveCurrent(delta) {
        const from = blockMode ? selFrom : current, n = blockMode ? selTo - selFrom + 1 : 1;
        if (from >= 0)
            stepBlocks(from, n, delta);
    }
    function duplicateCurrent() {
        if (!blockMode && current >= 0)
            selectBlocks(current, current);
        if (blockMode)
            duplicateSelection();
    }

    // ---- Properties (front matter), always the first block ---------------------------------------------------
    readonly property bool hasProperties: blocks.count > 0 && blocks.get(0).kind === "front"
    // A change of a field: one undo step; the last property gone, so is the block
    function editProperties(i, change) {
        const before = blocks.get(i).text;
        const text = FiliMarkdown.editProperties(before, JSON.stringify(change));
        if (text === before)
            return;
        if (text === "") {
            blocks.remove(i);
            if (blocks.count === 0)
                blocks.append(blank("para"));
        } else {
            setFields(i, { text: text });
        }
        changed("struct", i);
    }
    // The cells of a table block as its new Markdown text: one undo step
    function editTable(i, text) {
        if (i < 0 || i >= blocks.count || blocks.get(i).text === text)
            return;
        setFields(i, { text: text });
        changed("struct", i);
    }
    function removeTable(i) {
        selectBlocks(i, i);
        deleteSelection();
    }
    function copyPlain(text) { FiliMarkdown.copyText(text); }
    function plainClipboard() { return FiliMarkdown.clipboardText(); }
    // A table of two columns in place of an empty block, else under block i; its first cell is typed in
    function insertTable(i) {
        if (!loaded || i < 0 || i >= blocks.count)
            return;
        const b = blocks.get(i);
        const empty = b.kind === "para" && b.text === "";
        const at = empty ? i : i + 1;
        if (!empty)
            blocks.insert(at, blank("para"));
        setFields(at, { kind: "table", text: "|     |     |\n| --- | --- |\n|     |     |", indent: "", depth: 0 });
        if (at === blocks.count - 1)
            blocks.insert(at + 1, blank("para"));
        changed("struct", at);
        clearSelection();
        Qt.callLater(() => focusBlock(at, 0));
    }
    // The row and column commands of a table: `run(id)` is called with the entry chosen
    property var tableRun: null
    readonly property bool tableMenuOpen: tableRun !== null
    FiliMenu {
        id: tableMenu
        overWindow: true
        onActivated: id => { const f = ed.tableRun; ed.tableRun = null; if (f) f(id); }
    }
    function openTableMenu(at, entries, run) {
        const p = ed.mapFromItem(null, at.x, at.y);
        tableRun = run;
        tableMenu.open(p.x, p.y, entries);
    }
    // A new property, its name ready to be typed
    function addProperty() {
        if (!loaded)
            return;
        if (!hasProperties) {
            const b = blank("front");
            b.text = FiliMarkdown.editProperties("", JSON.stringify("add"));
            blocks.insert(0, b);
            changed("struct", 0);
        } else {
            editProperties(0, "add");
        }
        const last = JSON.parse(FiliMarkdown.properties(blocks.get(0).text)).length - 1;
        Qt.callLater(() => {
            list.positionViewAtBeginning();
            const row = list.itemAtIndex(0);
            if (row)
                Qt.callLater(row.editName, last);
        });
    }

    // Opens a list under a line (`bottom`), or above it (`top`) when there is more room: whole on the page, whatever its
    // height, it scrolls past what is free.
    // `grows`: its lines come later
    function dropMenu(menu, most, top, bottom, grows) {
        const frame = 2 * FiliTheme.space1, free = ed.height - bottom - 8 - frame, over = top - 8 - frame;
        menu.maxHeight = most;
        const below = (grows ? most : menu.height - frame) <= free || free >= over;
        menu.maxHeight = Math.max(56, Math.min(most, below ? free : over));
        menu.y = below ? bottom : Qt.binding(() => top - menu.height);
    }

    // ---- "/" menu ----------------------------------------------------------------------------------------
    function updateSlash(i, text) {
        const b = blocks.get(i);
        if (b && b.kind === "para" && /^\/[^\s\/]{0,20}$/.test(text)) {
            const it = list.itemAtIndex(i);
            if (!it)
                return;
            const p = it.foot(ed);
            slash.index = i;
            slash.query = text.slice(1);
            slash.x = Math.min(p.x, ed.width - slash.width - 8);
            dropMenu(slash, 320, p.y - it.drawing.height, p.y);
            slash.visible = true;
        } else if (slash.index === i) {
            slash.visible = false;
        }
    }
    // The kinds of block, then what can be inserted: the web link, and what the host offers
    function slashEntries() {
        const group = FiliHost.tr("Insert");
        // A field of a form has no properties
        return slash.kinds.filter(k => !inForm || k.id !== "property").concat([2, 3, 4].map(n => ({ id: "columns:" + n, label: FiliHost.tr("%1 Columns").arg(n), hint: "", columns: n })), [{ id: "web-link", label: FiliHost.tr("Web Link"), hint: "Ctrl+K", group: group }],
            inserts.map(x => ({ id: "insert:" + x.id, label: x.label, hint: x.hint || "", group: group, what: x })));
    }
    FiliBlockMenu {
        id: slash
        visible: false
        all: ed.slashEntries()
        onPicked: item => {
            const i = index;
            visible = false;
            if (item.id === "web-link" || item.what) {
                setFields(i, { text: "" });
                ed.changed("struct", i);
                // A card takes the keyboard itself: a focus on the block, which comes later, would take it back
                if (item.what && !item.what.pick)
                    ed.focusBlock(i, 0);
                if (!item.what)
                    ed.openLinkField(i, 0, 0);
                else if (item.what.pick)
                    ed.openPicker(i, item.what);
                else
                    ed.insertRequested(item.what.id, [], ed.ticketFor(i, 0));
                return;
            }
            if (item.columns) {
                setFields(i, { text: "" });
                columns.make(i, item.columns);
                return;
            }
            // Not a block of its own: a field of the properties, at the top of the note
            if (item.id === "property") {
                setFields(i, { text: "" });
                ed.changed("struct", i);
                ed.addProperty();
                return;
            }
            if (item.id === "table") {
                setFields(i, { text: "" });
                ed.insertTable(i);
                return;
            }
            const spec = Object.assign({ text: "", indent: "", depth: 0 }, item.spec);
            if (spec.kind === "rule") {
                setFields(i, spec);
                blocks.insert(i + 1, ed.blank("para"));
                ed.changed("struct", i);
                ed.focusBlock(i + 1, 0);
            } else {
                ed.convert(i, spec, 0);
            }
        }
    }

    // ---- "@": a day, or a person ----------------------------------------------------------------
    // The days offered for what follows "@": today, tomorrow, the week ahead, or a day typed
    function days(query) {
        const q = query.toLowerCase(), out = [];
        const day = n => { const d = new Date(); d.setDate(d.getDate() + n); return d; };
        const names = [FiliHost.tr("Today"), FiliHost.tr("Tomorrow")];
        for (let n = 0; n < 8; n++) {
            const d = day(n), iso = Qt.formatDate(d, "yyyy-MM-dd");
            const label = n < 2 ? names[n] : Qt.locale().dayName(d.getDay(), Locale.LongFormat);
            if (q === "" && n < 2 || q !== "" && (label.toLowerCase().startsWith(q) || iso.startsWith(q)))
                out.push({ id: iso, label: label, hint: iso.slice(5), insert: iso });
        }
        if (out.length === 0 && /^\d{4}-\d\d-\d\d$/.test(q))
            out.push({ id: q, label: q, hint: "", insert: q });
        return out.slice(0, 3);
    }
    // What is being typed before the cursor: a day or a person after "@", a tag after "#", a heading after "[[Note#"
    function completing(i, text, edit) {
        const b = blocks.get(i);
        if (!b || sourceKinds.indexOf(b.kind) >= 0)
            return null;
        const before = text.slice(0, edit.cursorPosition);
        let m;
        if (rowSources.indexOf("heading") >= 0 && (m = before.match(/\[\[([^\[\]|#\n]{1,80})#([^\[\]|#\n]{0,60})$/)))
            return { trigger: "heading", query: m[1] + "#" + m[2], typed: m[2] };
        if ((m = before.match(/(^|[\s(])@([^\s@\[\]()]{0,30})$/)))
            return { trigger: "@", query: m[2], typed: m[2] };
        // A letter first: "# " at the start of a block stays the heading shortcut
        if (rowSources.indexOf("#") >= 0 && (m = before.match(/(^|[\s(])#([^\s#\[\]()]{1,40})$/)))
            return { trigger: "#", query: m[2], typed: m[2] };
        return null;
    }
    function updateComplete(i, text, edit) {
        const c = completing(i, text, edit);
        if (!c) {
            if (atMenu.index === i) {
                atMenu.visible = false;
                atMenu.ticket = 0;
                peopleTimer.stop();
            }
            return;
        }
        const r = edit.cursorRectangle, p = edit.mapToItem(ed, r.x, r.y + r.height);
        atMenu.index = i;
        atMenu.pos = edit.cursorPosition;
        atMenu.trigger = c.trigger;
        atMenu.query = "";
        atMenu.typed = c.typed;
        atMenu.asked = c.query;
        atMenu.ticket = 0;
        atMenu.all = c.trigger === "@" ? days(c.typed) : [];
        atMenu.x = Math.max(8, Math.min(p.x, ed.width - atMenu.width - 8));
        dropMenu(atMenu, 280, p.y - r.height, p.y + 4, true);
        atMenu.visible = true;
        if (c.typed !== "" || c.trigger === "heading")
            peopleTimer.restart();
        else
            peopleTimer.stop();
    }
    // The rows come once the typing pauses: the application may ask another one
    Timer {
        id: peopleTimer
        interval: 120
        onTriggered: ed.offerPeople()
    }
    function offerPeople() {
        if (!atMenu.visible)
            return;
        if (atMenu.trigger === "@") {
            const group = FiliHost.tr("People");
            const people = ed.people ? ed.people(atMenu.typed).map(p => ({ id: p.insert, label: p.name, hint: "", insert: p.insert, group: group })) : [];
            atMenu.all = days(atMenu.typed).concat(people);
        }
        if (rowSources.indexOf(atMenu.trigger) >= 0) {
            atMenu.ticket = ++ticketSeq;
            rowsRequested(atMenu.trigger, atMenu.asked, atMenu.ticket);
        }
    }
    function asRows(rows) {
        return rows.map(r => ({ id: r.insert, label: r.label, hint: r.hint || "", insert: r.insert, group: r.group || "" }));
    }
    // The answer to rowsRequested; a late one, for what is no longer typed, is dropped
    function offerRows(ticket, rows) {
        if (ticket === picker.ticket && picker.visible) {
            picker.rows = asRows(rows);
            return;
        }
        if (ticket !== atMenu.ticket || !atMenu.visible)
            return;
        let more = asRows(rows);
        const typed = atMenu.typed.toLowerCase();
        // A tag not used yet
        if (atMenu.trigger === "#" && !/^\d*$/.test(typed) && !more.some(r => r.label.toLowerCase() === "#" + typed))
            more.push({ id: "new-tag", label: "#" + atMenu.typed, hint: FiliHost.tr("New tag"), insert: "#" + atMenu.typed, group: "" });
        const kept = atMenu.trigger === "@" ? atMenu.all : [];
        atMenu.all = kept.concat(more);
    }
    function pickAt(item) {
        const i = atMenu.index, pos = atMenu.pos, trigger = atMenu.trigger;
        atMenu.visible = false;
        peopleTimer.stop();
        const text = blocks.get(i).text;
        let start = text.slice(0, pos).lastIndexOf(trigger === "@" ? "@" : "#");
        let rest = text.slice(pos), insert = item.insert, after = 1;
        if (trigger === "heading") {
            start++;
            if (!rest.startsWith("]]"))
                insert += "]]";
            after = rest.startsWith("]]") ? 2 : 0;
        } else if (!rest.startsWith(" ")) {
            rest = " " + rest;
        }
        setFields(i, { text: text.slice(0, start) + insert + rest });
        changed("struct", i);
        focusBlock(i, start + insert.length + after);
    }
    FiliBlockMenu {
        id: atMenu
        visible: false
        property int pos: 0
        property string trigger: "@"
        property string typed
        property string asked
        property int ticket: 0
        maxHeight: 280
        width: 300
        all: []
        onPicked: item => ed.pickAt(item)
    }

    // ---- Inserting: a web link, a thing of the host -----------------------------------------------------------
    property int ticketSeq: 0
    // Where an answer of the host goes, per ticket: {uid, pos}
    property var places: ({})
    // `dropped`: words put in a text are kept apart from the words around them, and blocks go between the others
    function ticketFor(i, pos, own, dropped) {
        const ticket = ++ticketSeq;
        places[ticket] = { uid: i >= 0 && i < blocks.count ? blocks.get(i).uid : -1, pos: pos, own: own === true, dropped: dropped === true };
        return ticket;
    }
    // Another note: what was asked for the one before goes nowhere
    function forgetInserts() {
        places = ({});
        linkField.visible = false;
        picker.visible = false;
        atMenu.visible = false;
    }
    function indexOfUid(uid) {
        for (let i = 0; i < blocks.count; i++)
            if (blocks.get(i).uid === uid)
                return i;
        return -1;
    }
    function replaceRange(i, a, b, insert) {
        const text = blocks.get(i).text;
        setFields(i, { text: text.slice(0, a) + insert + text.slice(b) });
        changed("struct", i);
        focusBlock(i, a + insert.length);
    }
    // The Markdown the host made for a ticket. A line of words goes where the cursor was; embeds and several lines are
    // blocks of their own. False when the note is no longer the one asked for
    function insertAt(ticket, markdown) {
        const place = places[ticket];
        const lines = String(markdown).split("\n").filter(l => l.trim() !== "");
        if (!place || lines.length === 0 || !loaded)
            return false;
        delete places[ticket];
        embedRev++;
        let i = indexOfUid(place.uid);
        if (i < 0)
            i = blocks.count - 1;
        const b = blocks.get(i), source = sourceKinds.indexOf(b.kind) >= 0 || b.kind === "rule";
        // A card on an empty line is a block like an embed: the cursor goes on below it
        const alone = b.kind === "para" && b.text === "" && cardFor !== null && FiliMarkdown.card(lines[0]) !== "";
        if (lines.length === 1 && !source && !place.own && !alone && FiliMarkdown.embed(lines[0]) === "") {
            const pos = Math.max(0, Math.min(place.pos, b.text.length));
            let words = lines[0];
            if (place.dropped) {
                if (pos > 0 && !/\s/.test(b.text.charAt(pos - 1)))
                    words = " " + words;
                if (pos < b.text.length && !/\s/.test(b.text.charAt(pos)))
                    words += " ";
            }
            replaceRange(i, pos, pos, words);
            return true;
        }
        if (b.kind === "para" && b.text === "") {
            setFields(i, { text: lines.shift() });
        }
        insertBlocks(i + 1, lines.map(l => ({ kind: "para", text: l })));
        let next = i + 1 + lines.length;
        // A line to go on writing: the cursor in an embed would show its source. What is dropped between blocks goes on
        // with the block that follows
        if (next >= blocks.count || !place.dropped && (blocks.get(next).kind !== "para" || blocks.get(next).text !== ""))
            insertBlocks(next, [{ kind: "para" }]);
        changed("struct", next);
        focusBlock(next, 0);
        return true;
    }
    function cursorPoint(i, pos) {
        const it = i >= 0 ? list.itemAtIndex(i) : null;
        if (!it)
            return Qt.point(columnX, 40);
        const r = it.editItem.positionToRectangle(pos);
        return it.editItem.mapToItem(ed, r.x, r.y + r.height + FiliTheme.space1);
    }
    // The web link of the menu of the application: over the selection of the block being edited, else at its end
    function addLink() {
        const i = current >= 0 && current < blocks.count ? current : blocks.count - 1;
        const it = loaded && i >= 0 && sourceKinds.indexOf(blocks.get(i).kind) < 0 ? list.itemAtIndex(i) : null;
        if (!it)
            return false;
        const e = it.editItem, a = e.selectionStart, b = e.selectionEnd;
        const at = e.activeFocus ? e.cursorPosition : e.length;
        openLinkField(i, a === b ? at : a, a === b ? at : b);
        return true;
    }
    // The card of a web link, for the characters a..b of block i
    property var linkAtRange: null
    function openLinkField(i, a, b) {
        pendingFocus = null;
        const chosen = blocks.get(i).text.slice(a, b);
        const own = FiliMarkdown.webAddress(chosen);
        const address = own !== "" ? own : FiliMarkdown.webAddress(FiliMarkdown.clipboardText());
        linkAtRange = { uid: blocks.get(i).uid, a: a, b: b };
        slash.visible = false;
        menuRow = -1;
        const p = cursorPoint(i, a);
        linkField.open(p.x, p.y, own !== "" ? "" : chosen, address);
    }
    FiliLinkField {
        id: linkField
        onAccepted: (title, address) => {
            const t = ed.linkAtRange, i = t ? ed.indexOfUid(t.uid) : -1;
            if (i >= 0)
                ed.replaceRange(i, t.a, t.b, FiliMarkdown.link(title, address));
        }
        onClosed: {
            const t = ed.linkAtRange, i = t ? ed.indexOfUid(t.uid) : -1;
            if (i >= 0)
                ed.focusBlock(i, t.b);
        }
    }
    function openPicker(i, what) {
        pendingFocus = null;
        picker.source = what.id;
        picker.place = ticketFor(i, 0);
        const p = cursorPoint(i, 0);
        picker.open(p.x, p.y, what.label);
    }
    FiliInsertPicker {
        id: picker
        property string source
        property int place: 0
        property int ticket: 0
        onQueried: text => {
            ticket = ++ed.ticketSeq;
            ed.rowsRequested(source, text, ticket);
        }
        onPicked: row => ed.insertAt(place, row.insert)
        onClosed: {
            const at = ed.places[place], i = at ? ed.indexOfUid(at.uid) : -1;
            if (i >= 0)
                ed.focusBlock(i, 0);
        }
    }
    readonly property alias linkCard: linkField
    readonly property alias insertPicker: picker
    readonly property alias completion: atMenu
    readonly property alias slashMenu: slash

    // ---- Embeds ---------------------------------------------------------------------------------------------------
    function embedPath(target) {
        if (resolveFile)
            return resolveFile(target);
        const file = target.startsWith("/") ? target : path.slice(0, path.lastIndexOf("/") + 1) + target;
        return path !== "" && FiliMarkdown.stamp(file) !== "" ? file : "";
    }
    function resizeEmbed(i, width, height) {
        const b = blocks.get(i), p = floatable(i);
        const share = most => Math.max(15, Math.min(most, Math.round(width * 100 / columnWidth)));
        // A float, or a block with a width of its own, is sized by its share of the column
        const o = !p ? {} : p.side !== "" ? { above: FiliMarkdown.floated(b.above, p.side, width > 0 ? share(70) : 40) }
            : p.share > 0 || p.width === "wide" || p.width === "full" ? { above: FiliMarkdown.framed(b.above, "width", width > 0 ? share(100) + "%" : "") }
            : { text: FiliMarkdown.resized(b.text, width, height) };
        if (Object.keys(o).every(k => o[k] === b[k]))
            return;
        setFields(i, o);
        changed("struct", i);
    }
    // A thing of another application: the host opens it; the web and mail, their application
    function followLink(target) {
        if (/^(agenda|conversation):/.test(target))
            openLink(target);
        else
            Qt.openUrlExternally(target);
    }
    function openEmbedded(what, file) {
        if (what.web)
            Qt.openUrlExternally(what.target);
        else if (openEmbed)
            openEmbed(what, file);
        else
            Qt.openUrlExternally("file://" + file.split("/").map(encodeURIComponent).join("/"));
    }

    // ---- Things dropped on the text: files, or what the host takes (dropKeys) ------------------------------------
    // Where a drop at (x, y) of the editor lands: {index, pos, inText}, the block under the pointer and the character of
    // its source there. Above the first block, its start; below the last one, the end of the note. A picture, a card, a
    // table or code has no place inside: what is dropped on them goes after them
    function dropPlace(x, y) {
        if (!loaded || blocks.count === 0)
            return null;
        const p = list.contentItem.mapFromItem(ed, x, y);
        let i = columns.indexAt(p.x, p.y);
        if (i < 0) {
            const first = list.itemAtIndex(0);
            i = first && p.y < first.y ? 0 : blocks.count - 1;
        }
        const b = blocks.get(i), it = list.itemAtIndex(i);
        const words = it && it.editItem && !it.drawn && !it.properties && sourceKinds.indexOf(b.kind) < 0 && b.kind !== "rule";
        if (!words)
            return { index: i, pos: b.text.length, inText: false };
        const q = it.editItem.mapFromItem(ed, x, y);
        return { index: i, pos: Math.max(0, Math.min(it.editItem.positionAt(q.x, q.y), b.text.length)), inText: true };
    }
    // The caret (or, on a block without words, the line under it) where a drop would go
    function showDrop(x, y) {
        const place = dropPlace(x, y);
        const it = place ? list.itemAtIndex(place.index) : null;
        if (!it) {
            dropCaret.visible = false;
            return;
        }
        if (place.inText) {
            const r = it.editItem.positionToRectangle(place.pos);
            const p = it.editItem.mapToItem(ed, r.x, r.y);
            dropCaret.x = Math.round(p.x) - 1;
            dropCaret.y = p.y;
            dropCaret.width = 2;
            dropCaret.height = Math.max(r.height, FiliTheme.size);
        } else {
            const p = it.drawing.mapToItem(ed, 0, it.drawing.height - it.padBottom / 2);
            dropCaret.x = it.colX;
            dropCaret.y = Math.round(p.y) - 1;
            dropCaret.width = it.colW;
            dropCaret.height = 2;
        }
        dropCaret.visible = true;
    }
    // A drop (a DragEvent, or {x, y, keys, hasUrls, urls, accept}): what the host takes, else files and addresses. True
    // when it was taken
    function takeDrop(drop) {
        dropCaret.visible = false;
        const place = dropPlace(drop.x, drop.y);
        if (!place)
            return false;
        const keys = Array.from(drop.keys || []);
        const key = dropKeys.find(k => keys.indexOf(k) >= 0);
        if (key !== undefined) {
            itemDropped(key, drop, ticketFor(place.index, place.pos, !place.inText, true));
            drop.accept(Qt.CopyAction);
            return true;
        }
        if (!drop.hasUrls)
            return false;
        addFiles(drop.urls, place.index, place.inText ? place.pos : -1);
        drop.accept(Qt.CopyAction);
        return true;
    }

    // ---- Files dropped (from Casier or anywhere) ---------------------------------------------------------------
    // A link to each file after block `at`, in a block of its own; with a character position `pos`, a single link that
    // is not an embed goes there, in the text of the block (embeds stay blocks of their own, after it)
    function addFiles(urls, at, pos) {
        if (!loaded)
            return;
        let i = at < 0 || at >= blocks.count ? blocks.count - 1 : at;
        const inText = pos !== undefined && pos >= 0;
        // The host copies the files beside the notes, then answers with their Markdown
        const local = [];
        if (importsFiles)
            for (const url of urls)
                if (String(url).startsWith("file:"))
                    local.push(String(url));
        if (local.length > 0) {
            const b = i >= 0 ? blocks.get(i) : null;
            insertRequested("files", local, ticketFor(i, inText ? pos : b ? b.text.length : 0, !inText, pos !== undefined));
            urls = Array.from(urls).filter(u => !String(u).startsWith("file:"));
        }
        let added = 0;
        for (const url of urls) {
            const address = String(url).replace(/\(/g, "%28").replace(/\)/g, "%29");
            if (!address.startsWith("file:") && !/^https?:/.test(address))
                continue;
            let name = address.replace(/\/+$/, "").split("/").pop();
            try { name = decodeURIComponent(name); } catch (e) {}
            const b = blank("para");
            b.text = "[" + name.replace(/[\[\]]/g, "") + "](" + address + ")";
            blocks.insert(++i, b);
            added++;
        }
        if (added > 0)
            changed("struct", i);
    }

    // ---- A reminder from a dated line --------------------------------------------------------------------------
    // The day and time of block `current` and what is left of its text: null without a day
    function datedLine() {
        if (current < 0 || current >= blocks.count)
            return null;
        const text = blocks.get(current).text;
        const m = text.match(/(\d{4}-\d\d-\d\d)(?:[ T](?:à |at )?(\d{1,2})[:h](\d\d))?/);
        if (!m)
            return null;
        const time = m[2] === undefined ? "09:00" : m[2].padStart(2, "0") + ":" + m[3];
        const title = (text.slice(0, m.index) + text.slice(m.index + m[0].length))
            .replace(/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/g, "$1")
            .replace(/\[@?([^\]]*)\]\([^)]*\)/g, "$1")
            .replace(/[*_`~=]/g, "").replace(/\s+/g, " ").trim();
        return { day: m[1], time: time, title: title };
    }

    // ---- "[[" completion ---------------------------------------------------------------------------------
    function updateLink(i, text, edit) {
        const b = blocks.get(i);
        const m = b && sourceKinds.indexOf(b.kind) < 0 ? text.slice(0, edit.cursorPosition).match(/\[\[([^\[\]|#\n]{0,60})$/) : null;
        if (!m) {
            if (linkMenu.index === i)
                linkMenu.visible = false;
            return;
        }
        const r = edit.cursorRectangle, p = edit.mapToItem(ed, r.x, r.y + r.height);
        linkMenu.index = i;
        linkMenu.pos = edit.cursorPosition;
        linkMenu.query = m[1];
        linkMenu.x = Math.max(8, Math.min(p.x, ed.width - linkMenu.width - 8));
        dropMenu(linkMenu, 320, p.y - r.height, p.y + 4);
        linkMenu.visible = true;
    }
    FiliBlockMenu {
        id: linkMenu
        visible: false
        property int pos: 0
        limit: 8
        all: ed.titles.map(t => ({ id: t.toLowerCase(), label: t, hint: "" }))
        onPicked: item => {
            const i = index;
            visible = false;
            const text = blocks.get(i).text;
            const start = text.slice(0, pos).lastIndexOf("[[") + 2;
            const rest = text.slice(pos);
            const next = text.slice(0, start) + item.label + (rest.startsWith("]]") ? "" : "]]") + rest;
            setFields(i, { text: next });
            changed("struct", i);
            focusBlock(i, start + item.label.length + 2);
        }
    }

    // ---- View --------------------------------------------------------------------------------------------
    DropArea {
        anchors.fill: parent
        // Only files and what the host takes: anything else is left to the text under the pointer
        onEntered: drag => {
            if (!drag.hasUrls && !ed.dropKeys.some(k => Array.from(drag.keys || []).indexOf(k) >= 0)) {
                drag.accepted = false;
                return;
            }
            ed.showDrop(drag.x, drag.y);
        }
        onPositionChanged: drag => ed.showDrop(drag.x, drag.y)
        onExited: dropCaret.visible = false
        onDropped: drop => ed.takeDrop(drop)
    }

    // From the top of the header to the end of the last block
    readonly property real textHeight: list.footerItem ? list.footerItem.y - list.originY : 0
    ListView {
        id: list
        onContentYChanged: if (ed.textSel) Qt.callLater(ed.placeBar)
        anchors.fill: parent
        model: blocks
        clip: true
        // The rows of a column are placed by the list lower than they are drawn
        cacheBuffer: 2000 + columns.tallest
        reuseItems: false
        boundsBehavior: Flickable.StopAtBounds
        // The name of the note, edited in place to rename it
        header: Item {
            width: list.width
            height: ed.showTitle && ed.loaded ? title.height + 40 : ed.inForm ? FiliTheme.space1 : 28
            function edit() {
                title.forceActiveFocus();
                title.selectAll();
            }
            // Over the name of a note without properties, always there: what shows only on hover is not found
            Text {
                x: ed.columnX
                y: 8
                visible: ed.showTitle && ed.loaded && !ed.hasProperties
                text: "+ " + FiliHost.tr("Add property")
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
                color: addArea.containsMouse ? FiliTheme.text : FiliTheme.alpha(FiliTheme.muted, 0.7)
                MouseArea {
                    id: addArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: ed.addProperty()
                }
            }
            TextEdit {
                id: title
                visible: ed.showTitle && ed.loaded
                x: ed.columnX
                y: 28
                width: ed.columnWidth
                color: FiliTheme.text
                font.family: FiliTheme.font
                font.pixelSize: Math.round(ed.bodySize * 2)
                font.weight: FiliTheme.weightAccent
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                selectByMouse: true
                selectionColor: FiliTheme.selectionText
                selectedTextColor: FiliTheme.text
                Component.onCompleted: text = ed.name
                Connections {
                    target: ed
                    function onPathChanged() { title.text = ed.name; }
                }
                function commit() {
                    const name = text.replace(/\n/g, " ").trim();
                    if (name !== "" && name !== ed.name)
                        ed.renameRequested(name);
                    // Refused or cleaned: the name of the file is what shows
                    text = ed.name;
                }
                onActiveFocusChanged: if (activeFocus) { ed.clearSelection(); } else if (ed.loaded) commit()
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Down || e.key === Qt.Key_Tab) {
                        e.accepted = true;
                        commit();
                        ed.focusBlock(0, 0);
                    } else if (e.key === Qt.Key_Escape) {
                        e.accepted = true;
                        text = ed.name;
                        ed.focusBlock(0, 0);
                    }
                }
            }
        }
        footer: Item {
            readonly property real underY: below.height
            width: list.width
            height: below.height + underLoader.height + (mentions.visible ? mentions.height + 32 : 0)
            Item {
                id: below
                width: parent.width
                // A form is filled by the text: what goes under it stays at the bottom while the text is short
                height: !ed.loaded ? 0 : !ed.inForm ? Math.max(80, list.height / 4)
                    : Math.max(FiliTheme.space5, list.height - ed.textHeight - underLoader.height)
                // A click under the last block edits it, or adds a paragraph after a block that is not one
                TapHandler {
                    enabled: ed.loaded
                    onTapped: {
                        const last = blocks.count - 1;
                        if (blocks.get(last).kind !== "para" || blocks.get(last).text !== "" || blocks.get(last).region > 0)
                            ed.addLast();
                        else
                            ed.focusBlock(last, -1);
                    }
                }
            }
            Loader {
                id: underLoader
                anchors.top: below.bottom
                x: ed.columnX
                width: ed.columnWidth
                height: item && ed.loaded ? item.implicitHeight : 0
                sourceComponent: ed.under
            }
            Column {
                id: mentions
                visible: ed.loaded && ed.backlinks.length > 0
                anchors.top: underLoader.bottom
                x: ed.columnX
                width: ed.columnWidth
                spacing: 2
                Rectangle { width: parent.width; height: 1; color: FiliTheme.divider }
                Text {
                    topPadding: FiliTheme.space3
                    bottomPadding: FiliTheme.space1
                    text: FiliHost.tr("Mentioned in")
                    color: FiliTheme.muted
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                    font.weight: FiliTheme.weightAccent
                }
                Repeater {
                    model: mentions.visible ? ed.backlinks : []
                    Rectangle {
                        id: mention
                        required property var modelData
                        width: mentions.width
                        height: 28
                        radius: FiliTheme.radiusControl
                        color: over.hovered ? FiliTheme.hoverFill : "transparent"
                        Text {
                            anchors { fill: parent; leftMargin: FiliTheme.space2; rightMargin: FiliTheme.space2 }
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: mention.modelData.title + (mention.modelData.folder !== "" ? "  ·  " + mention.modelData.folder : "")
                            color: FiliTheme.text
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                        }
                        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: ed.openNote(mention.modelData.path) }
                    }
                }
            }
        }
        delegate: FiliBlockRow {
            editor: ed
            Component.onCompleted: if (ed.pendingFocus && ed.pendingFocus.i === index) Qt.callLater(ed.applyFocus)
        }
        KineticScroll {}

        // Where dragged blocks would land: in the middle of the gap between two blocks. In the content of the list (a
        // child of the ListView itself would not scroll with it, and stand off by the height of the header)
        Rectangle {
            parent: list.contentItem
            visible: ed.dragging && ed.dropAt >= 0
            z: 10
            readonly property var line: ed.dropLine
            x: line ? line.x : ed.columnX
            width: line ? line.w : ed.columnWidth
            height: line ? line.h : 2
            radius: 1
            color: FiliTheme.accentColor
            y: {
                const n = blocks.count, d = ed.dropAt;
                if (d < 0)
                    return 0;
                if (line)
                    return line.y;
                const next = d < n ? list.itemAtIndex(d) : null, prev = d > 0 ? list.itemAtIndex(d - 1) : null;
                const top = next ? next.y + next.padTop : prev ? prev.y + prev.height : 0;
                const bottom = prev ? prev.y + prev.height - prev.padBottom : top - 8;
                return Math.round((top + bottom) / 2) - 1;
            }
        }
    }
    // Where something dragged over the text would be dropped
    Rectangle {
        id: dropCaret
        objectName: "dropCaret"
        visible: false
        z: 10
        radius: 1
        color: FiliTheme.accentColor
    }
    // Image of the blocks being dragged: a slice of the editor grabbed when the drag starts
    Item {
        id: ghost
        property real sourceTop: 0
        property real sourceHeight: 0
        visible: ed.dragging && ed.ghostUrl != ""
        z: 20
        property real sourceLeft: 0
        property real sourceWidth: ed.width
        x: sourceLeft
        y: ed.ghostY
        width: sourceWidth
        height: sourceHeight
        clip: true
        opacity: 0.8
        // The grab has the pixels of the screen (twice the size on a HiDPI screen): drawn at the size of the editor
        Image {
            x: -ghost.sourceLeft
            y: -ghost.sourceTop
            width: ed.width
            height: ed.height
            source: ed.ghostUrl
            cache: false
            smooth: true
        }
    }
    FiliScrollBar {
        flick: list
        anchors.top: list.top
        anchors.bottom: list.bottom
        anchors.right: list.right
    }

    // A drag that starts in one block and reaches another selects whole blocks (as in Notion). The handler sits above the
    // list and only watches (passive grab): the TextEdit under it still gets the press.
    Item {
        anchors.fill: list
        z: 5
        PointHandler {
            id: watcher
            acceptedButtons: Qt.LeftButton
            property int anchor: -1
            function indexAt(p) {
                return columns.indexAt(p.x, list.contentY + p.y);
            }
            onActiveChanged: {
                if (active) {
                    anchor = ed.dragging ? -1 : indexAt(point.position);
                    // A press on a handle drags the selected blocks and Shift+click extends them: neither starts a new
                    // selection. Any other press on the text clears the block selection
                    const it = anchor >= 0 ? list.itemAtIndex(anchor) : null;
                    if (it && it.inGutter(mapToItem(ed, point.position.x, point.position.y)) || (point.modifiers & Qt.ShiftModifier))
                        anchor = -1;
                    else if (ed.blockMode && point.position.x > ed.columnX - 6)
                        ed.clearSelection();
                } else {
                    anchor = -1;
                }
            }
            onPointChanged: reach()
            // The selection goes to the block under the pointer, or to the nearest in sight when it is out of the page
            function reach() {
                if (!active || anchor < 0 || ed.dragging)
                    return;
                const j = indexAt(Qt.point(point.position.x, Math.max(0, Math.min(list.height - 1, point.position.y))));
                if (j >= 0 && (j !== anchor || ed.blockMode))
                    ed.selectBlocks(anchor, j);
            }
        }
        // At the edges, or out of the page, it scrolls as long as the button is held, faster further out
        Timer {
            id: edgeScroll
            readonly property real edge: 24
            readonly property real past: watcher.point.position.y < edge ? watcher.point.position.y - edge : Math.max(0, watcher.point.position.y - list.height + edge)
            interval: 16
            repeat: true
            running: watcher.active && watcher.anchor >= 0 && ed.blockMode && !ed.dragging && past !== 0
            onTriggered: {
                const low = list.originY, high = Math.max(low, low + list.contentHeight - list.height);
                const to = Math.max(low, Math.min(high, list.contentY + Math.sign(past) * Math.min(24, 2 + Math.abs(past) / 4)));
                if (to === list.contentY)
                    return;
                list.contentY = to;
                watcher.reach();
            }
        }
    }

    // ---- Moving blocks by their handle ---------------------------------------------------------------------
    // The image of the dragged blocks follows the mouse, kept where it was grabbed
    property url ghostUrl: ""
    property real ghostY: 0
    property real grabOffset: 0
    function dragStart(i, scenePos) {
        if (!(blockMode && i >= selFrom && i <= selTo))
            selectBlocks(i, i);
        const first = list.itemAtIndex(selFrom), last = list.itemAtIndex(selTo);
        if (first) {
            const top = first.drawing.mapToItem(ed, 0, 0).y;
            const one = first.cell && columns.together(selFrom, selTo);
            const under = !last ? first.drawing.height : first.cell && !one ? columns.tallest : last.drawnY + last.drawing.height - first.drawnY;
            const h = Math.min(under, ed.height / 2);
            ghost.sourceLeft = one ? Math.max(0, first.colX - 46) : 0;
            ghost.sourceWidth = one ? first.colW + 52 : ed.width;
            grabOffset = ed.mapFromItem(null, scenePos.x, scenePos.y).y - top;
            ghostY = top;
            ghostUrl = "";
            ed.grabToImage(r => { ghostUrl = r.url; });
            ghost.sourceTop = top;
            ghost.sourceHeight = h;
        }
        dragging = true;
        dropAt = -1;
    }
    // Where the blocks would go if let go at a point of the content of the list: between two blocks, or, at the right edge of
    // one, beside it (`dropBeside`). `dropLine`: the line that shows it, when it is not the one between two blocks of the page
    property var dropLine: null
    property var dropPlaceAt: null
    property int dropBeside: -1
    function land(x, y) {
        const j = columns.indexAt(x, y), it = j >= 0 ? list.itemAtIndex(j) : null;
        const n = selTo - selFrom + 1;
        dropLine = null;
        dropPlaceAt = columns.outside;
        dropBeside = -1;
        if (!it) {
            dropAt = y < 40 ? 0 : blocks.count;
            return;
        }
        const top = it.drawnY + it.clearance, right = it.colX + it.colW;
        const apart = !it.cell && blocks.get(j).region > 0;
        if (x > right - Math.min(60, it.colW * 0.2) && !apart && columns.canStandBeside(selFrom, n, j)) {
            const r = columns.regions.find(r => j >= r.from && j <= r.to);
            dropLine = { x: right + (it.cell ? 5 : FiliTheme.space2), w: 2,
                y: Math.round(it.cell ? top - it.cell.rel - it.cell.shift : top + it.padTop), h: Math.round(r ? r.height : it.natural - it.padTop) };
            dropBeside = j;
            dropAt = j + 1;
            return;
        }
        const after = y > top + it.natural / 2;
        dropPlaceAt = columns.place(j);
        dropAt = after ? j + 1 : j;
        if (it.cell)
            dropLine = { x: it.colX, w: it.colW, y: Math.round(after ? top + it.natural : top) - 1, h: 2 };
    }
    function dragMove(scenePos) {
        ghostY = ed.mapFromItem(null, scenePos.x, scenePos.y).y - grabOffset;
        const p = list.mapFromItem(null, scenePos.x, scenePos.y);
        land(p.x, p.y + list.contentY);
        // Near the edges the list scrolls
        if (p.y < 30)
            list.contentY = Math.max(list.originY, list.contentY - 12);
        else if (p.y > list.height - 30)
            list.contentY = Math.min(list.contentHeight - list.height + list.originY, list.contentY + 12);
    }
    function dragEnd() {
        ghostUrl = "";
        if (dropBeside >= 0)
            columns.moveBeside(selFrom, selTo - selFrom + 1, dropBeside);
        else if (dropAt >= 0)
            moveBlocks(selFrom, selTo - selFrom + 1, dropAt, dropPlaceAt);
        dropLine = null;
        dropBeside = -1;
        dragging = false;
        dropAt = -1;
    }
}
