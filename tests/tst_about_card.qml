// The About card: a long line under the name wraps inside the card, and Esc closes the card even when nothing had the focus
// before it and the window has an Esc shortcut of its own.
import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    readonly property bool kitReady: { FiliHost.backend = backend; return true; }
    width: 600
    height: 500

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
    property int escapes: 0
    Shortcut { sequence: "Escape"; onActivated: root.escapes++ }
    FiliAboutCard {
        id: about
        appName: "App"
        tagline: "A line about the application that is much longer than the card is wide, so it has to go on a second line"
        rows: [["Version", "1"]]
    }

    TestCase {
        name: "AboutCard"
        when: windowShown

        function init() { root.escapes = 0; about.close(); }
        function test_tagline_stays_inside() {
            about.open();
            const line = findChild(about, "tagline");
            verify(line.contentWidth <= line.width, "the line is not wider than its place");
            verify(line.width <= about.cardWidth - 2 * FiliTheme.space5, "its place is inside the card");
            verify(line.lineCount > 1, "it wraps");
        }
        function test_escape_closes() {
            about.open();
            keyClick(Qt.Key_Escape);
            compare(about.visible, false);
            compare(root.escapes, 0, "the shortcut of the window does not take the key");
        }
    }
}
