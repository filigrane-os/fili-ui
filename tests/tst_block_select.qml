import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    width: 600
    height: 400
    Flickable {
        id: fl
        anchors.fill: parent
        contentHeight: edit.height
        TextEdit {
            id: edit
            width: 580
            readOnly: true
            selectByMouse: true
            font.family: "monospace"
            font.pixelSize: 14
            text: "10:01 INFO alpha one\n10:02 WARN beta two\n10:03 INFO gamma three\n10:04 INFO delta four"
        }
    }
    FiliBlockSelect { id: block; target: edit; flick: fl }
    TextEdit { id: sink; y: 300; width: 500; height: 80 }

    TestCase {
        name: "blockSelect"
        when: windowShown
        function colX(c) { return edit.positionToRectangle(c).x; }
        function test_ctrl_drag_selects_a_column() {
            const lh = edit.positionToRectangle(0).height;
            // columns 6..10 ("INFO " / "WARN "), lines 1-3
            const x0 = colX(6) + 1, x1 = colX(10) + 1;
            mouseDrag(edit, x0, lh * 0.5, x1 - x0, lh * 2, Qt.LeftButton, Qt.ControlModifier);
            compare(block.text, "INFO\nWARN\nINFO");
            compare(edit.selectedText, "", "the TextEdit's own selection is not used");
            verify(block.copy());
            sink.text = "";
            sink.paste();
            compare(sink.text, "INFO\nWARN\nINFO");
        }
        function test_plain_drag_is_the_usual_selection() {
            block.clear();
            const lh = edit.positionToRectangle(0).height;
            mouseDrag(edit, colX(6) + 1, lh * 0.5, colX(10) - colX(6), lh, Qt.LeftButton);
            verify(edit.selectedText.length > 4, edit.selectedText);
            compare(block.active, false);
        }
        function test_click_clears() {
            block.selectRect(0, 0, 40, 30);
            verify(block.active);
            mouseClick(edit, 100, 5);
            compare(block.active, false);
        }
    }
}
