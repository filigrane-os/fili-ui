// FiliIconPicker (every icon, search, grid) and the compact tabs of FiliTabBar (headless).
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
    FiliIcon { id: probe; visible: false }
    FiliTabBar {
        id: tabs
        y: 300
        width: 600
        model: [{ label: "Projects", icon: "folder", compact: true, closable: false }, { label: "Music", compact: true }, "Downloads", "Pictures"]
    }
    SignalSpy { id: orderSpy; target: tabs; signalName: "reordered" }
    SignalSpy { id: tabSpy; target: tabs; signalName: "tabClicked" }
    FiliIconPicker { id: picker }
    SignalSpy { id: pickedSpy; target: picker; signalName: "picked" }

    TestCase {
        name: "IconPicker"
        when: windowShown
        function init() { pickedSpy.clear(); orderSpy.clear(); tabSpy.clear(); picker.close(); }
        function tabItem(i) { return tabs.children[0].children[i]; }
        function tabCenter(i) { const t = tabItem(i); return t.mapToItem(root, t.width / 2, t.height / 2); }
        function labelOf(t) {
            for (const c of t.children)
                if (c.text === tabs.labelOf(t.modelData) && c.elide === Text.ElideRight)
                    return c;
            return null;
        }

        function test_the_picker_lists_every_icon_of_the_kit() {
            const all = Object.keys(probe.paths);
            verify(all.length > 100);
            compare(picker.names.length, all.length, "every icon, not a short list");
            picker.open(10, 10, "folder");
            verify(picker.visible);
            compare(picker.shown.length, all.length);
            compare(picker.shown[picker.highlighted], "folder", "the icon of the item is the one highlighted");
        }
        function test_typing_filters_by_name() {
            picker.open(10, 10, "");
            keyClick("f"); keyClick("o"); keyClick("l"); keyClick("d");
            verify(picker.shown.length > 0);
            verify(picker.shown.length < picker.names.length);
            verify(picker.shown.every(n => n.indexOf("fold") >= 0));
            keyClick(Qt.Key_Return);
            compare(pickedSpy.count, 1);
            compare(pickedSpy.signalArguments[0][0], picker.shown[0]);
            verify(!picker.visible, "taking an icon closes the picker");
        }
        function test_several_words_all_match() {
            picker.open(10, 10, "");
            for (const ch of "folder plus")
                keyClick(ch === " " ? Qt.Key_Space : ch);
            verify(picker.shown.indexOf("folder-plus") >= 0);
            verify(picker.shown.every(n => n.indexOf("folder") >= 0 && n.indexOf("plus") >= 0));
        }
        function test_nothing_found_takes_nothing() {
            picker.open(10, 10, "");
            for (const ch of "zzzz")
                keyClick(ch);
            compare(picker.shown.length, 0);
            keyClick(Qt.Key_Return);
            compare(pickedSpy.count, 0);
        }
        function test_arrows_move_in_the_grid() {
            picker.open(10, 10, picker.names[0]);
            compare(picker.highlighted, 0);
            keyClick(Qt.Key_Down);
            compare(picker.highlighted, picker.columns, "Down: one row");
            keyClick(Qt.Key_Right);
            compare(picker.highlighted, picker.columns + 1);
            keyClick(Qt.Key_Up);
            compare(picker.highlighted, 1);
            keyClick(Qt.Key_Return);
            compare(pickedSpy.signalArguments[0][0], picker.names[1]);
        }
        function test_the_grid_scrolls_and_clicks_pick() {
            picker.open(10, 10, "");
            // The last icon is far below the first rows: the grid scrolls to it
            picker.move(1);
            picker.move(picker.names.length);
            compare(picker.highlighted, picker.names.length - 1);
            picker.highlighted = 0;
            picker.open(10, 10, "");
            waitForRendering(picker);
            // The first cell is under the search field, at the top left of the grid
            mouseClick(picker, 10 + FiliTheme.space2 + 16, 10 + FiliTheme.space2 + 28 + FiliTheme.space2 + 16);
            compare(pickedSpy.count, 1);
            compare(pickedSpy.signalArguments[0][0], picker.names[0]);
        }
        function test_default_icon_and_escape() {
            picker.open(10, 10, "folder");
            picker.take("");
            compare(pickedSpy.signalArguments[0][0], "", "Default Icon: back to the item's own icon");
            picker.open(10, 10, "folder");
            keyClick(Qt.Key_Escape);
            verify(!picker.visible);
            compare(pickedSpy.count, 1);
        }

        function test_compact_tabs_are_only_their_icon() {
            waitForRendering(tabs);
            compare(tabItem(0).width, tabs.compactWidth);
            compare(tabItem(1).width, tabs.compactWidth);
            compare(tabItem(2).width, tabs.tabWidth);
            verify(tabs.tabWidth > tabs.compactWidth, "the room left goes to the other tabs");
            const hidden = labelOf(tabItem(0));
            verify(hidden === null || !hidden.visible, "no label shown on a compact tab");
            verify(labelOf(tabItem(2)) !== null && labelOf(tabItem(2)).visible);
            // The row ends where the last tab ends
            compare(tabs.leftOf(tabs.count), 2 * (tabs.compactWidth + FiliTheme.borderWidth) + 2 * tabs.slot);
            compare(tabs.contentWidth, tabs.leftOf(tabs.count));
        }
        function test_compact_tabs_index_and_click() {
            const c1 = tabCenter(1), c2 = tabCenter(2);
            compare(tabs.indexAt(c1.x, c1.y), 1);
            compare(tabs.indexAt(c2.x, c2.y), 2);
            mouseClick(root, c1.x, c1.y);
            compare(tabSpy.signalArguments[0][0], 1);
        }
        function test_a_compact_tab_moves_among_the_compact_ones() {
            const c0 = tabCenter(0), c1 = tabCenter(1);
            mousePress(root, c0.x, c0.y);
            mouseMove(root, c0.x + 10, c0.y);
            mouseMove(root, c1.x, c1.y);
            compare(tabs.dragTo, 1);
            compare(tabs.shiftOf(1), -(tabs.compactWidth + FiliTheme.borderWidth), "the tab passed shifts by the width of the compact one");
            mouseRelease(root, c1.x, c1.y);
            compare(orderSpy.count, 1);
            compare(orderSpy.signalArguments[0][1], 1);
        }
        function test_a_wide_tab_moves_past_compact_ones() {
            // Its left edge brought to where the second compact tab starts: before that tab's middle
            const c3 = tabCenter(3), to = c3.x - tabs.leftOf(3) + tabs.leftOf(1);
            mousePress(root, c3.x, c3.y);
            mouseMove(root, c3.x - 10, c3.y);
            mouseMove(root, to, c3.y);
            compare(tabs.dragTo, 1);
            mouseRelease(root, to, c3.y);
            compare(orderSpy.signalArguments[0][0], 3);
            compare(orderSpy.signalArguments[0][1], 1);
        }
        function test_tabs_without_compact_keep_equal_widths() {
            compare(tabs.placeOf(2, tabs.slot), 3, "past the middle of the next tab");
            compare(tabs.placeOf(2, tabs.slot / 4), 2, "not past it");
        }
    }
}
