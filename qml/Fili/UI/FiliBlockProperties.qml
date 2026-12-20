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

    // Whether a value suits the type: a number has no letter, a date is a real day (and an hour), an address has its shape
    function valid(type, value) {
        const v = value.trim();
        if (v === "")
            return true;
        if (type === "number")
            return /^-?\d+([.,]\d+)?$/.test(v);
        if (type === "date") {
            return v.split(" → ").every(part => {
                const m = part.match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?$/);
                if (!m)
                    return false;
                const d = new Date(+m[1], +m[2] - 1, +m[3]);
                return d.getMonth() === +m[2] - 1 && d.getDate() === +m[3] && (m[4] === undefined || (+m[4] < 24 && +m[5] < 60));
            }) && v.split(" → ").length <= 2;
        }
        if (type === "email")
            return /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(v);
        if (type === "phone")
            return /^\+?[\d\s().\/-]*\d[\d\s().\/-]*$/.test(v) && v.replace(/\D/g, "").length >= 3;
        if (type === "url")
            return !/\s/.test(v) && (/^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(v) || /^[^\s.\/]+\.\S{2,}$/.test(v));
        return true;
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
            // A status is one choice among fixed ones in a field, a select one among its options like a multi-select, a date a day (or a range) on a calendar
            readonly property bool dropdown: line.type === "status" || line.addressed
            readonly property bool dated: line.type === "date"
            readonly property bool pills: !dropdown && !dated && (types.chosen(line.type) || line.type === "files" || modelData.kind === "list")
            // The contact (uid) that has this e-mail or phone number, "" none; and the contacts that start like what is typed
            property string contact: ""
            property var suggest: []
            readonly property bool addressed: line.type === "email" || line.type === "phone"
            // The people of a field of type person that the address book knows: [{name, uid}]
            property var known: []
            function refreshContact() {
                const v = modelData.value;
                contact = addressed && v !== "" && panel.valid(line.type, v) && panel.editor.contactOf ? panel.editor.contactOf(v) : "";
                known = line.type === "person" && panel.editor.personOf
                    ? line.values.map(n => ({ name: n, uid: panel.editor.personOf(n) })).filter(x => x.uid !== "") : [];
            }
            function addPerson(name) {
                const n = name.trim();
                if (n !== "" && line.values.indexOf(n) < 0)
                    panel.change({ items: [line.index, line.values.concat([n])] });
                personField.text = "";
            }
            // A person typed that Rolodex does not know: made a contact, and added
            function createPerson() {
                const n = personField.text.trim();
                if (n === "")
                    return;
                panel.editor.contactRequested("person", n);
                addPerson(n);
            }
            readonly property bool personKnown: suggest.some(p => p.name.toLowerCase() === personField.text.trim().toLowerCase())
            function refreshSuggest() {
                // The contacts are offered by the option picker, like the options of a select
                suggest = [];
            }
            onModelDataChanged: refreshContact()
            onTypeChanged: refreshContact()
            Component.onCompleted: refreshContact()
            function colourOf(name) {
                const o = (described.options || []).find(o => o.name === name);
                return o ? o.color : "";
            }
            function choose(item) {
                // Qualified: a bare `type` or `values` here is found elsewhere first
                panel.editor.openOptions(panel.blockIndex, line.index, line.modelData.key, line.type, line.values, item.mapToItem(null, 0, item.height + 2));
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
                height: line.pills ? chips.height + (line.suggest.length > 0 ? 26 : 0) : line.suggest.length > 0 ? 22 + 4 + 22 : longText.visible ? longText.height : 22

                // Text: wraps, as long as it needs; Shift+Enter starts a new line (written as a literal block), Enter or leaving
                // the field keeps it, Esc puts back what is written
                TextEdit {
                    id: longText
                    objectName: "propertyText"
                    // Not `value`: the id of the item around it wins over a property of that name
                    readonly property string stored: visible ? line.modelData.value : ""
                    visible: !line.pills && !line.dropdown && !line.dated && line.type === "text" && line.modelData.kind === "text"
                    width: parent.width
                    height: Math.max(22, contentHeight + topPadding + bottomPadding)
                    topPadding: 3
                    bottomPadding: 3
                    text: stored
                    onStoredChanged: text = stored
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                    color: FiliTheme.text
                    selectionColor: FiliTheme.selectionText
                    selectedTextColor: FiliTheme.text
                    selectByMouse: true
                    activeFocusOnTab: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: line.modelData.key
                    function commit() {
                        if (text !== stored)
                            panel.change({ value: [line.index, text.replace(/\s+$/, "")] });
                        text = stored;
                    }
                    onActiveFocusChanged: if (!activeFocus) commit()
                    Keys.onPressed: e => {
                        if (e.key !== Qt.Key_Return && e.key !== Qt.Key_Enter && e.key !== Qt.Key_Escape)
                            return;
                        e.accepted = true;
                        if (e.key === Qt.Key_Escape) {
                            text = stored;
                            focus = false;
                        } else if (e.modifiers & Qt.ShiftModifier) {
                            insert(cursorPosition, "\n");
                        } else {
                            commit();
                            focus = false;
                        }
                    }
                    Text {
                        visible: longText.text === "" && longText.preeditText === ""
                        y: longText.topPadding
                        text: FiliHost.tr("Empty")
                        font: longText.font
                        color: FiliTheme.alpha(FiliTheme.muted, 0.7)
                    }
                }
                Field {
                    id: written
                    visible: !line.pills && !line.dropdown && !line.dated && !longText.visible && (line.modelData.kind === "text" || line.modelData.kind === "date")
                    anchors { left: parent.left; right: actions.visible ? actions.left : parent.right; top: parent.top }
                    height: 22
                    verticalAlignment: TextInput.AlignVCenter
                    value: visible ? line.modelData.value : ""
                    hint: FiliHost.tr("Empty")
                    Accessible.name: line.modelData.key
                    inputMethodHints: line.type === "number" ? Qt.ImhFormattedNumbersOnly : line.type === "phone" ? Qt.ImhDialableCharactersOnly
                                      : line.type === "email" ? Qt.ImhEmailCharactersOnly : Qt.ImhNone
                    // What cannot be a number, a date or an hour is not typed at all; an address is only red until it is whole
                    validator: line.type === "number" ? numberRule : line.type === "phone" ? phoneRule : line.type === "date" ? dateRule : null
                    color: panel.valid(line.type, text) ? FiliTheme.text : FiliTheme.danger
                    onTextChanged: line.refreshSuggest()
                    onFocusChanged: line.refreshSuggest()
                    onTyped: t => {
                        const v = t.trim().replace(/^(-?\d+),(\d+)$/, line.type === "number" ? "$1.$2" : "$&");
                        // Refused: the field goes back to what is written
                        if (!panel.valid(line.type, v))
                            return;
                        const before = line.modelData.value;
                        panel.change({ value: [line.index, v] });
                        if (line.type === "date" && v !== before)
                            panel.editor.dateChanged(line.modelData.key, before, v);
                    }
                    RegularExpressionValidator { id: numberRule; regularExpression: /^-?\d*[.,]?\d*$/ }
                    RegularExpressionValidator { id: phoneRule; regularExpression: /^[+\d\s().\/-]*$/ }
                    RegularExpressionValidator { id: dateRule; regularExpression: /^[\d\-: T]*$/ }
                }
                // A select, a status or a date: a field that opens the options or the calendar
                Rectangle {
                    id: pick
                    visible: line.dropdown || line.dated
                    width: Math.min(parent.width - (line.addressed ? 52 : 0), 260)
                    height: 22
                    radius: FiliTheme.radiusControl
                    color: pickArea.containsMouse ? FiliTheme.hoverFill : "transparent"
                    border.width: FiliTheme.borderWidth
                    border.color: FiliTheme.border
                    FiliChip {
                        visible: line.dropdown && line.values.length > 0
                        anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                        text: line.values.length > 0 ? line.values[0] : ""
                        hue: line.values.length > 0 ? line.colourOf(line.values[0]) : ""
                        dot: line.type === "status"
                        maxWidth: pick.width - 32
                    }
                    Text {
                        visible: line.dated || line.values.length === 0
                        anchors { left: parent.left; leftMargin: 8; right: parent.right; rightMargin: 26; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: line.dated ? (line.modelData.value !== "" ? line.modelData.value : FiliHost.tr("Pick a date…")) : FiliHost.tr("Choose…")
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.size
                        color: (line.dated ? line.modelData.value === "" : true) ? FiliTheme.muted : FiliTheme.text
                    }
                    FiliIcon { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } name: line.dated ? "calendar" : "chevron-down"; size: 14; color: FiliTheme.textSecondary }
                    MouseArea {
                        id: pickArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (line.dated)
                                panel.editor.openDate(panel.blockIndex, line.index, line.modelData.key, line.modelData.value, pick.mapToItem(null, 0, pick.height + 2));
                            else
                                line.choose(pick);
                        }
                    }
                    Accessible.role: Accessible.ComboBox
                    Accessible.name: line.modelData.key
                }
                // The contacts that start like what is typed: a click takes the address
                Flow {
                    visible: line.suggest.length > 0
                    anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: line.type === "person" ? chips.height + 4 : 26 }
                    spacing: FiliTheme.space1
                    Repeater {
                        model: line.suggest
                        delegate: FiliChip {
                            required property var modelData
                            text: modelData.hint ? modelData.name + " · " + modelData.hint : modelData.name
                            hue: "gray"
                            maxWidth: parent.width
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: line.type === "person" ? line.addPerson(parent.modelData.name) : panel.change({ value: [line.index, parent.modelData.hint] })
                            }
                        }
                    }
                }
                // A contact made of an e-mail or a phone number, or opened when there is one; then the address opened by its program
                Row {
                    id: actions
                    visible: line.modelData.value !== "" && (line.type === "url" || line.addressed) || line.known.length > 0
                    anchors { right: parent.right; top: parent.top }
                    height: 22
                    Rectangle {
                        id: contactButton
                        visible: line.addressed && panel.editor.contactOf !== null && panel.valid(line.type, line.modelData.value) || line.known.length > 0
                        width: 24
                        height: 22
                        radius: FiliTheme.radiusControl
                        color: contactArea.containsMouse ? FiliTheme.hoverFill : "transparent"
                        FiliIcon { anchors.centerIn: parent; name: line.contact !== "" || line.known.length > 0 ? "user" : "user-plus"; size: 14; color: FiliTheme.textSecondary }
                        MouseArea {
                            id: contactArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                // A person: opened, or chosen among the people of the field
                                if (line.known.length === 1)
                                    panel.editor.contactOpened(line.known[0].uid);
                                else if (line.known.length > 1)
                                    panel.editor.openPeople(line.known, contactButton.mapToItem(null, 0, contactButton.height + 2));
                                else if (line.contact !== "")
                                    panel.editor.contactOpened(line.contact);
                                else
                                    { panel.editor.contactRequested(line.type, line.modelData.value.trim()); line.refreshContact(); }
                            }
                        }
                        Accessible.role: Accessible.Button
                        Accessible.name: line.contact !== "" || line.known.length > 0 ? FiliHost.tr("Open contact") : FiliHost.tr("Create contact")
                    }
                    Rectangle {
                        id: follow
                        visible: line.type !== "person"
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
                                const v = line.modelData.value.trim();
                                Qt.openUrlExternally(line.type === "email" ? "mailto:" + v : line.type === "phone" ? "tel:" + v.replace(/\s/g, "")
                                                     : /^[a-z][a-z0-9+.-]*:/i.test(v) ? v : "https://" + v);
                            }
                        }
                        Accessible.role: Accessible.Button
                        Accessible.name: FiliHost.tr("Open")
                    }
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
                    width: parent.width - (actions.visible ? actions.width + FiliTheme.space1 : 0)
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
                    // A person: typed, completed from Rolodex, made a contact when unknown
                    TextInput {
                        id: personField
                        visible: false
                        width: 150
                        height: 20
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.size
                        color: FiliTheme.text
                        selectByMouse: true
                        clip: true
                        activeFocusOnTab: true
                        onTextChanged: line.refreshSuggest()
                        onFocusChanged: line.refreshSuggest()
                        onAccepted: {
                            const first = line.suggest.find(p => p.name.toLowerCase().startsWith(text.trim().toLowerCase()));
                            line.addPerson(first ? first.name : text);
                        }
                        Keys.onEscapePressed: { text = ""; focus = false; }
                        Accessible.name: FiliHost.tr("Add person") + " " + line.modelData.key
                        Text {
                            visible: personField.text === "" && !personField.activeFocus
                            anchors.verticalCenter: parent.verticalCenter
                            text: FiliHost.tr("Add person…")
                            font: personField.font
                            color: FiliTheme.alpha(FiliTheme.muted, 0.7)
                        }
                    }
                    Rectangle {
                        visible: false
                        width: 24
                        height: 20
                        radius: FiliTheme.radiusControl
                        color: personArea.containsMouse ? FiliTheme.hoverFill : "transparent"
                        FiliIcon { anchors.centerIn: parent; name: "user-plus"; size: 14; color: FiliTheme.textSecondary }
                        MouseArea { id: personArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: line.createPerson() }
                        Accessible.role: Accessible.Button
                        Accessible.name: FiliHost.tr("Create contact")
                    }
                    Text {
                        id: add
                        height: 20
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: FiliTheme.space1
                        rightPadding: FiliTheme.space1
                        text: line.values.length === 0 ? FiliHost.tr("Empty") : "+"
                        // A select holds one value: no more to add once it has it
                        visible: !(line.type === "select" && line.values.length > 0)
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
