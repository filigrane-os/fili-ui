// The folded sidebar: rail width, rows, sections, the fold state and its toggle (headless, see scripts/run-tests.sh).
import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    readonly property bool kitReady: { FiliHost.backend = backend; return true; }
    width: 400
    height: 600

    QtObject {
        id: backend
        property bool light: false
        property string accent: "default"
        property int settingsRev: 0
        property bool keyNav: false
        property var saved: ({})
        function uiState(k) { return saved[k] ?? ""; }
        function setUiState(k, v) { const s = Object.assign({}, saved); s[k] = v; saved = s; }
        function themeJson() {
            const x = new XMLHttpRequest();
            x.open("GET", Qt.resolvedUrl("../demo/theme.json"), false);
            x.send();
            return x.responseText;
        }
    }
    FiliSidebarState { id: st; windowWidth: 1040 }
    FiliSidebarState { id: narrow; windowWidth: 730; key: "other" }
    FiliSidebarToggle { id: toggle; side: st }
    FiliSidebar {
        id: sb
        height: 500
        folded: st.folded
        FiliSidebarSection {
            id: first
            title: "Places"
            FiliSidebarRow { id: iconRow; label: "Inbox"; iconName: "inbox"; count: "3"; selected: true }
            FiliSidebarRow { id: dotRow; label: "Work"; dotColor: "red"; count: "12345" }
            FiliSidebarRow { id: bare; label: "Zebra" }
            FiliSidebarRow { id: dotted; label: "Acct"; iconName: "chat"; railDot: "green" }
            FiliSidebarRow { id: extras; label: "Share"; iconName: "folder"; indent: 14; badge: true; dim: true; dropEnabled: true; reorderable: true; trailing: [Rectangle { id: ejectMark; width: 10; height: 10 }] }
        }
        FiliSidebarSection {
            id: second
            title: "Labels"
            folded: true
            FiliSidebarRow { id: labelRow; label: "Later" }
        }
        Item { id: thumbs; height: 40; visible: !sb.folded }
    }

    TestCase {
        name: "SidebarFold"
        when: windowShown

        function test_unfolded() {
            compare(sb.folded, false);
            compare(sb.width, FiliTheme.sidebarWidth);
            compare(iconRow.height, FiliTheme.sideRowHeight + 4);
            compare(thumbs.visible, true);
            compare(labelRow.visible, false, "a folded section hides its rows");
        }
        function test_rail() {
            st.choice = "1";
            compare(sb.folded, true);
            compare(sb.width, 72);
            compare(iconRow.height, 50);
            compare(iconRow.width, sb.width - FiliTheme.borderWidth);
            compare(thumbs.visible, false);
            compare(labelRow.visible, true, "the rows of a section never fold away on the rail");
            compare(first.rail, true);
            compare(first.header.height, 0, "no gap above the first group");
            compare(second.header.height, FiliTheme.sideGroupGap);
            compare(dotRow.railCount, "12.3k");
            compare(iconRow.railCount, "3");
            compare(bare.hasMark, false);
            compare(dotted.height, 50);
            compare(dotted.railDot.a, 1);
            compare(dotted.unread, false);
            compare(dotted.railWords, ["Acct"]);
            st.choice = "";
        }
        function test_row_extras() {
            compare(extras.indent, 14);
            compare(extras.dropHover, false);
            compare(extras.insertMark, 0);
            extras.insertMark = -1;
            compare(extras.insertMark, -1);
            extras.insertMark = 0;
            verify(ejectMark.visible, "the trailing item shows in the full form");
            st.choice = "1";
            compare(ejectMark.visible, false, "and is hidden on the rail");
            st.choice = "";
        }
        function test_choice_wins_over_width() {
            compare(narrow.folded, true, "no choice: narrow window folds");
            narrow.windowWidth = 1200;
            compare(narrow.folded, false);
            narrow.toggle();
            compare(backend.uiState("other"), "1");
            narrow.windowWidth = 1200;
            compare(narrow.folded, true, "an explicit choice wins over the width");
            narrow.toggle();
            compare(narrow.folded, false);
            narrow.windowWidth = 600;
            compare(narrow.folded, false);
            narrow.choice = "";
        }
        function test_toggle_button() {
            compare(toggle.toggled, true);
            toggle.clicked();
            compare(st.folded, true);
            compare(toggle.toggled, false);
            compare(backend.uiState("side_folded"), "1");
            toggle.clicked();
            compare(st.folded, false);
        }
    }
}
