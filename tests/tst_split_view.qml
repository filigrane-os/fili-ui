// FiliSplitView, FiliSplitDividers, FiliPaneTools, FiliPaneDrop (headless).
import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    readonly property bool kitReady: { FiliHost.backend = backend; return true; }
    width: 800
    height: 600
    QtObject {
        id: backend
        property bool light: false
        property string accent: "default"
        property int settingsRev: 0
        property bool keyNav: false
        function themeJson() {
            const x = new XMLHttpRequest();
            x.open("GET", Qt.resolvedUrl("../demo/theme.json"), false);
            x.send();
            return x.responseText;
        }
    }
    Component {
        id: paneComponent
        Rectangle {
            property string label: ""
            property int shownCalls: 0
            function setShown(on) { shownCalls++ }
            color: "grey"
        }
    }
    Component { id: splitComponent; FiliSplitView { width: 800; height: 600 } }
    Item {
        id: stack
        width: 800
        height: 600
        FiliSplitView { id: one; anchors.fill: parent }
        FiliSplitView { id: two; anchors.fill: parent; shown: false }
    }
    FiliSplitDividers { id: lines; anchors.fill: stack; view: one }
    FiliPaneDrop { id: drop; anchors.fill: stack; view: one }
    FiliPaneTools { id: tools; x: 600; y: 10 }
    SignalSpy { id: splitSpy; target: tools; signalName: "splitRequested" }
    SignalSpy { id: closeSpy; target: tools; signalName: "closeRequested" }
    SignalSpy { id: movedSpy; target: lines; signalName: "moved" }

    TestCase {
        name: "SplitView"
        when: windowShown
        function pane(label, view) { return (view || one).create(paneComponent, { label: label }); }
        function init() {
            for (const v of [one, two]) {
                for (const p of v.views(v.root))
                    p.destroy();
                v.root = null;
                v.active = null;
                v.zoomed = null;
                v.leaves = [];
                v.dividers = [];
                v.dividerCount = 0;
            }
            drop.target = null;
            splitSpy.clear();
            movedSpy.clear();
        }
        function test_panes_share_the_view_and_the_new_one_has_the_keyboard() {
            const a = one.start(pane("a"));
            const b = one.insert(pane("b"), "right");
            compare(one.leaves.length, 2);
            compare(one.active, b);
            compare(one.dividerCount, 1);
            compare(a.x, 0);
            verify(b.x > 390 && b.x < 410);
            compare(a.width + one.line + b.width, 800);
            compare(a.opacity, one.dimmed);
            compare(b.opacity, 1);
        }
        function test_graft_on_a_side_puts_the_pane_before_or_after() {
            const a = one.start(pane("a"));
            const b = one.insert(pane("b"), "right");
            verify(one.take(b));
            one.graft({ view: b }, a, "up");
            compare(one.root.dir, "down");
            compare(one.leaves[0], b);
            compare(b.y, 0);
            verify(a.y > 290);
        }
        function test_swap_exchanges_places() {
            const a = one.start(pane("a"));
            const b = one.insert(pane("b"), "right");
            one.swapViews(a, b);
            compare(one.leaves[0], b);
            compare(one.active, a);
        }
        function test_take_collapses_the_split_and_the_last_pane_stays() {
            const a = one.start(pane("a"));
            const b = one.insert(pane("b"), "down");
            verify(one.take(b));
            compare(one.leaves.length, 1);
            compare(one.root.view, a);
            compare(a.height, 600);
            verify(!one.take(a));
            b.destroy();
        }
        function test_a_pane_moved_to_another_view_outlives_the_one_it_left() {
            const a = one.start(pane("a"));
            const b = one.insert(pane("b"), "right");
            const other = splitComponent.createObject(stack);
            const c = other.start(pane("c", other));
            const gone = other.create(paneComponent, { label: "gone" });
            const root = other.root;
            other.root = null;
            one.graft(root, a, "left");
            verify(c.parent === one);
            other.root = { view: gone };
            other.destroy();
            wait(0);
            compare(one.leaves.length, 3);
            compare(c.label, "c");
            compare(one.views(one.root).indexOf(c), 0);
        }
        function test_a_hidden_view_hides_its_panes() {
            const c = two.start(pane("c", two));
            verify(!c.visible);
            verify(c.shownCalls > 0);
        }
        function test_zoom_shows_one_pane_alone_without_dividers() {
            const a = one.start(pane("a"));
            one.insert(pane("b"), "right");
            one.toggleZoom();
            compare(one.zoomed, one.active);
            compare(one.dividerCount, 0);
            compare(one.active.width, 800);
            verify(!a.visible);
        }
        function test_pane_at_a_point_and_the_side_nearest() {
            const a = one.start(pane("a"));
            one.insert(pane("b"), "right");
            const t = one.paneAt(20, 300, true);
            compare(t.view, a);
            compare(t.side, "left");
            compare(one.paneAt(200, 300, true).side, "middle");
            compare(one.paneAt(200, 300, false).side !== "middle", true);
            compare(one.sideRect(a, "up").height, 300);
        }
        function test_describe_and_restore_keep_the_tree() {
            one.start(pane("a"));
            one.insert(pane("b"), "down");
            const saved = one.saveTree((v, act) => ({ label: v.label, active: act }));
            compare(saved.dir, "down");
            compare(saved.b.active, true);
            two.loadTree(saved, n => pane(n.label, two));
            compare(two.leaves.length, 2);
            compare(two.active.label, "b");
        }
        function test_resize_moves_the_divider_and_keeps_the_smallest() {
            one.start(pane("a"));
            const b = one.insert(pane("b"), "right");
            one.resize("left", 100);
            verify(Math.abs(b.x - 300) < 3);
            one.resize("left", 1000);
            verify(one.leaves[0].width >= one.smallest);
        }
        function test_divider_drag_and_double_click() {
            one.start(pane("a"));
            one.insert(pane("b"), "right");
            wait(0);
            const d = one.dividers[0];
            mouseDrag(lines, d.x + 1, 300, -200, 0);
            verify(one.root.ratio < 0.3);
            verify(movedSpy.count >= 1);
            mouseDoubleClickSequence(lines, one.dividers[0].x + 1, 300);
            compare(one.root.ratio, 0.5);
        }
        function test_drop_preview_is_the_targeted_half() {
            const a = one.start(pane("a"));
            one.insert(pane("b"), "right");
            drop.target = { kind: "pane", view: a, side: "down" };
            const r = drop.children[0];
            verify(r.visible);
            verify(r.y > 290);
            drop.target = { kind: "window" };
            verify(!r.visible);
        }
        function test_tools_split_and_grip_drag() {
            mouseClick(tools, 4 + 14, 14);
            compare(splitSpy.count, 1);
            compare(splitSpy.signalArguments[0][0], "right");
            const moved = [];
            const f = (x, y) => moved.push(x);
            tools.dragMoved.connect(f);
            const gx = tools.width - 4 - 28 - 4 - 12;
            mousePress(tools, gx, 14);
            mouseMove(tools, gx + 2, 14);
            compare(moved.length, 0);
            mouseMove(tools, gx + 40, 14);
            mouseMove(tools, gx + 60, 14);
            verify(moved.length > 0);
            verify(tools.dragging);
            mouseRelease(tools, gx + 60, 14);
            tools.dragMoved.disconnect(f);
        }
        function test_tools_close() {
            tools.closable = true;
            const w = tools.width;
            mouseClick(tools, w - 4 - 14, 14);
            compare(closeSpy.count, 1);
            tools.closable = false;
            tryVerify(() => tools.width < w);
            tools.closable = true;
            tryCompare(tools, "width", w);
        }
    }
}
