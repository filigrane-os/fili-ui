// The columns of a note (Fili Layout, `<!-- fili: begin columns=2 -->`), for FiliBlockEditor: which blocks are in which
// column, and where each one is drawn. The blocks stay in one list, in the order they are read; those of a region run beside
// each other when the page is wide enough, else one under the other.
//
// The list stacks its rows. A row beside another one is drawn higher than the list puts it (`cells[uid].shift`) and takes
// only the height it adds to the region (`slot`), so that the whole is as high as the longest column.
import QtQuick
import Fili.UI

QtObject {
    id: columns
    property var editor
    property var blocks
    property var view

    readonly property int most: 4
    // Room for the handle of the blocks of the next column
    readonly property int gap: 52
    // Narrower than this, the columns are stacked
    readonly property int least: 140
    property int seq: 0

    // uid -> { x, w, shift, slot, rel, first, last, alone } of the blocks drawn beside others
    property var cells: ({})
    // The regions drawn side by side: { from, to, count, w, height }
    property var regions: []
    property real tallest: 0
    property var heights: ({})

    // ---- Places --------------------------------------------------------------------------------------------
    readonly property var outside: ({ region: 0, col: 0, keys: "" })
    function place(i) {
        if (i < 0 || i >= blocks.count)
            return outside;
        const b = blocks.get(i);
        return b.region > 0 ? { region: b.region, col: b.col, keys: b.keys } : outside;
    }
    function put(i, p) {
        const b = blocks.get(i);
        for (const k of ["region", "col", "keys"])
            if (b[k] !== p[k])
                blocks.setProperty(i, k, p[k]);
    }
    // The blocks i and j are in the same column, or both in none
    function together(i, j) {
        if (i < 0 || j < 0 || i >= blocks.count || j >= blocks.count)
            return false;
        const a = blocks.get(i), b = blocks.get(j);
        return Math.max(0, a.region) === Math.max(0, b.region) && (a.region <= 0 || a.col === b.col);
    }
    // The first and the last block of the region of i
    function span(i) {
        const r = blocks.get(i).region;
        let from = i, to = i;
        while (from > 0 && blocks.get(from - 1).region === r)
            from--;
        while (to + 1 < blocks.count && blocks.get(to + 1).region === r)
            to++;
        return { from: from, to: to };
    }
    function count(i) {
        return i >= 0 && i < blocks.count && blocks.get(i).region > 0 ? blocks.get(span(i).to).col + 1 : 1;
    }
    // The blocks from..to hold whole regions, or none: they keep their columns where they go
    function whole(from, to) {
        for (const i of [from, to])
            if (blocks.get(i).region > 0) {
                const s = span(i);
                if (s.from < from || s.to > to)
                    return false;
            }
        return true;
    }
    function wanted(keys) {
        const m = keys.match(/(?:^|\s)columns=(\d+)/);
        return m ? Math.max(1, Math.min(most, parseInt(m[1]))) : 1;
    }
    function asking(keys, n) {
        return /(^|\s)columns=\S*/.test(keys) ? keys.replace(/(^|\s)columns=\S*/, "$1columns=" + n) : ("columns=" + n + " " + keys).trim();
    }
    // Blocks read from Markdown, or copied: regions of their own, and a paragraph in the columns without anything
    function adopt(list) {
        const out = [];
        for (let k = 0; k < list.length;) {
            if (!(list[k].region > 0)) {
                out.push(list[k++]);
                continue;
            }
            const r = list[k].region, keys = list[k].keys, n = wanted(keys), id = ++seq;
            const own = [];
            for (; k < list.length && list[k].region === r; k++)
                own.push(list[k]);
            for (let c = 0; c < n; c++) {
                const mine = own.filter(b => b.col === c);
                for (const b of mine.length > 0 ? mine : [editor.blank("para")])
                    out.push(Object.assign({}, b, { region: id, col: c, keys: keys }));
            }
        }
        return out;
    }
    // After a change: a new block is where the one before it is, a column without blocks is gone, and so is a region of
    // one column
    function settle() {
        const seen = {};
        for (let i = 0; i < blocks.count; i++)
            if (blocks.get(i).region < 0)
                put(i, blocks.get(i).kind === "front" ? outside : place(i - 1));
        for (let i = 0; i < blocks.count;) {
            const r = blocks.get(i).region;
            if (r <= 0) {
                i++;
                continue;
            }
            const to = span(i).to, cols = [];
            for (let j = i, c = -1, was = -1; j <= to; j++) {
                const own = blocks.get(j).col;
                if (own !== was)
                    c = Math.min(most - 1, c + 1);
                was = own;
                cols.push(c);
            }
            const n = cols[cols.length - 1] + 1, keys = asking(blocks.get(i).keys, n), id = seen[r] ? ++seq : r;
            seen[r] = true;
            for (let j = i; j <= to; j++)
                put(j, n > 1 ? { region: id, col: cols[j - i], keys: keys } : outside);
            i = to + 1;
        }
        arrange();
    }

    // ---- Changes -------------------------------------------------------------------------------------------
    // The block i becomes n columns, or its region gets n of them
    function make(i, n) {
        if (blocks.get(i).region > 0) {
            const s = span(i), p = place(s.to);
            for (let c = p.col + 1, at = s.to + 1; c < Math.min(n, most); c++, at++)
                insert(at, { region: p.region, col: c, keys: p.keys });
            editor.changed("struct", i);
            editor.focusBlock(i, 0);
            return;
        }
        const id = ++seq;
        blocks.remove(i);
        for (let c = 0; c < n; c++)
            insert(i + c, { region: id, col: c, keys: "columns=" + n });
        // Somewhere to go on writing under them
        if (i + n === blocks.count)
            insert(i + n, outside);
        editor.changed("struct", i);
        editor.focusBlock(i, 0);
    }
    function insert(at, p) {
        blocks.insert(at, Object.assign(editor.blank("para"), p));
    }
    function add(i) {
        if (count(i) >= most)
            return;
        const s = span(i), p = place(s.to);
        insert(s.to + 1, { region: p.region, col: p.col + 1, keys: p.keys });
        editor.changed("struct", s.to + 1);
        editor.focusBlock(s.to + 1, 0);
    }
    // The blocks of the region one under the other; the columns without anything leave nothing
    function dissolve(i) {
        const s = span(i);
        let left = s.to - s.from + 1;
        for (let j = s.to; j >= s.from; j--) {
            const b = blocks.get(j);
            const empty = b.kind === "para" && b.text === "" && !together(j, j - 1) && !together(j, j + 1);
            if (empty && left > 1) {
                blocks.remove(j);
                left--;
            }
        }
        for (let j = s.from; j < s.from + left; j++)
            put(j, outside);
        editor.changed("struct", s.from);
        editor.selectBlocks(s.from, s.from + left - 1);
    }
    function canStandBeside(from, n, t) {
        return t >= 0 && t < blocks.count && !(t >= from && t < from + n) && blocks.get(t).kind !== "front" && count(t) < most;
    }
    // The blocks from..from+n become a column right of the one of the block t
    function moveBeside(from, n, t) {
        if (!canStandBeside(from, n, t))
            return;
        let to = t + 1, p;
        if (blocks.get(t).region > 0) {
            const q = place(t), end = span(t).to;
            while (to <= end && blocks.get(to).col === q.col)
                to++;
            for (let j = to; j <= end; j++)
                blocks.setProperty(j, "col", blocks.get(j).col + 1);
            p = { region: q.region, col: q.col + 1, keys: q.keys };
        } else {
            p = { region: ++seq, col: 1, keys: "columns=2" };
            put(t, Object.assign({}, p, { col: 0 }));
        }
        for (let j = from; j < from + n; j++)
            put(j, p);
        const dest = to >= from && to <= from + n ? from : to > from ? to - n : to;
        if (dest !== from)
            blocks.move(from, dest, n);
        editor.changed("struct", dest);
        editor.selectBlocks(dest, dest + n - 1);
    }

    // ---- From one block to the next ------------------------------------------------------------------------
    // The block over (`up`) or under i as they are seen, near the abscissa x of the list; -1: none
    function next(i, up, x) {
        const j = up ? i - 1 : i + 1;
        if (cells[blocks.get(i).uid] && !together(i, j)) {
            const s = span(i);
            return up ? s.from - 1 : s.to + 1 < blocks.count ? s.to + 1 : -1;
        }
        if (j < 0 || j >= blocks.count)
            return -1;
        const cell = cells[blocks.get(j).uid];
        if (!cell || together(i, j))
            return j;
        const s = span(j), c = columnAt(x, s.from);
        const rows = [];
        for (let k = s.from; k <= s.to; k++)
            if (blocks.get(k).col === c)
                rows.push(k);
        return up ? rows[rows.length - 1] : rows[0];
    }

    // ---- Where they are drawn ------------------------------------------------------------------------------
    function arrange() {
        const made = {}, found = [], width = editor.columnWidth, left = editor.columnX, known = {};
        let high = 0;
        for (let i = 0; i < blocks.count;) {
            if (blocks.get(i).region <= 0) {
                i++;
                continue;
            }
            const to = span(i).to, n = blocks.get(to).col + 1, w = Math.floor((width - gap * (n - 1)) / n);
            if (w >= least) {
                // `end`: the bottom of the list so far, from the top of the region; `top`: of the column being filled
                let end = 0, top = 0;
                for (let j = i; j <= to; j++) {
                    const b = blocks.get(j), first = j === i || blocks.get(j - 1).col !== b.col;
                    if (first)
                        top = 0;
                    const row = view.itemAtIndex(j);
                    const h = row && row.model.uid === b.uid ? row.natural : heights[b.uid] || 30;
                    known[b.uid] = h;
                    const last = j === to || blocks.get(j + 1).col !== b.col;
                    const slot = Math.max(0, top + h - end);
                    made[b.uid] = { x: left + b.col * (w + gap), w: w, shift: top - end, slot: slot, rel: end, first: first, last: last, alone: first && last };
                    end += slot;
                    top += h;
                }
                found.push({ from: i, to: to, count: n, w: w, height: end });
                high = Math.max(high, end);
            }
            i = to + 1;
        }
        heights = known;
        if (JSON.stringify(found) !== JSON.stringify(regions))
            regions = found;
        if (JSON.stringify(made) !== JSON.stringify(cells))
            cells = made;
        tallest = high;
    }
    function columnAt(x, i) {
        const r = regions.find(r => i >= r.from && i <= r.to);
        // The handles, in the gap, are those of the column on their right
        return r ? Math.max(0, Math.min(r.count - 1, Math.floor((x - editor.columnX + gap - 6) / (r.w + gap)))) : 0;
    }
    // The block at a point of the content of the list, or -1
    function indexAt(x, y) {
        for (const r of regions) {
            let top = NaN;
            for (let j = r.from; j <= r.to && isNaN(top); j++) {
                const row = view.itemAtIndex(j), cell = cells[blocks.get(j).uid];
                if (row && cell)
                    top = row.y + row.clearance - cell.rel;
            }
            if (isNaN(top) || y < top || y >= top + r.height)
                continue;
            const c = columnAt(x, r.from);
            let at = r.from;
            for (let j = r.from; j <= r.to; j++) {
                const cell = cells[blocks.get(j).uid];
                if (blocks.get(j).col === c && (cell.first || y >= top + cell.rel + cell.shift))
                    at = j;
            }
            return at;
        }
        return view.indexAt(view.width / 2, y);
    }
    // Scrolls to the block i, the least
    function reveal(i) {
        if (blocks.get(i).region > 0)
            view.forceLayout();
        const row = view.itemAtIndex(i);
        if (!row || !cells[blocks.get(i).uid]) {
            view.positionViewAtIndex(i, ListView.Contain);
            return;
        }
        const top = row.drawnY, bottom = top + Math.min(row.natural, view.height);
        if (top < view.contentY)
            view.contentY = top;
        else if (bottom > view.contentY + view.height)
            view.contentY = bottom - view.height;
    }
}
