// A view split into panes: a tree whose leaves are items of the application (terminals, folder views…). A node is a
// leaf { view } or a split { dir: "right" | "down", ratio, a, b } (a: left or top, b: right or bottom). The view lays the
// leaves out, keeps the one with the keyboard (`active`) and the one zoomed to the whole view, and dims the others. It
// draws nothing itself: FiliSplitDividers draws and drags the dividers, FiliPaneTools and FiliPaneDrop move the panes.
//
// The application makes its pane items with create(component, props): their QObject owner is the view's parent, their
// visual parent the view, so a pane moved to another view (another tab) lives on when the one it left is destroyed. The
// view destroys, when it goes, the panes still in its tree. Optional on a pane item: `inset` (set from insetOf), and a
// function setShown(on) (called when it shows or hides).
import QtQuick

Item {
    id: split

    property var root: null
    // The pane with the keyboard; the one zoomed to the whole view (null: none)
    property var active: null
    property var zoomed: null
    // Leaves in reading order, and the dividers ({ node, dir, x, y, w, h, origin, length, at }), both recomputed by layout()
    property var leaves: []
    property var dividers: []
    property int dividerCount: 0
    // The view is on screen (the tab shown): its panes show only then
    property bool shown: true
    // A divider is being dragged (FiliSplitDividers sets it)
    property bool dragging: false
    // Opacity of the panes without the keyboard while there are several (1: no dimming)
    property real dimmed: 0.6
    // Thickness of a divider line, and the smallest pane (pixels) a drag or a resize leaves
    property int line: FiliTheme.borderWidth
    property int smallest: 80
    // Room kept at the left of a pane, taken from its width (a margin the application draws): function (view, width) → px
    property var insetOf: null
    // The user gave the keyboard to another pane (setActive)
    signal userFocused(var view)
    // A pane came into this view (made here, or moved from another), and one went out of the tree alive (take)
    signal adopted(var view)
    signal taken(var view)

    onWidthChanged: layout()
    onHeightChanged: layout()

    // A pane item made for this view (see above)
    function create(component, props) {
        const v = component.createObject(split.parent, Object.assign({ parent: split, visible: false }, props || {}));
        adopted(v);
        return v;
    }
    Component.onDestruction: {
        for (const v of views(root))
            if (v.parent === split)
                v.destroy();
    }
    // The pane items of a subtree, in reading order
    function views(n) {
        const out = [];
        const walk = n => { if (!n) return; if (n.view) out.push(n.view); else { walk(n.a); walk(n.b); } };
        walk(n);
        return out;
    }
    // The tree to keep, with leaf(view, isActive) giving what to save of each pane
    function saveTree(leaf) {
        const walk = n => !n ? null : n.view ? leaf(n.view, n.view === active) : { dir: n.dir, ratio: n.ratio, a: walk(n.a), b: walk(n.b) };
        return walk(root);
    }
    // A kept tree back: make(saved leaf) gives the pane item of each leaf; a leaf with `active` takes the keyboard
    function loadTree(saved, make) {
        let first = null, chosen = null;
        const build = n => {
            if (n.dir)
                return { dir: n.dir === "down" ? "down" : "right", ratio: Math.max(0.1, Math.min(0.9, n.ratio || 0.5)), a: build(n.a), b: build(n.b) };
            const v = make(n);
            adopt(v);
            first = first || v;
            if (n.active)
                chosen = v;
            return { view: v };
        };
        root = build(saved);
        active = chosen || first;
        layout();
    }
    // The first pane of the view
    function start(v) {
        adopt(v);
        root = { view: v };
        active = v;
        layout();
        return v;
    }
    function adopt(v) {
        if (v.parent !== split)
            v.parent = split;
        adopted(v);
    }
    function focusActive() {
        if (active)
            active.forceActiveFocus();
    }
    function setShown(on) {
        shown = on;
        layout();
    }
    // A pane took the keyboard (click, focus move)
    function setActive(v) {
        if (v === active || leaves.indexOf(v) < 0)
            return;
        active = v;
        layout();
        userFocused(v);
    }

    // The node holding a pane and its parent split
    function find(v, n, parent) {
        n = n || root;
        if (!n)
            return null;
        if (n.view)
            return n.view === v ? { node: n, parent: parent || null } : null;
        return find(v, n.a, n) || find(v, n.b, n);
    }
    function firstLeaf(n) {
        return n.view ? n.view : firstLeaf(n.a);
    }
    function clear(n) {
        for (const k of ["view", "dir", "ratio", "a", "b", "path"])
            delete n[k];
    }

    // Put a pane beside the active one (right of it or below it), with the keyboard
    function insert(v, dir) {
        if (!root)
            return start(v);
        const f = active ? find(active) : null;
        return graft({ view: v }, f ? active : firstLeaf(root), dir);
    }
    // Put a subtree (one pane, or the whole tree of another view) on a side of a pane of this view (left, right, up,
    // down): the two share its place half and half. The panes come over alive; the first of them takes the keyboard
    function graft(node, target, side) {
        const f = target ? find(target) : null;
        if (!f)
            return null;
        const vs = views(node);
        for (const v of vs)
            adopt(v);
        const n = f.node;
        const old = Object.assign({}, n);
        clear(n);
        const before = side === "left" || side === "up";
        n.dir = side === "left" || side === "right" ? "right" : "down";
        n.ratio = 0.5;
        n.a = before ? node : old;
        n.b = before ? old : node;
        zoomed = null;
        active = vs[0];
        layout();
        if (shown)
            active.forceActiveFocus();
        return active;
    }
    // Exchange two panes; the keyboard goes with the first one
    function swapViews(a, b) {
        const fa = find(a), fb = find(b);
        if (!fa || !fb || a === b)
            return;
        fa.node.view = b;
        fb.node.view = a;
        active = a;
        layout();
        if (shown)
            a.forceActiveFocus();
    }
    // Take a pane out of the tree, alive (its sibling takes the place of the split); false when it is the last one
    function take(v) {
        const f = find(v);
        if (!f || !f.parent)
            return false;
        const p = f.parent;
        const other = p.a === f.node ? p.b : p.a;
        clear(p);
        Object.assign(p, other);
        if (zoomed === v)
            zoomed = null;
        if (active === v)
            active = firstLeaf(p);
        layout();
        taken(v);
        return true;
    }
    // The same, and the pane item is destroyed
    function remove(v) {
        if (!take(v))
            return false;
        v.destroy();
        return true;
    }
    // Put another item in the place of a pane (same keyboard, same zoom); the old one is the caller's
    function replace(v, n) {
        const f = find(v);
        if (!f)
            return false;
        adopt(n);
        f.node.view = n;
        if (active === v)
            active = n;
        if (zoomed === v)
            zoomed = n;
        layout();
        return true;
    }

    // The pane next to another in a direction (left, right, up, down): among those across the edge and overlapping it on
    // the other axis, the closest one, then the one whose middle is nearest
    function neighbour(v, dir) {
        const r = { x: v.x, y: v.y, w: v.width, h: v.height };
        let best = null, bestScore = 1e9;
        for (const o of leaves) {
            if (o === v)
                continue;
            const horizontal = dir === "left" || dir === "right";
            const gap = dir === "left" ? r.x - (o.x + o.width) : dir === "right" ? o.x - (r.x + r.w)
                      : dir === "up" ? r.y - (o.y + o.height) : o.y - (r.y + r.h);
            if (gap < -2)
                continue;
            const overlap = horizontal ? Math.min(r.y + r.h, o.y + o.height) - Math.max(r.y, o.y)
                                       : Math.min(r.x + r.w, o.x + o.width) - Math.max(r.x, o.x);
            if (overlap <= 0)
                continue;
            const middle = horizontal ? Math.abs((o.y + o.height / 2) - (r.y + r.h / 2)) : Math.abs((o.x + o.width / 2) - (r.x + r.w / 2));
            const score = gap * 10000 + middle;
            if (score < bestScore) {
                bestScore = score;
                best = o;
            }
        }
        return best;
    }
    function focusTowards(dir) {
        if (!active)
            return;
        zoomed = null;
        layout();
        const o = neighbour(active, dir);
        if (o)
            o.forceActiveFocus();
    }
    // The next or previous pane in reading order
    function cycle(delta) {
        const i = leaves.indexOf(active);
        if (i >= 0 && leaves.length > 1)
            leaves[(i + delta + leaves.length) % leaves.length].forceActiveFocus();
    }
    // Exchange the active pane with its neighbour in a direction; the keyboard stays with the same pane
    function swap(dir) {
        const o = active ? neighbour(active, dir) : null;
        if (!o)
            return;
        const a = find(active).node, b = find(o).node;
        const t = a.view;
        a.view = b.view;
        b.view = t;
        layout();
        active.forceActiveFocus();
    }
    function toggleZoom() {
        zoomed = zoomed === null && leaves.length > 1 ? active : null;
        layout();
        focusActive();
    }
    // The splits from the root down to a pane
    function pathTo(v) {
        const walk = (n, acc) => {
            if (n.view)
                return n.view === v ? acc : null;
            return walk(n.a, acc.concat([n])) || walk(n.b, acc.concat([n]));
        };
        return root ? walk(root, []) || [] : [];
    }
    // Move the nearest divider of the active pane on that axis: left and up move it towards the start, right and down
    // towards the end
    function resize(dir, step) {
        if (!active)
            return;
        const want = dir === "left" || dir === "right" ? "right" : "down";
        const s = pathTo(active).reverse().find(p => p.dir === want);
        const d = s ? dividers.find(x => x.node === s) : null;
        if (d)
            setRatio(d, d.at + (dir === "left" || dir === "up" ? -step : step));
    }
    // A divider dragged to a position (pixels from the view's left or top)
    function setRatio(d, pos) {
        const span = d.length - line;
        if (span <= 2 * smallest)
            return;
        const at = Math.max(smallest, Math.min(span - smallest, pos - d.origin));
        d.node.ratio = at / span;
        layout();
    }

    // The pane under a point of the view, and the side of it the point is nearest to ("middle" in its centre, when
    // `middle` allows it): { view, side }, null when none
    function paneAt(x, y, middle) {
        for (const v of leaves) {
            const inset = v.inset || 0;
            if (!v.visible || x < v.x - inset || x >= v.x + v.width || y < v.y || y >= v.y + v.height)
                continue;
            const rx = (x - v.x + inset) / (v.width + inset), ry = (y - v.y) / v.height;
            if (middle && rx > 0.3 && rx < 0.7 && ry > 0.3 && ry < 0.7)
                return { view: v, side: "middle" };
            const d = { left: rx, right: 1 - rx, up: ry, down: 1 - ry };
            return { view: v, side: Object.keys(d).reduce((a, b) => d[b] < d[a] ? b : a) };
        }
        return null;
    }
    // The part of a pane a side stands for (in the view): its half, or all of it for "middle"
    function sideRect(v, side) {
        const inset = v.inset || 0, x = v.x - inset, w = v.width + inset, h = v.height;
        return side === "left" ? Qt.rect(x, v.y, w / 2, h) : side === "right" ? Qt.rect(x + w / 2, v.y, w / 2, h)
            : side === "up" ? Qt.rect(x, v.y, w, h / 2) : side === "down" ? Qt.rect(x, v.y + h / 2, w, h / 2) : Qt.rect(x, v.y, w, h);
    }

    // Place every leaf: the zoomed one alone, else the tree in the view's rectangle
    function layout() {
        if (!root)
            return;
        const ls = [], ds = [];
        const put = (v, x, y, w, h) => {
            const inset = insetOf ? insetOf(v, w) : 0;
            if (insetOf)
                v.inset = inset;
            v.x = x + inset;
            v.y = y;
            v.width = Math.max(1, w - inset);
            v.height = Math.max(1, h);
        };
        const place = (n, x, y, w, h) => {
            if (n.view) {
                ls.push(n.view);
                put(n.view, x, y, w, h);
                return;
            }
            const across = n.dir === "right";
            const length = across ? w : h;
            const first = Math.round((length - line) * n.ratio);
            if (across) {
                ds.push({ node: n, dir: n.dir, x: x + first, y: y, w: line, h: h, origin: x, length: w, at: x + first });
                place(n.a, x, y, first, h);
                place(n.b, x + first + line, y, w - first - line, h);
            } else {
                ds.push({ node: n, dir: n.dir, x: x, y: y + first, w: w, h: line, origin: y, length: h, at: y + first });
                place(n.a, x, y, w, first);
                place(n.b, x, y + first + line, w, h - first - line);
            }
        };
        place(root, 0, 0, width, height);
        const z = zoomed !== null && ls.indexOf(zoomed) >= 0 ? zoomed : null;
        if (z)
            put(z, 0, 0, width, height);
        for (const v of ls) {
            const on = shown && (z === null || v === z);
            v.visible = on;
            if (typeof v.setShown === "function")
                v.setShown(on);
            v.opacity = ls.length > 1 && z === null && v !== active ? dimmed : 1;
        }
        // Only when the panes changed: a new array each time is a change that bindings on it would answer with a new
        // layout (a binding loop)
        if (leaves.length !== ls.length || ls.some((v, i) => leaves[i] !== v))
            leaves = ls;
        dividers = z ? [] : ds;
        dividerCount = dividers.length;
    }
}
