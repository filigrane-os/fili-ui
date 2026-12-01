import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    width: 400
    height: 100
    Flickable {
        id: fl
        anchors.fill: parent
        contentHeight: edit.height
        TextEdit {
            id: edit
            width: 380
            readOnly: true
            selectByMouse: true
            textFormat: TextEdit.RichText
            font.pixelSize: 14
            text: '<a href="https://x.org">link</a> text<br>' + Array(40).fill("line").join("<br>")
        }
    }
    FiliBlockSelect { id: block; target: edit; flick: fl }
    SignalSpy { id: linkSpy; target: edit; signalName: "linkActivated" }
    TestCase {
        name: "blockSelectScroll"
        when: windowShown
        function test_wheel_scrolls() {
            mouseWheel(fl, 50, 50, 0, -240);
            tryVerify(() => fl.contentY > 0);
            fl.contentY = 0;
        }
        function test_ctrl_click_link() {
            mouseClick(edit, 10, 8, Qt.LeftButton, Qt.ControlModifier);
            compare(linkSpy.count, 1);
            compare(linkSpy.signalArguments[0][0], "https://x.org");
        }
        function test_drag_to_bottom_scrolls() {
            mousePress(edit, 5, 5, Qt.LeftButton, Qt.ControlModifier);
            mouseMove(edit, 40, 40, -1, Qt.LeftButton, Qt.ControlModifier);
            mouseMove(edit, 40, 95, -1, Qt.LeftButton, Qt.ControlModifier);
            tryVerify(() => fl.contentY > 20);
            mouseRelease(edit, 40, 95, Qt.LeftButton, Qt.ControlModifier);
            verify(block.lines.length > 4, block.lines.length);
        }
    }
}
