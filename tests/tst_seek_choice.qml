// FiliSeekBar, FiliChoiceRow and FiliChoiceCard (headless).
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
    property real sought: -1
    property int chosen: 0
    FiliSeekBar { id: bar; width: 200; value: 0.25; onSeek: v => root.sought = v }
    FiliChoiceRow { id: row; y: 40; width: 200; label: "Playlist"; onClicked: root.chosen++ }
    property int carded: 0
    FiliChoiceCard { id: card; y: 80; width: 200; label: "Medium"; text: "A sentence long enough to wrap on two lines at least"; onClicked: root.carded++ }

    TestCase {
        name: "SeekChoice"
        when: windowShown
        function test_seek_on_release() {
            root.sought = -1;
            mousePress(bar, 100, 9);
            compare(bar.drag, 0.5);
            compare(bar.fraction, 0.5, "the pointer wins over the value while dragging");
            compare(root.sought, -1, "nothing is sent before the release");
            mouseRelease(bar, 150, 9);
            compare(bar.drag, -1);
            verify(root.sought >= 0.5);
        }
        function test_loading_does_not_seek() {
            bar.loading = true;
            root.sought = -1;
            mouseClick(bar, 100, 9);
            compare(root.sought, -1);
            bar.loading = false;
        }
        function test_choice_card() {
            root.carded = 0;
            verify(card.height > 2 * 16, "the sentence wraps and the card grows with it");
            mouseClick(card);
            compare(root.carded, 1);
            card.enabledState = false;
            mouseClick(card);
            compare(root.carded, 1, "a greyed card does not answer");
            card.enabledState = true;
        }
        function test_choice_row() {
            root.chosen = 0;
            mouseClick(row);
            compare(root.chosen, 1);
        }
    }
}
