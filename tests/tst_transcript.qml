// The Text view (FiliTranscript), the picking of items (FiliPicker, FiliPickBar), headless.
import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    readonly property bool kitReady: { FiliHost.backend = backend; return true; }
    width: 520
    height: 400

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
    FiliTranscript {
        id: tr
        width: 520
        height: 300
        entries: [
            { day: "Tuesday 2 December" },
            { who: "Anna", time: "10:32", text: "Hello <b>there</b> & welcome" },
            { who: "Paul", time: "10:33", text: "Hi\nsecond line" },
            { who: "Anna", time: "10:40", text: "Bye" }]
    }
    FiliPicker { id: picker }
    FiliPickBar { id: bar; y: 320; width: 520; count: picker.count }
    SignalSpy { id: copySpy; target: bar; signalName: "copyRequested" }
    SignalSpy { id: cancelSpy; target: bar; signalName: "cancelled" }
    SignalSpy { id: earlierSpy; target: tr; signalName: "loadEarlier" }

    TestCase {
        name: "transcript"
        when: windowShown

        function init() { picker.clear(); copySpy.clear(); cancelSpy.clear(); earlierSpy.clear(); tr.limit = 500; tr.more = false; tr.clearSelection(); }
        function test_the_entries_are_one_text() {
            wait(150);
            const h = tr.build();
            verify(h.indexOf("Tuesday 2 December") >= 0);
            verify(h.indexOf("10:32") >= 0 && h.indexOf("<b>Anna</b>") >= 0);
            verify(h.indexOf("&lt;b&gt;there&lt;/b&gt; &amp; welcome") >= 0, "the text of a message is escaped");
            tr.selectAll();
            const t = tr.selectedText;
            verify(t.indexOf("10:32  Anna  Hello <b>there</b> & welcome") >= 0, JSON.stringify(t));
            verify(t.indexOf("Hi\nsecond line") >= 0);
            verify(t.indexOf(String.fromCharCode(0x2029)) < 0, "paragraphs are line breaks");
            verify(tr.copy());
        }
        function test_times_and_names_can_be_left_out() {
            tr.showTimes = false;
            tr.showWho = false;
            const h = tr.build();
            verify(h.indexOf("10:32") < 0 && h.indexOf("Anna") < 0 && h.indexOf("Bye") >= 0);
            tr.showTimes = true;
            tr.showWho = true;
        }
        function test_only_the_last_entries_are_laid_out() {
            tr.limit = 2;
            verify(tr.hasEarlier);
            const h = tr.build();
            verify(h.indexOf("Hello") < 0 && h.indexOf("second line") >= 0 && h.indexOf("Bye") >= 0);
        }
        function test_a_selection_is_kept_while_messages_come_in() {
            wait(150);
            tr.selectAll();
            verify(tr.hasSelection);
            const before = tr.selectedText;
            tr.entries = tr.entries.concat([{ who: "Paul", time: "10:41", text: "New one" }]);
            wait(250);
            compare(tr.selectedText, before, "the text waits for the end of the selection");
            tr.clearSelection();
            wait(250);
            tr.selectAll();
            verify(tr.selectedText.indexOf("New one") >= 0);
            tr.entries = tr.entries.slice(0, 4);
            tr.clearSelection();
            wait(250);
        }
        function test_picker_toggle_and_range() {
            const ids = [10, 11, 12, 13, 14];
            const idAt = i => ids[i];
            picker.toggle(11, 1);
            verify(picker.has(11) && !picker.has(12));
            compare(picker.count, 1);
            picker.extend(3, idAt);
            compare(picker.count, 3, "from the anchor to the clicked one");
            verify(picker.has(11) && picker.has(12) && picker.has(13) && !picker.has(10));
            picker.toggle(12, 2);
            verify(!picker.has(12));
            picker.clear();
            compare(picker.count, 0);
            picker.extend(2, idAt);
            compare(picker.count, 1, "no anchor: just the clicked one");
        }
        function test_the_bar_follows_the_count() {
            compare(bar.visible, false);
            picker.toggle(1, 0);
            picker.toggle(2, 1);
            compare(bar.visible, true);
            compare(bar.count, 2);
            const c = bar.mapToItem(root, bar.width - 40, bar.height / 2);
            mouseClick(root, c.x, c.y);
            compare(cancelSpy.count, 1);
            const k = bar.mapToItem(root, bar.width - 130, bar.height / 2);
            mouseClick(root, k.x, k.y);
            verify(copySpy.count + cancelSpy.count >= 2, "the buttons answer");
        }
    }
}
