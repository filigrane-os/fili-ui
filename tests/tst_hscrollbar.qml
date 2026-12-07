// FiliHScrollBar (headless).
import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    readonly property bool kitReady: { FiliHost.backend = backend; return true; }
    width: 400
    height: 200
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
    Flickable { id: view; width: 100; height: 50; contentWidth: 500 }
    // Wider than the view, as beside the columns that stay on screen
    FiliHScrollBar { id: bar; y: 60; width: 300; flick: view; step: 100 }

    TestCase {
        name: "HScrollBar"
        when: windowShown
        function init() {
            view.contentWidth = 500;
            view.contentX = 0;
        }
        function test_handle_is_the_share_on_screen() {
            compare(bar.thumbWidth, 300 * 300 / 700);
        }
        function test_click_in_the_track_moves_by_one_step() {
            mouseClick(bar, 290, 7);
            compare(view.contentX, 100);
            view.contentX = 400;
            mouseClick(bar, 5, 7);
            compare(view.contentX, 300);
        }
        function test_drag_stops_at_the_ends() {
            mouseDrag(bar, 20, 7, 600, 0);
            compare(view.contentX, 400);
            mouseDrag(bar, 280, 7, -600, 0);
            compare(view.contentX, 0);
        }
        function test_nothing_to_scroll_takes_no_room() {
            view.contentWidth = 80;
            verify(!bar.visible);
            compare(bar.height, 0);
        }
    }
}
