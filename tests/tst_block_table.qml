import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    width: 600
    height: 400

    // The part of the block editor a table talks to
    Item {
        id: ed
        property int bodySize: 15
        property var model: ({ count: 3 })
        property var written: []
        property var picked: null
        function editTable(i, text) { written.push(text); }
        function openTableMenu(at, entries, run) { picked = { entries: entries, run: run }; }
        function focusBlockAtX(i, x, last) {}
        property string clip: ""
        function copyPlain(t) { clip = t; }
        function plainClipboard() { return clip; }
        function removeTable(i) {}
        function selectBlocks(a, b) {}
    }
    FiliBlockTable {
        id: grid
        width: 560
        editor: ed
        blockIndex: 1
        source: "| Name | Qty |\n| :--- | ---: |\n| apple | 3 |\n| pear | 12 |"
    }

    TestCase {
        name: "blockTable"
        when: windowShown
        function init() { ed.written = []; ed.picked = null; }
        function test_reads_the_cells() {
            verify(grid.valid);
            compare(grid.cols, 2);
            compare(grid.nrows, 3);
            compare(grid.table.align, ["left", "right"]);
            compare(grid.cellText(2, 0), "pear");
        }
        function test_untouched_table_is_not_rewritten() {
            grid.setCell(1, 0, "apple");
            compare(ed.written.length, 0);
        }
        function test_edit_writes_an_aligned_table() {
            grid.setCell(1, 1, "30");
            compare(ed.written.length, 1);
            compare(ed.written[0], "| Name  | Qty |\n| :---- | --: |\n| apple | 30  |\n| pear  | 12  |");
        }
        function test_a_pipe_is_escaped() {
            grid.setCell(0, 0, "a|b");
            verify(ed.written[0].indexOf("a\\|b") > 0, ed.written[0]);
            compare(grid.parse(ed.written[0]).head[0], "a\\|b");
        }
        function test_rows_and_columns() {
            grid.addRow(1);
            compare(grid.parse(ed.written[0]).rows.length, 3);
            compare(grid.parse(ed.written[0]).rows[1], ["", ""]);
            grid.addColumn(1);
            compare(grid.parse(ed.written[1]).head.length, 3);
            grid.removeColumns(0, 0);
            compare(grid.parse(ed.written[2]).head, ["Qty"]);
            grid.removeRows(2, 2);
            compare(grid.parse(ed.written[3]).rows.length, 1);
            grid.removeRows(0, 0);
            compare(ed.written.length, 4, "the header stays");
        }
        function test_alignment_through_the_menu() {
            grid.openMenu(1, 0, Qt.point(10, 10));
            verify(ed.picked !== null);
            ed.picked.run("align-center");
            compare(grid.parse(ed.written[0]).align[0], "center");
            // The menu was opened on a left aligned column: choosing "left" again turns the alignment off
            ed.picked.run("align-left");
            compare(grid.parse(ed.written[1]).align[0], "")
        }
        function test_a_title_underline_is_not_a_table() {
            compare(grid.parse("Title\n-----"), null);
            compare(grid.parse("a | b\nno rule"), null);
        }
        function test_tab_moves_and_the_last_cell_adds_a_row() {
            grid.focusCell(2, 1);
            keyClick(Qt.Key_Tab);
            wait(50);
            compare(ed.written.length, 1);
            compare(grid.parse(ed.written[0]).rows.length, 3);
        }
        function last() { return grid.parse(ed.written[ed.written.length - 1]); }
        function test_merge_joins_the_texts_and_is_written_in_a_comment() {
            grid.merge({ r0: 1, c0: 0, r1: 1, c1: 1 });
            verify(ed.written[0].startsWith("<!-- fili: merge=A2:B2 -->\n|"), ed.written[0]);
            compare(last().rows[0], ["apple 3", ""]);
            compare(last().merges, [{ r: 1, c: 0, h: 1, w: 2 }]);
        }
        function test_fill_is_written_in_the_comment() {
            grid.setFill({ r0: 1, c0: 0, r1: 2, c1: 0 }, "yellow");
            verify(ed.written[0].startsWith("<!-- fili: fill.yellow=A2,A3 -->\n|"), ed.written[0]);
            compare(last().fills, { A2: "yellow", A3: "yellow" });
        }
        function test_merges_and_fills_follow_rows_and_columns() {
            const before = grid.source;
            grid.source = "<!-- fili: merge=A2:B2 fill.red=A3 -->\n| a | b |\n| - | - |\n| x |  |\n| y | z |";
            grid.addRow(0);
            compare(last().merges, [{ r: 2, c: 0, h: 1, w: 2 }]);
            compare(last().fills, { A4: "red" });
            grid.addColumn(1);
            compare(last().merges, [{ r: 1, c: 0, h: 1, w: 3 }]);
            grid.removeColumns(0, 0);
            compare(last().merges, []);
            compare(last().rows[0], ["x"]);
            grid.source = before;
        }
        function test_other_keys_are_kept_and_widths_follow_their_column() {
            const before = grid.source;
            grid.source = "<!-- a note -->\n<!-- fili: .boxed x-mine=\"a b\" cols=40%,auto -->\n\n<!-- fili: fill.#ffcc00=A2:B2 fill.teal=A1 -->\n| a | b |\n| - | - |\n| x | y |";
            compare(grid.table.fills, { A2: "#ffcc00", B2: "#ffcc00" });
            grid.moveColumn(0, 1);
            compare(ed.written[0].split("\n").slice(0, 2), ["<!-- a note -->",
                "<!-- fili: .boxed cols=auto,40% fill.#ffcc00=A2,B2 x-mine=\"a b\" fill.teal=A1 -->"]);
            grid.source = ed.written[0];
            grid.addColumn(1);
            compare(last().widths, ["auto", "auto", "40%"]);
            grid.source = before;
        }
        function test_selection_holds_whole_merged_cells() {
            const before = grid.source;
            grid.source = "<!-- fili: merge=A2:B2 -->\n| a | b |\n| - | - |\n| x |  |\n| y | z |";
            compare(grid.boxOf({ r: 2, c: 0, r2: 1, c2: 0 }), { r0: 1, c0: 0, r1: 2, c1: 1 });
            grid.source = before;
        }
        function test_sort_move_copy_paste() {
            grid.sortBy(1, true);
            compare(last().rows[0], ["pear", "12"]);
            grid.moveColumn(0, 1);
            compare(last().head, ["Qty", "Name"]);
            grid.copyCells({ r0: 1, c0: 0, r1: 2, c1: 1 });
            compare(ed.clip, "apple\t3\npear\t12");
            grid.pasteCells(2, 1, "k\tv");
            compare(last().head.length, 3);
            compare(last().rows[1], ["pear", "k", "v"]);
        }
        function test_menu_offers_the_commands() {
            grid.openMenu(1, 0, Qt.point(0, 0));
            const ids = ed.picked.entries.map(e => e.id);
            for (const id of ["merge", "fill", "row-delete", "col-delete", "table-delete"])
                verify(ids.indexOf(id) >= 0, id);
        }
        // The pointer on a cell of the grid (the first handle is 12 wide and 12 high)
        function at(r, c) { return Qt.point(12 + grid.colWidth * (c + 0.5), 12 + grid.lineTop(r) + grid.lineHeight(r) / 2); }
        function test_pointer_selects_and_opens_the_menu() {
            wait(50);
            const a = at(1, 0), b = at(2, 1);
            mousePress(grid, a.x, a.y);
            mouseMove(grid, b.x, b.y);
            mouseRelease(grid, b.x, b.y);
            compare(grid.box, { r0: 1, c0: 0, r1: 2, c1: 1 });
            mouseClick(grid, b.x, b.y, Qt.RightButton);
            verify(ed.picked !== null);
            ed.picked.run("fill:green");
            compare(Object.keys(last().fills).length, 4);
            mouseClick(grid, a.x, a.y);
            compare(grid.selection, null);
            mouseClick(grid, b.x, b.y, Qt.LeftButton, Qt.ShiftModifier);
            wait(50);
            compare(grid.box, { r0: 1, c0: 0, r1: 2, c1: 1 });
        }
        function test_keys_select_cells() {
            grid.focusCell(1, 0);
            keyClick(Qt.Key_Escape);
            keyClick(Qt.Key_Right, Qt.ShiftModifier);
            compare(grid.box, { r0: 1, c0: 0, r1: 1, c1: 1 });
            keyClick(Qt.Key_Delete);
            compare(last().rows[0], ["", ""]);
        }
        function test_row_handle_deletes_the_row() {
            wait(50);
            mouseClick(grid, 6, 12 + grid.lineTop(1) + 15);
            ed.picked.run("row-delete");
            compare(last().rows, [["pear", "12"]]);
        }
    }
}
