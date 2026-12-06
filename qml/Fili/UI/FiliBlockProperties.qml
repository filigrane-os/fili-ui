// The properties of a note (its front matter) as fields: a name and a value per line, shown by its type (text, number,
// date, check box, coloured pills of a select, a status or a list, files, address to open). What cannot be edited safely stays shown as source (the Markdown view changes it). Every change goes through
// the editor as the new text of the front matter (FiliMarkdown.editProperties), one undo step each.
import QtQuick
// FiliMarkdown is a Rust type: seen through the module, not as a file beside this one
import Fili.UI

Column {
    id: panel
    property string source
    property var editor
    property int blockIndex: 0
    readonly property var props: JSON.parse(FiliMarkdown.properties(source))
    spacing: 2
    FiliPropertyTypes { id: types }
    readonly property var schema: (editor ? editor.propertySchema : null) || ({})
    function nameOfLink(v) {
        const md = v.match(/^\[([^\]]*)\]\(([^)]*)\)$/);
        if (md)
            return { name: md[1] || md[2], url: md[2] };
        const wiki = v.match(/^\[\[([^\]|]*)(\|([^\]]*))?\]\]$/);
        return wiki ? { name: wiki[3] || wiki[1], url: "", target: wiki[1] } : { name: v, url: "" };
    }

    function change(edit) { editor.editProperties(blockIndex, edit); }
    // The name of property `i`, ready to be typed over
    function editName(i) {
        const line = rows.itemAt(i);
        if (line)
            line.editName();
    }

    component Field: TextInput {
        id: field
        // The value written; a field left or Enter gives the typed one
        property string value
        property string hint
        signal typed(string text)
        signal erase()
        text: value
        onValueChanged: text = value
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.size
        color: FiliTheme.text
        selectionColor: FiliTheme.selectionText
        selectedTextColor: FiliTheme.text
        selectByMouse: true
        activeFocusOnTab: true
        clip: true
        function commit() {
            if (text === value)
                return;
            typed(text);
            // Refused (a name already taken), or an "Add" field: back to what is written
            text = value;
        }
        onAccepted: commit()
        onActiveFocusChanged: if (!activeFocus) commit()
        Keys.onEscapePressed: { text = value; focus = false; }
        Text {
            visible: field.text === "" && field.preeditText === ""
            text: field.hint
            font: field.font
            color: FiliTheme.alpha(FiliTheme.muted, 0.7)
        }
    }

    Repeater {
        id: rows
        // A count, not the list: the fields live on through an edit, and Tab keeps the focus
        model: panel.props.length
        delegate: Item {
            id: line
            required property int index
            readonly property var modelData: panel.props[index] || ({ key: "", kind: "raw", value: "", items: [] })
            readonly property var described: panel.schema[modelData.key] || ({})
            readonly property string type: described.type || types.inferred(modelData.kind)
            // The values as a list, whatever is written
            readonly property var values: modelData.kind === "list" ? modelData.items : modelData.value !== "" ? [modelData.value] : []
            // Pills: what is chosen among options, and any list
            readonly property bool pills: types.chosen(type) || type === "files" || modelData.kind === "list"
            function colourOf(name) {
                const o = (described.options || []).find(o => o.name === name);
                return o ? o.color : "";
            }
            function choose(item) {
                panel.editor.openOptions(panel.blockIndex, index, modelData.key, type, values, item.mapToItem(null, 0, item.height + 2));
            }
            width: panel.width
            height: modelData.kind === "raw" ? raw.implicitHeight + 4 : Math.max(26, value.height + 4)
            function editName() { name.forceActiveFocus(); name.selectAll(); }
            HoverHandler { id: over }

            Text {
                id: raw
                visible: line.modelData.kind === "raw"
                width: parent.width - 24
                y: 2
                text: line.modelData.value
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                font.family: FiliTheme.mono
                font.pixelSize: FiliTheme.sizeSmall
                color: FiliTheme.muted
            }
            // What the value is, as it is read from the note: text, date, list or check box
            Text {
                id: type
                visible: line.modelData.kind !== "raw"
                anchors { top: parent.top; topMargin: 5 }
                width: 88
                elide: Text.ElideRight
                text: panel.editor.propertySchema !== null ? types.of(line.type).label : types.of(line.modelData.kind).label
                font.family: FiliTheme.mono
                font.pixelSize: FiliTheme.sizeSmall
                color: typeArea.containsMouse ? FiliTheme.text : FiliTheme.alpha(FiliTheme.muted, 0.7)
                // A click: the other types
                MouseArea {
                    id: typeArea
                    anchors.fill: parent
                    anchors.margins: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.editor.openTypeMenu(panel.blockIndex, line.index, line.modelData.kind, mapToItem(null, 0, height))
                }
                Accessible.role: Accessible.Button
                Accessible.name: FiliHost.tr("Property type") + ": " + text
            }
            Field {
                id: name
                visible: line.modelData.kind !== "raw"
                x: type.width + FiliTheme.space2
                width: 130
                anchors.top: parent.top
                anchors.topMargin: 2
                value: line.modelData.key
                color: FiliTheme.muted
                Accessible.name: FiliHost.tr("Property name")
                onTyped: t => panel.change({ name: [line.index, t] })
            }
            Item {
                id: value
                visible: line.modelData.kind !== "raw"
                anchors { left: name.right; leftMargin: FiliTheme.space2; right: parent.right; rightMargin: 24; top: parent.top; topMargin: 2 }
                height: line.pills ? chips.height : 22

                Field {
                    id: written
                    visible: !line.pills && (line.modelData.kind === "text" || line.modelData.kind === "date")
                    anchors { left: parent.left; right: follow.visible ? follow.left : parent.right; verticalCenter: parent.verticalCenter }
                    value: visible ? line.modelData.value : ""
                    hint: FiliHost.tr("Empty")
                    Accessible.name: line.modelData.key
                    inputMethodHints: line.type === "number" ? Qt.ImhFormattedNumbersOnly : Qt.ImhNone
                    color: line.type === "number" && value !== "" && isNaN(Number(value)) ? FiliTheme.danger : FiliTheme.text
                    onTyped: t => panel.change({ value: [line.index, line.type === "number" ? t.trim().replace(/^(-?\d+),(\d+)$/, "$1.$2") : t] })
                }
                // An address, a number or an e-mail opened by its program
                Rectangle {
                    id: follow
                    visible: written.visible && written.value !== "" && (line.type === "url" || line.type === "phone" || line.type === "email")
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 24
                    height: 22
                    radius: FiliTheme.radiusControl
                    color: followArea.containsMouse ? FiliTheme.hoverFill : "transparent"
                    FiliIcon { anchors.centerIn: parent; name: "arrow-up-right"; size: 14; color: FiliTheme.textSecondary }
                    MouseArea {
                        id: followArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const v = written.value.trim();
                            Qt.openUrlExternally(line.type === "email" ? "mailto:" + v : line.type === "phone" ? "tel:" + v.replace(/\s/g, "")
                                                 : /^[a-z][a-z0-9+.-]*:/i.test(v) ? v : "https://" + v);
                        }
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: FiliHost.tr("Open")
                }
                FiliCheckBox {
                    visible: !line.pills && line.modelData.kind === "check"
                    anchors.verticalCenter: parent.verticalCenter
                    checked: line.modelData.value === "true"
                    onToggled: panel.change({ check: [line.index, line.modelData.value !== "true"] })
                }
                Flow {
                    id: chips
                    visible: line.pills
                    width: parent.width
                    spacing: FiliTheme.space1
                    Repeater {
                        model: line.pills ? line.values : []
                        delegate: FiliChip {
                            id: chip
                            required property string modelData
                            required property int index
                            readonly property var link: line.type === "files" ? panel.nameOfLink(modelData) : null
                            text: link ? link.name : modelData
                            hue: link ? "gray" : line.colourOf(modelData)
                            dot: line.type === "status"
                            removable: true
                            maxWidth: chips.width
                            onRemoved: {
                                const left = line.values.filter((x, k) => k !== chip.index);
                                if (line.modelData.kind === "list")
                                    panel.change({ items: [line.index, left] });
                                else
                                    panel.change({ text: [line.index, ""] });
                            }
                            MouseArea {
                                anchors { fill: parent; rightMargin: 20 }
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!chip.link)
                                        line.choose(chip);
                                    else if (chip.link.url !== "")
                                        Qt.openUrlExternally(chip.link.url);
                                    else if (chip.link.target)
                                        panel.editor.openLink(chip.link.target);
                                }
                            }
                        }
                    }
                    Text {
                        id: add
                        height: 20
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: FiliTheme.space1
                        rightPadding: FiliTheme.space1
                        text: line.values.length === 0 ? FiliHost.tr("Empty") : "+"
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.size
                        color: addValue.containsMouse || activeFocus ? FiliTheme.text : FiliTheme.alpha(FiliTheme.muted, 0.7)
                        activeFocusOnTab: true
                        function act() {
                            if (line.type === "files")
                                panel.editor.filesRequested(line.index);
                            else
                                line.choose(add);
                        }
                        Keys.onReturnPressed: act()
                        Keys.onSpacePressed: act()
                        Accessible.role: Accessible.Button
                        Accessible.name: FiliHost.tr("Add…") + " " + line.modelData.key
                        MouseArea { id: addValue; anchors.fill: parent; hoverEnabled: true; onClicked: add.act() }
                    }
                }
            }
            Text {
                anchors { right: parent.right; top: parent.top; topMargin: 3 }
                width: 18
                horizontalAlignment: Text.AlignHCenter
                // Transparent, not hidden: hiding what takes the pointer would loop with the hover of the line
                opacity: over.hovered || removeArea.containsMouse ? 1 : 0
                text: "×"
                font.pixelSize: FiliTheme.size + 2
                color: removeArea.containsMouse ? FiliTheme.danger : FiliTheme.muted
                MouseArea {
                    id: removeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: panel.change({ remove: line.index })
                }
                Accessible.role: Accessible.Button
                Accessible.name: FiliHost.tr("Remove property")
            }
        }
    }
    Text {
        text: "+ " + FiliHost.tr("Add property")
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeSmall
        color: addArea.containsMouse ? FiliTheme.text : FiliTheme.muted
        topPadding: 2
        MouseArea {
            id: addArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: panel.editor.addProperty()
        }
    }
}
