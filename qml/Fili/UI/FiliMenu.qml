// Context menu (right click or Menu key): list with radius 6, rows of 24, hover surfaceHover, disabled entry in
// muted, separators, shortcut on the right. An entry can carry a submenu (children) that opens on the right, and an entry
// of that submenu one more. Arrows up/down and Enter, right opens the submenu, left closes it, Esc or a click elsewhere closes.
// Without room for a submenu on either side, it takes the place of its parent, under a row that goes back; it then opens on a
// click, not under the pointer. A menu taller than the window scrolls.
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
    // Drawn over the whole window rather than in its parent only; open() still takes a point of the parent it was declared in
    property bool overWindow: false
    property Item home: null
    Component.onCompleted: home = parent
    // Its page was hidden: a menu over the window would stay behind
    readonly property bool homeShown: home === null || home.visible
    onHomeShownChanged: if (!homeShown) close()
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
        if (overWindow && home && home.Window.window) {
            parent = home.Window.window.contentItem;
            const at = home.mapToItem(parent, x, y);
            x = at.x;
            y = at.y;
        }
        panel.x = Math.max(FiliTheme.space1, Math.min(x, menu.width - panel.width - FiliTheme.space1));
        // Height known in advance (the Repeater has not created its rows yet); too low: the menu opens upwards
        const h = list.reduce((a, i) => a + (i.separator ? 9 : menu.itemHeight), 0) + 2 * FiliTheme.space1;
        // No room above either: as low as it fits
        panel.y = Math.max(FiliTheme.space1, y + h <= menu.height ? y : y - h >= FiliTheme.space1 ? y - h : menu.height - h - FiliTheme.space1);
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
    function fitsRight(of, width) { return of.x + of.width - 2 + width <= menu.width - FiliTheme.space1; }
    function fitsLeft(of, width) { return of.x - width + 2 >= FiliTheme.space1; }
    // Whether a submenu can stand next to the panel `of`
    function room(of, list) {
        const w = of.widthFor(list);
        return fitsRight(of, w) || fitsLeft(of, w);
    }
    // On the right of the panel `of`, else on its left (`left`: the left first, away from the menu the panel came from).
    // No room at all: in its place
    function beside(of, width, left) {
        const right = of.x + of.width - 2;
        if (fitsLeft(of, width) && (left || !fitsRight(of, width)))
            return of.x - width + 2;
        return fitsRight(of, width) ? right : Math.max(FiliTheme.space1, Math.min(of.x, menu.width - width - FiliTheme.space1));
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
        // In the place of its parent: the label of the entry it came from, on a row that goes back
        property string back: ""
        readonly property int backHeight: back !== "" ? menu.itemHeight : 0
        signal wentBack()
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
            return Math.ceil(w) + 2 * FiliTheme.space2 + (hasGutter(items) ? 18 : 0) + (hasIcons(items) ? menu.iconGutter : 0) + 2 * FiliTheme.space1 + (w > 0 ? FiliTheme.space2 : 0);
        }
        function hasGutter(items) { return items.some(i => i.checked !== undefined); }
        function hasIcons(items) { return items.some(i => !!i.iconName || !!i.swatch); }
        function widthFor(items) { return Math.min(420, Math.max(menu.menuWidth, fit(items))); }
        width: widthFor(model)
        height: Math.min(col.height + backHeight + 2 * FiliTheme.space1, Math.max(3 * menu.itemHeight, menu.height - 2 * FiliTheme.space1))
        radius: FiliTheme.radiusControl + 2
        color: FiliTheme.surface
        border.width: FiliTheme.borderWidth
        border.color: FiliTheme.border
        // Gutter of the check marks (columns shown...)
        readonly property bool gutter: hasGutter(model)
        readonly property bool icons: hasIcons(model)
        onCurChanged: {
            if (cur < 0)
                return;
            const top = menu.offset(model, cur);
            flick.contentY = Math.max(0, Math.min(top, Math.max(flick.contentY, top + menu.itemHeight - flick.height)));
        }
        Rectangle {
            visible: p.back !== ""
            x: FiliTheme.space1
            y: FiliTheme.space1
            width: parent.width - 2 * FiliTheme.space1
            height: menu.itemHeight
            radius: FiliTheme.radiusControl
            color: backArea.containsMouse ? FiliTheme.surfaceHover : "transparent"
            Text {
                anchors { left: parent.left; leftMargin: FiliTheme.space2; right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                text: "‹  " + p.back
                elide: Text.ElideRight
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.size
                color: FiliTheme.muted
            }
            MouseArea { id: backArea; anchors.fill: parent; hoverEnabled: true; onClicked: p.wentBack() }
        }
        Flickable {
          id: flick
          x: FiliTheme.space1
          y: FiliTheme.space1 + p.backHeight
          width: parent.width - 2 * FiliTheme.space1
          height: parent.height - p.backHeight - 2 * FiliTheme.space1
          contentHeight: col.height
          clip: contentHeight > height
          interactive: contentHeight > height
          boundsBehavior: Flickable.StopAtBounds
          Column {
            id: col
            width: flick.width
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
    }

    Panel {
        id: panel
        visible: !sub.over
        model: menu.items
        cur: menu.current
        onHovered: i => {
            if (menu.items[i].enabled === false)
                return;
            menu.deepOpen = false;
            menu.subOpen = false;
            menu.subCurrent = -1;
            menu.current = i;
            menu.subOpen = !!menu.items[i].children && menu.room(panel, menu.items[i].children);
        }
        onChosen: i => { menu.current = i; menu.pick(menu.items[i], 0); }
    }
    Panel {
        id: sub
        // In the place of the menu, for want of room beside it
        readonly property bool over: menu.subOpen && menu.current >= 0 && !menu.fitsRight(panel, width) && !menu.fitsLeft(panel, width)
        back: over ? menu.items[menu.current].label || "" : ""
        onWentBack: menu.subOpen = false
        visible: menu.subOpen && menu.current >= 0 && !deep.over
        // The entry under the pointer may have no children (current changes before subOpen): an empty list then
        model: menu.subItems
        cur: menu.subCurrent
        x: menu.beside(panel, width, false)
        y: Math.max(FiliTheme.space1, Math.min(over ? panel.y : panel.y + FiliTheme.space1 + menu.offset(menu.items, menu.current), menu.height - height - FiliTheme.space1))
        onHovered: i => {
            menu.deepOpen = false;
            menu.deepCurrent = -1;
            menu.subCurrent = i;
            menu.deepOpen = model[i].enabled !== false && !!model[i].children && menu.room(sub, model[i].children);
        }
        onChosen: i => { menu.subCurrent = i; menu.pick(model[i], 1); }
    }
    Panel {
        id: deep
        readonly property bool over: menu.deepOpen && menu.subOpen && menu.subCurrent >= 0 && !menu.fitsRight(sub, width) && !menu.fitsLeft(sub, width)
        back: over ? menu.subItems[menu.subCurrent].label || "" : ""
        onWentBack: menu.deepOpen = false
        visible: menu.deepOpen && menu.subOpen
        model: menu.deepItems
        cur: menu.deepCurrent
        x: menu.beside(sub, width, !sub.over && sub.x < panel.x)
        y: Math.max(FiliTheme.space1, Math.min(over ? sub.y : sub.y + sub.backHeight + FiliTheme.space1 + menu.offset(menu.subItems, menu.subCurrent), menu.height - height - FiliTheme.space1))
        onHovered: i => menu.deepCurrent = i
        onChosen: i => menu.pick(model[i], 2)
    }
}
