import QtQuick

// The logic of picking items of a list to act on together (copy the messages of a conversation): a set of ids, the last
// item toggled for the Shift+click range. No drawing: the delegates show a check with `has(id)` (the binding follows the
// set), the window shows FiliPickBar while `count` is not 0.
//
//     FiliPicker { id: picker }
//     // delegate: click or Shift+click on its check
//     onCheckClicked: e => (e.modifiers & Qt.ShiftModifier) ? picker.extend(index, i => model[i].id) : picker.toggle(id, index)
QtObject {
    id: picker

    // id -> true, replaced as a whole at each change so that the bindings that read it are evaluated again
    property var items: ({})
    readonly property int count: Object.keys(items).length
    // Index of the item toggled last: where a Shift+click range starts
    property int anchor: -1

    function has(id) { return items[id] === true; }
    function ids() { return Object.keys(items); }
    function toggle(id, index) {
        const next = Object.assign({}, items);
        if (next[id])
            delete next[id];
        else
            next[id] = true;
        items = next;
        anchor = index;
    }
    // Picks every item from the anchor to `index` (just `index` without an anchor); `idAt(i)` gives the id of item i
    function extend(index, idAt) {
        const from = anchor < 0 ? index : Math.min(anchor, index);
        const to = anchor < 0 ? index : Math.max(anchor, index);
        const next = Object.assign({}, items);
        for (let i = from; i <= to; i++) {
            const id = idAt(i);
            if (id !== undefined && id !== null)
                next[id] = true;
        }
        items = next;
        anchor = index;
    }
    function clear() {
        if (count === 0)
            return;
        items = ({});
        anchor = -1;
    }
}
