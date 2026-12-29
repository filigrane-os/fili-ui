// Context menu (right click or Menu key): list with radius 6, rows of 24, hover surfaceHover, disabled entry in
// muted, separators, shortcut on the right. An entry can carry a submenu (children) that opens on the right, and an entry
// of that submenu one more. Arrows up/down and Enter, right opens the submenu, left closes it, Esc or a click elsewhere closes.
// items: [{ id, label, iconName, hint, enabled, separator, checked, danger, children: [{ id, label }] }]; if one entry carries
// "checked", every row gets a gutter on the left for the check mark; likewise one for the icons if an entry has "iconName"
import QtQuick

Item {
    id: menu
    property var items: []
    property int current: -1
    property int subCurrent: -1
    property bool subOpen: false
    // The submenu of an entry of the submenu
    property int deepCurrent: -1
    property bool deepOpen: false
    readonly property var subItems: subOpen && current >= 0 && current < items.length ? items[current].children || [] : []
    readonly property var deepItems: deepOpen && subCurrent >= 0 && subCurrent < subItems.length ? subItems[subCurrent].children || [] : []
    signal activated(string id)
    visible: false
    anchors.fill: parent
    focus: visible
    z: 100

    readonly property int itemHeight: 24
    readonly property int menuWidth: 220
    readonly property int iconGutter: 14 + FiliTheme.space2

    function open(x, y, list) {
        // Reset before swapping the list: the submenu binding would read the old index in the new list
        current = -1;
        deepOpen = false;
        subOpen = false;
        items = list;
        panel.x = Math.max(FiliTheme.space1, Math.min(x, menu.width - panel.width - FiliTheme.space1));
        // Height known in advance (the Repeater has not created its rows yet); too low: the menu opens upwards
        const h = list.reduce((a, i) => a + (i.separator ? 9 : menu.itemHeight), 0) + 2 * FiliTheme.space1;
        panel.y = Math.max(FiliTheme.space1, y + h > menu.height ? y - h : y);
        visible = true;
        forceActiveFocus();
    }
    // The same call as the mail applications' menu: open at a point with a list of entries
    function openAt(x, y, list) { open(x, y, list); }
    function close() {
        visible = false;
    }
    // `level`: 0 for an entry of the menu, 1 of its submenu
    function pick(item, level) {
        if (item.enabled === false || item.separator)
            return;
        if (item.children && !level) {
            subOpen = true;
            deepOpen = false;
            subCurrent = 0;
            return;
        }
        if (item.children) {
            deepOpen = true;
            deepCurrent = 0;
            return;
        }
        close();
        activated(item.id);
    }
    function next(list, from, delta) {
        const n = list.length;
        for (let k = 0, i = from; k < n; k++) {
            i = (i + delta + n) % n;
            if (!list[i].separator && list[i].enabled !== false)
                return i;
        }
        return from;
    }
    function step(delta) {
        if (deepOpen)
            deepCurrent = next(deepItems, deepCurrent, delta);
        else if (subOpen)
            subCurrent = next(subItems, subCurrent, delta);
        else
            current = next(items, current, delta);
    }
    // How far down the entry `i` of a list is
    function offset(list, i) {
        return list.slice(0, Math.max(0, i)).reduce((a, x) => a + (x.separator ? 9 : itemHeight), 0);
    }
    // On the right of the panel `of`; against the right edge of the window, on its left (never over it: the pointer could not
    // reach the other entries)
    function beside(of, width) {
        return of.x + of.width - 2 + width <= menu.width - FiliTheme.space1 ? of.x + of.width - 2 : Math.max(FiliTheme.space1, of.x - width + 2);
    }

    Keys.onPressed: e => {
        if (e.key === Qt.Key_Escape)
            close();
        else if (e.key === Qt.Key_Down)
            step(1);
        else if (e.key === Qt.Key_Up)
            step(-1);
        else if (e.key === Qt.Key_Right && !subOpen && current >= 0 && items[current].children)
            pick(items[current], 0);
        else if (e.key === Qt.Key_Right && subOpen && !deepOpen && subCurrent >= 0 && subItems[subCurrent].children)
            pick(subItems[subCurrent], 1);
        else if (e.key === Qt.Key_Left && deepOpen)
            deepOpen = false;
        else if (e.key === Qt.Key_Left)
            subOpen = false;
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            if (deepOpen)
                pick(deepItems[deepCurrent], 2);
            else if (subOpen && subCurrent >= 0)
                pick(subItems[subCurrent], 1);
            else if (!subOpen && current >= 0)
                pick(items[current], 0);
        } else
            return;
        e.accepted = true;
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: menu.close()
    }

    component Panel: Rectangle {
        id: p
        property var model: []
        property int cur: -1
        signal hovered(int index)
        signal chosen(int index)
        // Wide enough for the longest label (and its shortcut), never narrower than menuWidth, never wider than 420
        FontMetrics { id: fm; font.family: FiliTheme.font; font.pixelSize: FiliTheme.size }
        FontMetrics { id: fmSmall; font.family: FiliTheme.font; font.pixelSize: FiliTheme.sizeSmall }
        function fit(items) {
            let w = 0;
            for (const i of items) {
                if (i.separator)
                    continue;
                const hint = i.children ? 12 : (i.hint ? fmSmall.advanceWidth(i.hint) : 0);
                w = Math.max(w, fm.advanceWidth(i.label || "") + hint);
            }
            // Margins of the row, gutter of the check marks, space before the hint
            return Math.ceil(w) + 2 * FiliTheme.space2 + (gutter ? 18 : 0) + (icons ? menu.iconGutter : 0) + 2 * FiliTheme.space1 + (w > 0 ? FiliTheme.space2 : 0);
        }
        width: Math.min(420, Math.max(menu.menuWidth, fit(model)))
        height: col.height + 2 * FiliTheme.space1
        radius: FiliTheme.radiusControl + 2
        color: FiliTheme.surface
        border.width: FiliTheme.borderWidth
        border.color: FiliTheme.border
        // Gutter of the check marks (columns shown...)
        readonly property bool gutter: model.some(i => i.checked !== undefined)
        readonly property bool icons: model.some(i => !!i.iconName || !!i.swatch)
        Column {
            id: col
            x: FiliTheme.space1
            y: FiliTheme.space1
            width: parent.width - 2 * FiliTheme.space1
            Repeater {
                model: p.model
                delegate: Item {
                    id: it
                    required property var modelData
                    required property int index
                    readonly property bool on: modelData.enabled !== false
                    width: col.width
                    height: modelData.separator ? 9 : menu.itemHeight
                    Rectangle {
                        visible: it.modelData.separator === true
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: FiliTheme.space2; rightMargin: FiliTheme.space2 }
                        height: 1
                        color: FiliTheme.border
                    }
                    Rectangle {
                        visible: !it.modelData.separator
                        anchors.fill: parent
                        radius: FiliTheme.radiusControl
                        color: it.on && (p.cur === it.index) ? FiliTheme.surfaceHover : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: FiliTheme.space2 + (p.gutter ? 18 : 0) + (p.icons ? menu.iconGutter : 0); right: hint.left; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                            text: it.modelData.label || ""
                            elide: Text.ElideRight
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                            color: !it.on ? FiliTheme.muted : it.modelData.danger === true ? FiliTheme.danger : FiliTheme.text
                        }
                        FiliIcon {
                            visible: !!it.modelData.iconName
                            anchors { left: parent.left; leftMargin: FiliTheme.space2 + (p.gutter ? 18 : 0); verticalCenter: parent.verticalCenter }
                            size: 14
                            name: it.modelData.iconName || ""
                            color: !it.on ? FiliTheme.muted : it.modelData.danger === true ? FiliTheme.danger : FiliTheme.accentColor
                        }
                        // A colour to pick: { swatch: "#rrggbb" }
                        Rectangle {
                            visible: !!it.modelData.swatch
                            anchors { left: parent.left; leftMargin: FiliTheme.space2 + (p.gutter ? 18 : 0); verticalCenter: parent.verticalCenter }
                            width: 14
                            height: 14
                            radius: 3
                            color: it.modelData.swatch || "transparent"
                            border.color: FiliTheme.border
                            border.width: 1
                        }
                        Text {
                            visible: it.modelData.checked === true
                            anchors { left: parent.left; leftMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                            text: "✓"
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                            color: it.on ? FiliTheme.accentColor : FiliTheme.muted
                        }
                        Text {
                            id: hint
                            anchors { right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                            text: it.modelData.children ? "›" : (it.modelData.hint || "")
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.sizeSmall
                            color: FiliTheme.muted
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: p.hovered(it.index)
                            onClicked: p.chosen(it.index)
                        }
                    }
                }
            }
        }
    }

    Panel {
        id: panel
        model: menu.items
        cur: menu.current
        onHovered: i => {
            if (menu.items[i].enabled === false)
                return;
            menu.deepOpen = false;
            menu.subOpen = false;
            menu.subCurrent = -1;
            menu.current = i;
            menu.subOpen = !!menu.items[i].children;
        }
        onChosen: i => menu.pick(menu.items[i], 0)
    }
    Panel {
        id: sub
        visible: menu.subOpen && menu.current >= 0
        // The entry under the pointer may have no children (current changes before subOpen): an empty list then
        model: menu.subItems
        cur: menu.subCurrent
        x: menu.beside(panel, width)
        y: Math.max(FiliTheme.space1, Math.min(panel.y + FiliTheme.space1 + menu.offset(menu.items, menu.current), menu.height - height - FiliTheme.space1))
        onHovered: i => {
            menu.deepOpen = false;
            menu.deepCurrent = -1;
            menu.subCurrent = i;
            menu.deepOpen = model[i].enabled !== false && !!model[i].children;
        }
        onChosen: i => menu.pick(model[i], 1)
    }
    Panel {
        id: deep
        visible: menu.deepOpen && menu.subOpen
        model: menu.deepItems
        cur: menu.deepCurrent
        x: menu.beside(sub, width)
        y: Math.max(FiliTheme.space1, Math.min(sub.y + FiliTheme.space1 + menu.offset(menu.subItems, menu.subCurrent), menu.height - height - FiliTheme.space1))
        onHovered: i => menu.deepCurrent = i
        onChosen: i => menu.pick(model[i], 2)
    }
}
