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
            grid.removeColumn(0);
            compare(grid.parse(ed.written[2]).head, ["Qty"]);
            grid.removeRow(2);
            compare(grid.parse(ed.written[3]).rows.length, 1);
            grid.removeRow(0);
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
    }
}
