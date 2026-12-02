import QtQuick

// A conversation, a chat or a thread as ONE text (the "Text" view): the selection runs over as many messages as one wants
// (drag, Shift+click, Ctrl+A, Ctrl+C), Ctrl + drag takes a block (the times, the names). The window gives the entries, the
// view draws them: a time, a name and the text of each message, a line for each new day.
//
//     FiliTranscript {
//         entries: [{ day: "Tuesday 2 December" }, { who: "Anna", time: "10:32", text: "Hello" }, ...]
//         more: hasOlder        // the window has older messages to load: the button asks for them (`loadEarlier`)
//         onLoadEarlier: loadOlder()
//     }
//
// Only the last `limit` entries are laid out (a long history is a heavy text); "Load earlier messages" first shows more of
// the entries it has, then asks the window. A selection is kept while messages come in: the text changes when it ends.
Item {
    id: t

    // [{ day }] a line for a new day, or [{ who, time, text }] a message ("who" and "time" may be empty)
    property var entries: []
    property int limit: 500
    // The window has older messages that are not in `entries`
    property bool more: false
    property bool showTimes: true
    property bool showWho: true
    // Stays at the end while messages come in, as long as the view was at the end
    property bool follow: true
    // The selection, plain text, one line per paragraph
    readonly property string selectedText: block.active ? block.text : edit.selectedText.split(String.fromCharCode(0x2029)).join("\n")
    readonly property bool hasSelection: selectedText !== ""
    readonly property bool hasEarlier: more || entries.length > limit
    signal loadEarlier()

    // Copies the block, else the selection (false: nothing selected)
    function copy() {
        if (block.copy())
            return true;
        if (edit.selectedText === "")
            return false;
        edit.copy();
        return true;
    }
    function selectAll() { block.clear(); edit.selectAll(); }
    function clearSelection() { block.clear(); edit.deselect(); }
    function toEnd() { flick.contentY = Math.max(0, flick.contentHeight - flick.height); }
    // The HTML of the entries shown (also for the tests)
    function build() {
        const hex = c => "#" + [c.r, c.g, c.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("");
        const soft = hex(FiliTheme.muted);
        const esc = s => String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const from = Math.max(0, entries.length - limit);
        const out = [];
        for (let i = from; i < entries.length; i++) {
            const e = entries[i];
            if (e.day !== undefined && e.day !== "") {
                out.push("<p style=\"margin:12px 0 6px 0\"><b><span style=\"color:" + soft + "\">" + esc(e.day) + "</span></b></p>");
                continue;
            }
            let head = "";
            if (showTimes && e.time)
                head += "<span style=\"color:" + soft + "\">" + esc(e.time) + "</span>  ";
            if (showWho && e.who)
                head += "<b>" + esc(e.who) + "</b>  ";
            out.push("<p style=\"margin:0 0 5px 0; white-space:pre-wrap\">" + head + esc(e.text) + "</p>");
        }
        return out.join("");
    }

    // ---- Keeping the view still while the text is rebuilt ------------------------------------------------------------
    property bool pending: false
    property var keep: null
    // The next rebuild keeps what is on screen where it is (the older messages come in above)
    function keepPlace() { keep = { height: flick.contentHeight, y: flick.contentY }; }
    function apply() {
        pending = false;
        const atEnd = flick.contentHeight - flick.height - flick.contentY < 4;
        const first = edit.text === "";
        const k = keep;
        keep = null;
        edit.text = build();
        Qt.callLater(() => {
            if (k)
                flick.contentY = Math.max(0, k.y + flick.contentHeight - k.height);
            else if (first || (t.follow && atEnd))
                t.toEnd();
        });
    }
    Timer {
        id: rebuild
        interval: 80
        onTriggered: {
            // A selection is not thrown away by a message coming in: the text changes when it ends
            if (t.hasSelection)
                t.pending = true;
            else
                t.apply();
        }
    }
    onEntriesChanged: rebuild.restart()
    onLimitChanged: rebuild.restart()
    onShowTimesChanged: rebuild.restart()
    onShowWhoChanged: rebuild.restart()
    onHasSelectionChanged: if (!hasSelection && pending) apply()
    Connections {
        target: FiliTheme
        function onMutedChanged() { rebuild.restart(); }
    }
    Component.onCompleted: apply()

    Flickable {
        id: flick
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: earlier.height + edit.height + 2 * FiliTheme.space3
        boundsBehavior: Flickable.StopAtBounds
        KineticScroll {}

        // Older messages
        Item {
            id: earlier
            width: flick.width
            height: t.hasEarlier ? 40 : 0
            visible: t.hasEarlier
            FiliButton {
                anchors.centerIn: parent
                label: FiliHost.tr("Load earlier messages")
                onClicked: {
                    t.keepPlace();
                    if (t.entries.length > t.limit)
                        t.limit += 500;
                    else
                        t.loadEarlier();
                }
            }
        }
        TextEdit {
            id: edit
            x: FiliTheme.margin
            y: earlier.height + FiliTheme.space3
            width: flick.width - 2 * FiliTheme.margin - 10
            readOnly: true
            selectByMouse: true
            persistentSelection: true
            textFormat: TextEdit.RichText
            wrapMode: TextEdit.Wrap
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.size
            color: FiliTheme.text
            selectionColor: FiliTheme.selectionText
            selectedTextColor: FiliTheme.text
            onLinkActivated: link => Qt.openUrlExternally(link)
        }
    }
    // Ctrl + drag: a block (the times, the names, a column of figures)
    FiliBlockSelect { id: block; target: edit; flick: flick }
    FiliScrollBar {
        flick: flick
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
    }
    Accessible.role: Accessible.StaticText
    Accessible.name: FiliHost.tr("Messages as text")
}
