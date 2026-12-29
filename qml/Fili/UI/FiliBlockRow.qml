// One block of a note. The block being edited shows its Markdown with the formatting applied as you type and the marks
// greyed (FiliMarkdown.highlight, one character of rich text per character of source); the others show it clean (FiliMarkdown.html). Left of the block, while the mouse is over it, a "+" adds a block below and the handle drags the block
// (or the selected blocks) elsewhere; a click on the handle selects the block. Every change goes through the editor
// (BlockEditor.qml), which keeps the blocks, the undo history and the file.
import QtQuick
// FiliMarkdown is a Rust type: seen through the module, not as a file beside this one
import Fili.UI

Item {
    id: row
    required property int index
    required property var model
    property var editor
    readonly property alias editItem: edit
    // The handle, for a test or a script (a click on it selects the block, Shift extends the selection)
    readonly property alias handleItem: handle
    // What is drawn of the block: outside the delegate while it floats
    readonly property alias drawing: holder

    readonly property string kind: model.kind
    readonly property bool mono: kind === "code" || kind === "table" || kind === "front"
    readonly property bool properties: kind === "front"
    readonly property bool gridded: kind === "table" && gridLoader.item !== null && gridLoader.item.valid
    readonly property bool listy: kind === "bullet" || kind === "number" || kind === "todo"
    readonly property bool boxed: kind === "code" || kind === "callout" || kind === "front"
    readonly property bool selected: editor.blockMode && index >= editor.selFrom && index <= editor.selTo
    // Kept while its context menu has the keyboard: the source and the selection stay under the menu
    readonly property bool editing: edit.activeFocus || editor.menuRow === index
    readonly property int markerWidth: listy ? 26 : kind === "quote" ? 18 : 0
    // Lists and quotes sit inside the column, their marker before the text
    readonly property int indentPx: (listy ? model.depth * 26 : 0) + markerWidth
    // At the top of a column a heading keeps level with the blocks beside it
    readonly property int padTop: kind === "heading" ? (cell && cell.first ? 3 : model.level <= 2 ? 20 : 12) : boxed ? 8 : 3
    readonly property int padBottom: boxed ? 8 : 3
    readonly property int fontSize: {
        if (kind !== "heading")
            return mono ? editor.bodySize - 1 : editor.bodySize;
        return Math.round(editor.bodySize * [1.75, 1.45, 1.2, 1.08, 1.0, 1.0][model.level - 1]);
    }
    readonly property color textColor: kind === "todo" && model.checked ? FiliTheme.muted : FiliTheme.text
    // Middle of the first line, where the marker and the handle sit
    readonly property real firstLine: clearance + padTop + (boxed ? box.inner : 0) + metrics.height / 2

    // A media or a card under `<!-- fili: float=right -->`: the following blocks run beside it
    readonly property var placed: kind === "para" && String(model.text).startsWith("<!-- fili:") ? JSON.parse(FiliMarkdown.placed(model.text)) : null
    readonly property string line: placed ? placed.body : model.text
    // Beside other blocks, in a column (FiliColumns): its column, how far from its place in the list it is drawn, and the
    // height it takes there
    readonly property var cell: editor.columns.cells[model.uid] || null
    readonly property real colX: cell ? cell.x : editor.columnX
    readonly property real colW: cell ? cell.w : editor.columnWidth
    readonly property real shift: cell ? cell.shift : 0
    readonly property real drawnY: y + shift
    readonly property real natural: Math.ceil(padTop + body.height + padBottom)
    onNaturalChanged: if (model.region > 0) Qt.callLater(editor.columns.arrange)
    readonly property bool sided: placed !== null && placed.side !== "" && !cell
    readonly property string side: sided && drawn ? placed.side : ""
    readonly property bool floating: side !== "" && !cell
    readonly property int floatWidth: floating ? Math.round(editor.columnWidth * Math.max(15, Math.min(70, placed.width || 40)) / 100) : 0
    // On the left, room for the handle of the blocks beside it
    readonly property int floatGap: side === "left" ? 52 : 20
    // Where the list put the row, followed once the layout settles: the height below depends on it, and the list moves
    // the row when its height changes (a block above the view grows upwards), which read directly is a binding loop
    property real laidY: 0
    Binding on laidY {
        value: row.y
        delayed: true
    }
    // The floats of the blocks above that reach this one
    readonly property var around: editor.floatsAt(index, laidY)
    readonly property int insetLeft: floating || cell ? 0 : around.left
    readonly property int insetRight: floating || cell ? 0 : around.right
    // A float starts under the one before it, and so do columns
    readonly property real clearance: floating || cell && cell.rel === 0 && cell.first && model.col === 0 ? Math.max(0, around.bottom - laidY) : 0
    readonly property real floatBottom: laidY + clearance + padTop + body.height + FiliTheme.space2
    readonly property bool isLast: index === editor.model.count - 1
    // Painted in the content of the list while it floats: a delegate of no height is not painted once scrolled past.
    // Not moved while edited, which would take the focus away
    property bool lifted: false
    Binding on lifted {
        when: !row.editing
        value: row.sided || row.cell !== null
        restoreMode: Binding.RestoreNone
    }
    onFloatingChanged: editor.setFloat(row, floating)

    // A paragraph that is only an embed is drawn as what it embeds while it is not edited
    readonly property var embed: {
        if (kind !== "para" || String(line).indexOf("![") !== 0 || editing)
            return null;
        const e = FiliMarkdown.embed(line);
        return e === "" ? null : JSON.parse(e);
    }
    // A line that is only a link to a person, an event or a conversation: a card, once the host knows what it is
    readonly property var link: {
        if (kind !== "para" || editing || !editor.cardFor || String(line).trim().charAt(0) !== "[")
            return null;
        const c = FiliMarkdown.card(line);
        return c === "" ? null : JSON.parse(c);
    }
    readonly property var card: link && editor.embedRev >= 0 ? editor.cardFor(link.target) : null
    // Drawn as something else than its text
    readonly property bool drawn: embed !== null || card !== null

    // A change made by the editor (merge, conversion, undo) reaches the TextEdit; its own typing is already there
    readonly property string source: model.text
    onSourceChanged: if (edit.ready && plain() !== source) render()
    onMonoChanged: if (edit.ready) render()
    // Another theme, or a style that changed
    readonly property string look: editor.look
    onLookChanged: if (edit.ready && !mono && source.includes("<!--fili:")) render()
    readonly property bool hiddenReady: editor.hiddenReady
    onHiddenReadyChanged: if (edit.ready && !mono && source.includes("<!--")) render()
    // The text of the TextEdit as Markdown source (the rich text holds the same characters)
    function plain() {
        if (mono)
            return edit.text;
        return edit.getText(0, edit.length).replace(/\u2028/g, "\n").replace(/\u00a0/g, " ").replace(/\ufffc/g, "");
    }
    // The comments of the colours and the styles are in the text without being seen: the cursor never stops inside one
    // (`heading`: -1 or 1 while a key moves it by words, 0 otherwise: it stays before the comment)
    property int heading: 0
    function hidden() {
        const t = mono ? "" : plain();
        return t.includes("<!--") ? JSON.parse(FiliMarkdown.hidden(t)) : [];
    }
    function outside(pos) {
        const r = hidden().find(r => r[0] < pos && pos < r[1]);
        return !r ? pos : heading > 0 ? r[1] : r[0];
    }
    // The other side of the comment that ends (`back`) or starts at the cursor, or -1
    function across(back) {
        const p = edit.cursorPosition;
        const r = hidden().find(r => r[back ? 1 : 0] === p);
        return !r ? -1 : r[back ? 0 : 1];
    }
    // Puts the source back in the TextEdit, formatted, keeping the cursor and the selection
    function render() {
        const a = edit.selectionStart, b = edit.selectionEnd, p = edit.cursorPosition;
        edit.updating = true;
        edit.text = mono ? source : FiliMarkdown.highlight(source, FiliTheme.accentColor.toString(), FiliTheme.muted.toString(), editor.look, fontSize);
        edit.rendered = source;
        // A selection keeps the end the cursor was on
        if (a !== b)
            edit.select(Math.min(p === a ? b : a, edit.length), Math.min(p === a ? a : b, edit.length));
        else
            edit.cursorPosition = Math.min(p, edit.length);
        edit.updating = false;
        editor.selectionMoved(index, edit);
    }

    width: ListView.view ? ListView.view.width : 0
    // A float takes no height, but for the last block: what is beside it starts at its top
    height: {
        const natural = padTop + body.height + padBottom;
        if (cell)
            return Math.ceil(clearance + cell.slot);
        if (floating)
            return Math.ceil(isLast ? clearance + natural : Math.max(1, clearance));
        return Math.ceil(isLast ? Math.max(natural, around.bottom - laidY) : natural);
    }
    // Blocks being dragged stay in place, faded, while their image follows the mouse
    opacity: editor.dragging && editor.ghostUrl != "" && selected ? 0.35 : 1

    FontMetrics {
        id: metrics
        font.family: row.mono ? FiliTheme.mono : FiliTheme.font
        font.pixelSize: row.fontSize
        font.weight: row.kind === "heading" ? FiliTheme.weightAccent : Font.Normal
    }

    HoverHandler { id: hover; enabled: !row.cell }

    Item {
        id: holder
        parent: row.lifted && row.ListView.view ? row.ListView.view.contentItem : row
        z: row.lifted ? 2 : 0
        y: row.shift + (row.lifted ? row.y : 0)
        width: row.width
        height: row.floating || row.cell ? row.clearance + row.padTop + body.height + row.padBottom : row.height
        opacity: row.lifted ? row.opacity : 1

        // Over its column only: the row in the list is as wide as the page
        Item {
            visible: row.cell !== null
            x: row.colX - 46
            y: row.clearance
            width: row.colW + 46
            height: row.natural
            HoverHandler { id: overCell }
        }
        // A column without anything would not be seen
        Text {
            visible: row.cell !== null && row.cell.alone && row.kind === "para" && row.model.text === "" && !row.editing
            x: row.colX
            y: row.firstLine - height / 2
            width: row.colW
            text: FiliHost.tr("Empty column")
            elide: Text.ElideRight
            color: FiliTheme.alpha(FiliTheme.muted, 0.7)
            font.family: FiliTheme.font
            font.pixelSize: row.fontSize
        }

        // Selected (block selection): one shape over the selected blocks, rounded only at its top and its bottom
        Rectangle {
            readonly property bool first: row.index === row.editor.selFrom || row.cell !== null && row.cell.first
            readonly property bool last: row.index === row.editor.selTo || row.cell !== null && row.cell.last
            readonly property real r: FiliTheme.radiusControl
            x: row.floating ? body.x - 6 : row.colX + row.insetLeft - 6
            y: row.floating ? body.y - 3 : first ? row.clearance + row.padTop - 3 : 0
            width: row.floating ? body.width + 12 : row.colW - row.insetLeft - row.insetRight + 12
            height: row.floating ? body.height + 6 : (last ? row.clearance + row.padTop + body.height + 3 : holder.height) - y
            topLeftRadius: first ? r : 0
            topRightRadius: first ? r : 0
            bottomLeftRadius: last ? r : 0
            bottomRightRadius: last ? r : 0
            color: FiliTheme.selection
            visible: row.selected
        }

        // ---- Gutter: + and the handle --------------------------------------------------------------------------
        Row {
            id: gutter
            // Right of a float on the right: left of it is the text
            x: row.side === "right" ? body.x + body.width + 6 : row.colX + row.insetLeft + row.indentPx - row.markerWidth - width - 6
            y: row.firstLine - height / 2
            spacing: 0
            visible: !row.properties
            opacity: ((hover.hovered || overCell.hovered || overBody.hovered || overGutter.hovered) && !row.editor.dragging) || drag.active ? 1 : 0
            HoverHandler { id: overGutter; margin: 8 }
            Text {
                width: 22
                height: 24
                text: "+"
                color: plus.containsMouse ? FiliTheme.text : FiliTheme.muted
                font.family: FiliTheme.font
                font.pixelSize: 20
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                MouseArea {
                    id: plus
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: row.editor.addBelow(row.index)
                }
            }
            Rectangle {
                id: handle
                width: 18
                height: 24
                radius: FiliTheme.radiusMark
                color: handleHover.hovered || drag.active ? FiliTheme.hoverFill : "transparent"
                Grid {
                    anchors.centerIn: parent
                    columns: 2
                    spacing: 3
                    Repeater {
                        model: 6
                        Rectangle {
                            width: 3
                            height: 3
                            radius: 1.5
                            color: handleHover.hovered || drag.active ? FiliTheme.text : FiliTheme.muted
                        }
                    }
                }
                HoverHandler {
                    id: handleHover
                    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                }
                TapHandler {
                    acceptedModifiers: Qt.NoModifier
                    onTapped: row.editor.selectBlocks(row.index, row.index)
                }
                // Shift: from the block being edited (or the first one selected) to this one
                TapHandler {
                    acceptedModifiers: Qt.ShiftModifier
                    onTapped: row.editor.extendSelection(row.index)
                }
                DragHandler {
                    id: drag
                    target: null
                    dragThreshold: 4
                    onActiveChanged: active ? row.editor.dragStart(row.index, centroid.scenePosition) : row.editor.dragEnd()
                    onCentroidChanged: if (active) row.editor.dragMove(centroid.scenePosition)
                }
            }
        }

        // ---- Body ----------------------------------------------------------------------------------------------
        Item {
            id: body
            x: row.floating ? row.colX + (row.side === "right" ? row.colW - row.floatWidth : 0)
                : row.colX + row.insetLeft + row.indentPx
            y: row.clearance + row.padTop
            width: row.floating ? row.floatWidth : row.colW - row.insetLeft - row.insetRight - row.indentPx
            height: row.kind === "rule" ? 21 : box.height
            HoverHandler { id: overBody; enabled: row.floating }

            // Divider
            Rectangle {
                visible: row.kind === "rule"
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: FiliTheme.border
            }
            TapHandler {
                enabled: row.kind === "rule"
                acceptedModifiers: Qt.NoModifier
                onTapped: row.editor.selectBlocks(row.index, row.index)
            }
            TapHandler {
                enabled: row.kind === "rule"
                acceptedModifiers: Qt.ShiftModifier
                onTapped: row.editor.extendSelection(row.index)
            }

            // Code, callout, properties: a box around the text
            Rectangle {
                id: box
                visible: row.kind !== "rule"
                readonly property int inner: row.boxed ? FiliTheme.space2 + (row.kind === "code" ? 0 : 0) : 0
                width: parent.width
                height: row.kind === "rule" ? 0 : column.height + 2 * inner
                radius: FiliTheme.radiusControl
                color: !row.boxed ? "transparent" : row.kind === "callout" ? FiliTheme.alpha(FiliTheme.accentColor, 0.08) : FiliTheme.surface
                border.color: row.boxed ? FiliTheme.divider : "transparent"
                border.width: row.boxed ? 1 : 0

                Column {
                    id: column
                    x: box.inner
                    y: box.inner
                    width: box.width - 2 * box.inner
                    spacing: FiliTheme.space1

                    // Header of a callout (type and title), of the properties, the language of a code block
                    Row {
                        visible: row.kind === "callout" || row.kind === "front" || row.kind === "code" && row.model.lang !== ""
                        spacing: FiliTheme.space2
                        width: parent.width
                        Text {
                            id: label
                            text: row.kind === "front" ? FiliHost.tr("Properties") : row.kind === "code" ? row.model.lang
                                : row.model.lang.charAt(0).toUpperCase() + row.model.lang.slice(1)
                            color: row.kind === "callout" ? FiliTheme.accentColor : FiliTheme.muted
                            font.family: row.kind === "code" ? FiliTheme.mono : FiliTheme.font
                            font.pixelSize: FiliTheme.sizeSmall
                            font.weight: row.kind === "callout" ? FiliTheme.weightAccent : Font.Normal
                        }
                        TextEdit {
                            id: title
                            visible: row.kind === "callout"
                            width: parent.width - label.width - FiliTheme.space2
                            text: row.model.title
                            color: FiliTheme.text
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.sizeSmall
                            font.weight: FiliTheme.weightAccent
                            wrapMode: TextEdit.Wrap
                            selectByMouse: true
                            onTextChanged: if (text !== row.model.title) row.editor.setTitle(row.index, text)
                            Keys.onReturnPressed: row.focusAt(0)
                        }
                    }

                    Loader {
                        id: fields
                        width: parent.width
                        active: row.properties
                        visible: active
                        sourceComponent: FiliBlockProperties {
                            width: fields.width
                            source: row.model.text
                            editor: row.editor
                            blockIndex: row.index
                        }
                    }

                    // A table as a grid of cells (a text that only looks like one stays source)
                    Loader {
                        id: gridLoader
                        width: parent.width
                        active: row.kind === "table"
                        visible: row.gridded
                        sourceComponent: FiliBlockTable {
                            width: gridLoader.width
                            source: row.model.text
                            editor: row.editor
                            blockIndex: row.index
                        }
                    }

                    Item {
                        id: textBox
                        visible: !row.properties && !row.gridded
                        width: parent.width
                        height: Math.max(metrics.height, row.editing || row.mono ? edit.contentHeight : row.embed ? embedLoader.height : row.card ? cardLoader.height : preview.contentHeight)

                        // Marker of a list item: dot, number, checkbox
                        Item {
                            visible: row.listy
                            x: -row.markerWidth
                            width: row.markerWidth
                            height: metrics.height
                            Rectangle {
                                visible: row.kind === "bullet"
                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                radius: 3
                                color: row.model.depth % 2 === 0 ? FiliTheme.text : "transparent"
                                border.color: FiliTheme.text
                                border.width: 1
                            }
                            Text {
                                visible: row.kind === "number"
                                anchors.right: parent.right
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.editor.displayNumber(row.index, row.model.number, row.model.depth) + (row.model.marker === ")" ? ")" : ".")
                                color: FiliTheme.text
                                font.family: FiliTheme.font
                                font.pixelSize: row.fontSize
                                font.features: { "tnum": 1 }
                            }
                            Rectangle {
                                visible: row.kind === "todo"
                                anchors.centerIn: parent
                                width: 15
                                height: 15
                                radius: FiliTheme.radiusMark
                                color: row.model.checked ? FiliTheme.accentColor : "transparent"
                                border.color: row.model.checked ? FiliTheme.accentColor : FiliTheme.muted
                                border.width: 1.5
                                Text {
                                    anchors.centerIn: parent
                                    visible: row.model.checked
                                    text: "✓"
                                    color: FiliTheme.background
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                                TapHandler {
                                    onTapped: row.editor.setChecked(row.index, !row.model.checked)
                                }
                            }
                        }
                        // Bar of a quote
                        Rectangle {
                            visible: row.kind === "quote"
                            x: -row.markerWidth + 4
                            width: 3
                            height: parent.height
                            radius: 1.5
                            color: FiliTheme.border
                        }

                        TextEdit {
                            id: edit
                            width: parent.width
                            visible: row.editing || row.mono && !row.properties
                            color: row.textColor
                            font.family: row.mono ? FiliTheme.mono : FiliTheme.font
                            font.pixelSize: row.fontSize
                            font.weight: row.kind === "heading" ? FiliTheme.weightAccent : Font.Normal
                            wrapMode: row.mono ? TextEdit.WrapAnywhere : TextEdit.Wrap
                            textFormat: row.mono ? TextEdit.PlainText : TextEdit.RichText
                            selectByMouse: true
                            selectionColor: row.editor.blockMode ? "transparent" : FiliTheme.selectionText
                            selectedTextColor: row.textColor
                            persistentSelection: row.editor.menuRow === row.index
                            tabStopDistance: metrics.averageCharacterWidth * 4
                            property bool ready: false
                            property bool updating: false
                            // The source as drawn: Qt also reports a change of text for a drawing of its own
                            property string rendered: ""
                            onTextChanged: {
                                if (!ready || updating)
                                    return;
                                const t = row.plain();
                                if (t !== row.model.text)
                                    row.editor.typed(row.index, t, edit);
                                // The formatting follows the typing (not in the middle of a composed character)
                                if (!row.mono && preeditText === "" && t !== rendered)
                                    Qt.callLater(row.reformat);
                            }
                            onPreeditTextChanged: if (preeditText === "" && !row.mono) Qt.callLater(row.reformat)
                            onActiveFocusChanged: {
                                if (activeFocus) {
                                    row.editor.current = row.index;
                                    row.editor.anchorBlock = row.index;
                                    row.editor.clearSelection();
                                }
                                row.editor.selectionMoved(row.index, edit);
                            }
                            // Not while drawing, which drops the selection and puts it back
                            onSelectionStartChanged: if (!updating) row.editor.selectionMoved(row.index, edit)
                            onSelectionEndChanged: if (!updating) row.editor.selectionMoved(row.index, edit)
                            onCursorPositionChanged: {
                                if (updating || row.mono)
                                    return;
                                const to = row.outside(cursorPosition);
                                if (to === cursorPosition)
                                    return;
                                if (selectionStart === selectionEnd)
                                    cursorPosition = to;
                                else
                                    moveCursorSelection(to, TextEdit.SelectCharacters);
                            }
                            onCursorRectangleChanged: if (activeFocus) row.editor.ensureVisible(row, cursorRectangle)
                            Keys.onPressed: e => { if (row.editor.key(row.index, e, edit)) e.accepted = true; }
                            Component.onCompleted: { row.render(); ready = true; }

                            // The hint of an empty block being edited
                            Text {
                                visible: row.editing && edit.length === 0 && !edit.preeditText
                                text: row.kind === "para" ? FiliHost.tr("Type / for blocks") : row.kind === "heading" ? FiliHost.tr("Heading") : ""
                                color: FiliTheme.alpha(FiliTheme.muted, 0.7)
                                font: edit.font
                            }
                        }
                        Text {
                            id: preview
                            width: parent.width
                            visible: !row.editing && !row.mono && !row.drawn
                            text: row.mono || row.drawn ? "" : FiliMarkdown.html(row.line, FiliTheme.accentColor.toString(), row.editor.linkDays, row.editor.look, row.fontSize)
                            textFormat: Text.RichText
                            wrapMode: Text.Wrap
                            color: row.textColor
                            linkColor: FiliTheme.accentColor
                            font.family: FiliTheme.font
                            font.pixelSize: row.fontSize
                            font.weight: row.kind === "heading" ? FiliTheme.weightAccent : Font.Normal
                            font.strikeout: row.kind === "todo" && row.model.checked
                        }
                        Loader {
                            id: embedLoader
                            width: parent.width
                            // Over the press that edits: a click on the card or the picture opens it, one beside it edits
                            z: 2
                            active: row.embed !== null
                            visible: active
                            height: item ? item.implicitHeight : 0
                            sourceComponent: FiliEmbed {
                                width: embedLoader.width
                                // A float gives its width
                                what: !row.embed ? ({ kind: "file", name: "", target: "", width: 0, height: 0, page: 0, web: false })
                                    : row.floating ? Object.assign({}, row.embed, { width: row.floatWidth, height: 0 }) : row.embed
                                path: row.editor.embedRev >= 0 && !what.web ? row.editor.embedPath(what.target) : ""
                                preview: row.editor.previewFor && path !== "" && row.editor.embedRev >= 0 && (what.kind === "pdf" || what.kind === "video")
                                    ? row.editor.previewFor(what, path) : ""
                                player: row.editor.player
                                onOpened: row.editor.openEmbedded(what, path)
                                onResized: (w, h) => row.editor.resizeEmbed(row.index, w, h)
                            }
                        }
                        Loader {
                            id: cardLoader
                            width: parent.width
                            z: 2
                            active: row.card !== null
                            visible: active
                            height: item ? item.implicitHeight : 0
                            sourceComponent: FiliLinkCard {
                                width: cardLoader.width
                                what: row.card || ({})
                                onOpened: row.editor.followLink(row.link.target)
                            }
                        }
                        // A press on the rich text starts editing at that place; the drag that follows selects
                        MouseArea {
                            anchors.fill: parent
                            enabled: !row.mono
                            z: row.editing ? -1 : 1
                            cursorShape: Qt.IBeamCursor
                            property int from: 0
                            onPressed: mouse => {
                                // A click on a link of the rich text opens it: the web, mail and a message in their application, a link to a
                                // note ([[name]], or a relative one) through the editor
                                const link = row.editing ? "" : preview.linkAt(mouse.x, mouse.y);
                                if (/^(agenda|conversation|https?|mailto|tel|message):/.test(link)) {
                                    row.editor.followLink(link);
                                    return;
                                }
                                // A day, a person (the application opens them), a file of the computer
                                if (link.startsWith("date:")) {
                                    row.editor.dayClicked(link.slice(5));
                                    return;
                                }
                                if (link.startsWith("person:")) {
                                    row.editor.personClicked(link.slice(7));
                                    return;
                                }
                                if (link.startsWith("localfile:")) {
                                    Qt.openUrlExternally("file:" + link.slice(10));
                                    return;
                                }
                                if (link !== "" && !/^[a-z][a-z0-9+.-]*:/i.test(link)) {
                                    let target = link;
                                    try { target = decodeURIComponent(link); } catch (e) {}
                                    row.editor.openLink(target);
                                    return;
                                }
                                // Shift+click on another block: whole blocks, from the one being edited to this one (in the block being
                                // edited, Shift+click is the TextEdit's own and extends the text selection)
                                if ((mouse.modifiers & Qt.ShiftModifier) && row.editor.extendSelection(row.index))
                                    return;
                                row.editor.clearSelection();
                                edit.forceActiveFocus();
                                from = row.drawn ? edit.length : row.outside(edit.positionAt(mouse.x, mouse.y));
                                edit.cursorPosition = from;
                            }
                            onPositionChanged: mouse => { if (pressed) edit.select(from, edit.positionAt(mouse.x, mouse.y)); }
                        }
                    }
                }
            }
        }

        // Right click anywhere on the block, its handle included: the context menu (the other buttons go through)
        MouseArea {
            visible: !row.properties
            x: row.floating ? body.x : gutter.x
            y: row.floating ? body.y : 0
            // A grid has its own right click on its cells
            width: row.floating ? body.width : row.gridded ? row.colX + row.insetLeft - x : row.colX + row.colW - row.insetRight - x
            height: row.floating ? body.height : parent.height
            z: 5
            acceptedButtons: Qt.RightButton
            onClicked: mouse => row.editor.openContextMenu(row.index, mapToItem(null, mouse.x, mouse.y))
        }
    }

    // ---- Used by the editor --------------------------------------------------------------------------------
    // Edit at a character position (-1: the end); a divider has no text: it is selected instead
    function editName(i) {
        if (fields.item)
            fields.item.editName(i);
    }
    function focusAt(pos) {
        // The properties have their own fields: the keys that arrive here go on to the text
        if (properties) {
            if (editor.model.count > index + 1)
                editor.focusBlock(index + 1, 0);
            return;
        }
        if (kind === "rule") {
            editor.selectBlocks(index, index);
            return;
        }
        if (gridded) {
            if (pos < 0)
                gridLoader.item.focusLast();
            else
                gridLoader.item.focusFirst();
            return;
        }
        edit.forceActiveFocus();
        edit.cursorPosition = pos < 0 ? edit.length : Math.min(pos, edit.length);
    }
    // Edit at the horizontal place `x` (editor coordinates), on the first or the last line
    function focusAtX(x, last) {
        if (properties) {
            focusAt(0);
            return;
        }
        if (kind === "rule") {
            editor.selectBlocks(index, index);
            return;
        }
        if (gridded) {
            if (last)
                gridLoader.item.focusLast();
            else
                gridLoader.item.focusFirst();
            return;
        }
        edit.forceActiveFocus();
        const p = edit.mapFromItem(editor, x, 0);
        edit.cursorPosition = edit.positionAt(p.x, last ? edit.contentHeight - 2 : 1);
    }
    // The point `p` (editor coordinates) is on the + or the handle
    function inGutter(p) {
        if (properties)
            return false;
        const q = gutter.mapFromItem(editor, p.x, p.y);
        return q.x >= -8 && q.y >= -8 && q.x <= gutter.width + 8 && q.y <= gutter.height + 8;
    }
    // Where a menu goes under the block, in the coordinates of `target`
    function foot(target) {
        return holder.mapToItem(target, colX, holder.height);
    }
    function cursorX() {
        return edit.mapToItem(editor, edit.cursorRectangle.x, 0).x;
    }
    // Delayed calls (Qt.callLater) can reach a row the editor has just replaced (undo rebuilds the list)
    property bool alive: true
    Component.onDestruction: {
        alive = false;
        editor.setFloat(row, false);
    }
    function reformat() {
        if (alive && edit.preeditText === "" && plain() === source)
            render();
    }
    function cursor() {
        return edit.cursorPosition;
    }
}
