// Behaviour of the controls and of the window anatomy, headless (QT_QPA_PLATFORM=offscreen, see scripts/run-tests.sh).
import QtQuick
import QtQuick.Layouts
import QtTest
import Fili.UI

Item {
    id: root
    // First binding of the root: the backend must be set before anything reads FiliTheme (see README)
    readonly property bool kitReady: { FiliHost.backend = backend; return true; }
    width: 500
    height: 900

    QtObject {
        id: backend
        property bool light: false
        property string accent: "default"
        property int settingsRev: 0
        property bool keyNav: false
        // fili-share, answered at once (FiliShareSheet)
        property var shared: []
        signal shareProtocolsReady(string json)
        signal sharePeersReady(string proto, string tag, string json)
        function shareProtocols() {
            shareProtocolsReady(JSON.stringify([
                { id: "mail", label: "Facteur", available: true, why: "", direct: true },
                { id: "im", label: "Conversations", available: true, why: "", direct: false },
                { id: "airdrop", label: "AirDrop", available: false, why: "no radio", direct: false },
                { id: "bluetooth", label: "Bluetooth", available: false, why: "no adapter", direct: false }]));
        }
        function sharePeers(proto, tag) {
            sharePeersReady(proto, tag, JSON.stringify(proto === "im" ? [{ id: "21", name: "Anna" }, { id: "22", name: "Paul" }] : []));
        }
        function shareSend(proto, id, name, paths) {
            shared = shared.concat([[proto, id, name, paths]]);
        }
        function themeJson() {
            const x = new XMLHttpRequest();
            x.open("GET", Qt.resolvedUrl("../demo/theme.json"), false);
            x.send();
            return x.responseText;
        }
    }
    Column {
        spacing: 8
        FiliSwitch { id: sw }
        FiliSwitch { id: swOff; switchable: false }
        FiliCheckBox { id: cb; label: "Check" }
        FiliRadioButton { id: rb; label: "Radio" }
        FiliSlider { id: sl; width: 200; steps: 0 }
        FiliSlider { id: slSteps; width: 200; steps: 4 }
        FiliTextField { id: tf; width: 200; clearable: true; placeholder: "Search" }
        FiliTextField { id: tfPlain; width: 200 }
        FiliTextField { id: sf; width: 200; search: true; placeholder: "Search" }
        FiliButton { id: fb; filled: true; iconName: "pencil"; label: "Write" }
        FiliSidebarSection {
            id: ownSec
            title: "Account"
            autoFold: false
            FiliSidebarRow { id: ownRow; label: "Inbox"; iconName: "inbox" }
        }
        FiliEmptyState { id: empty; width: 300; height: 120; text: "Select a message to read it" }
        FiliTextField { id: tfSecret; visible: false; width: 200; secret: true; clearable: true; text: "hunter2" }
        FiliTabBar { id: manyTabs; visible: false; width: 300; model: ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight"] }
        FiliSelect { id: se; width: 160; model: [{ label: "One", value: 1 }, { label: "Two", value: 2, off: true }, { label: "Three", value: 3 }]; current: 1 }
        FiliSidebar {
            id: sb
            width: 200
            height: 200
            FiliSidebarSection {
                id: sec
                title: "Favorites"
                FiliSidebarRow { id: row1; label: "Documents"; count: "3" }
                FiliSidebarRow { label: "Pictures" }
            }
        }
        FiliLayerRow { id: layerRow; width: 200; label: "Curves"; detail: "80 %"; onVisibilityToggled: shown => layerVisible = shown }
        FiliToolStrip {
            id: toolStrip
            height: 300
            model: [{ id: "move", icon: "move", tip: "Move" }, { sep: true }, { id: "brush", icon: "brush", tip: "Brush", variants: true }, { id: "hand", icon: "hand", tip: "Hand" }]
            current: "move"
        }
        FiliOptionsBar { id: optionsBar; width: 400; closeButton: true; FiliCheckBox { id: optionsCheck; label: "Auto" } }
        FiliDock {
            id: dock
            height: 240
            FiliDockGroup {
                id: dockGroup
                Layout.fillWidth: true
                Layout.fillHeight: true
                tabs: ["One", "Two", "Three"]
                Rectangle { id: panelOne; color: "red" }
                Rectangle { id: panelTwo; color: "green" }
                Rectangle { id: panelThree; color: "blue" }
            }
        }
        FiliCurveEditor { id: curveEditor; width: 200; height: 200 }
        FiliTabBar { id: tabs; width: 400; model: ["A", "B", { label: "C", count: "3" }]; addable: true }
        FiliTabBar { id: iconTabs; width: 400; model: ["A", { label: "B", icon: "check", iconColor: "#ff0000" }, { label: "C", icon: "refresh", spin: true }, { label: "D", dots: ["#ff0000", "#00ff00"] }] }
        FiliIconButton { id: lineIcon; name: "search"; filled: true }
        FiliViewSwitch { id: vs; mode: "list" }
        FiliIcon { id: plainIcon; name: "trash"; size: 20; color: "white" }
        FiliViewSwitch { id: vsc; compact: true; mode: "side"; modes: [{ key: "auto", icon: "layout-auto", tip: "Automatic" }, { key: "side", icon: "layout-right", tip: "Right" }, { key: "bottom", icon: "layout-below", tip: "Below" }] }
        FiliViewSwitch { id: vs3; visible: false; mode: "side"; modes: [{ key: "auto", icon: "layout-auto", tip: "Automatic" }, { key: "side", icon: "layout-right", tip: "Right" }, { key: "bottom", icon: "layout-below", tip: "Below" }] }
        FiliButton { id: btn; label: "Go" }
        FiliButton { id: narrow; width: 80; label: "Send Google Chrome to the Scarlett Solo headphones" }
        FiliHeader {
            id: hdr
            width: 480
            title: "Title"
            subtitle: "Second line"
            closeButton: true
            leading: [FiliNavCapsule { id: hdrNav }]
            FiliIconButton { id: hdrIcon; glyph: "x" }
            FiliViewSwitch { id: hdrView }
            FiliTextField { id: hdrSearch; clearable: true }
        }
        FiliIcon { id: ico; name: "x"; size: 24; color: "#ffffff" }
        FiliAvatar { id: avatar; name: "Ada" }
        FiliAvatar { id: avatarPic; name: "Pic"; size: 40; source: Qt.resolvedUrl("avatar.png") }
    }
    FiliDialog {
        id: dlg
        title: "Rename"
        FiliTextField { id: dlgField; width: parent.width; text: "x" }
    }
    FiliShareSheet { id: shareSheet }
    FiliAboutCard { id: aboutCard; appName: "App"; rows: [["Version", "1"]] }
    FiliShortcutsCard { id: shortcutsCard; groups: [{ title: "G", rows: [["Ctrl+X", "Cut"], ["Space", "A long description that does not fit on one line of the card and must wrap instead of being cut short with an ellipsis at its end, whatever the width"]] }] }
    FiliMenu { id: menu }
    Component {
        id: narrowMenu
        Item {
            readonly property alias menu: inner
            FiliMenu { id: inner }
        }
    }
    FiliValueField { id: valueCard; placeholder: "Name"; action: "Add"; check: v => /^[a-z]/.test(v) ? "" : "Start with a letter" }
    SignalSpy { id: valueSpy; target: valueCard; signalName: "accepted" }
    SignalSpy { id: valueClosed; target: valueCard; signalName: "closed" }
    FiliTooltip { id: tooltip }
    FiliPanel { id: panel; settingsPage: "sound"; FiliPanelSection { text: "OUTPUT"; divided: false } }
    FiliSettings { id: settings; pages: [{ id: "a", label: "A" }, { id: "b", label: "B" }]; Text { text: "page" } }
    Item { id: anchorItem; x: 200; y: 40; width: 30; height: 30 }

    SignalSpy { id: swSpy; target: sw; signalName: "toggled" }
    SignalSpy { id: swOffSpy; target: swOff; signalName: "toggled" }
    SignalSpy { id: cbSpy; target: cb; signalName: "toggled" }
    SignalSpy { id: rbSpy; target: rb; signalName: "clicked" }
    SignalSpy { id: movedSpy; target: sl; signalName: "moved" }
    SignalSpy { id: stepsSpy; target: slSteps; signalName: "moved" }
    SignalSpy { id: clearedSpy; target: tf; signalName: "cleared" }
    SignalSpy { id: sfClearedSpy; target: sf; signalName: "cleared" }
    SignalSpy { id: sfAcceptedSpy; target: sf; signalName: "accepted" }
    SignalSpy { id: fbSpy; target: fb; signalName: "clicked" }
    SignalSpy { id: ownSecSpy; target: ownSec; signalName: "toggled" }
    SignalSpy { id: pickedSpy; target: se; signalName: "picked" }
    SignalSpy { id: rowSpy; target: row1; signalName: "clicked" }
    SignalSpy { id: layerSpy; target: layerRow; signalName: "clicked" }
    SignalSpy { id: toolSpy; target: toolStrip; signalName: "picked" }
    SignalSpy { id: curveSpy; target: curveEditor; signalName: "pointsCommitted" }
    SignalSpy { id: optionsCloseSpy; target: optionsBar; signalName: "closeRequested" }
    SignalSpy { id: tabSpy; target: tabs; signalName: "tabClicked" }
    SignalSpy { id: orderSpy; target: tabs; signalName: "reordered" }
    SignalSpy { id: closeSpy; target: tabs; signalName: "closeRequested" }
    SignalSpy { id: detachSpy; target: tabs; signalName: "detachRequested" }
    SignalSpy { id: tabCtxSpy; target: tabs; signalName: "contextRequested" }
    SignalSpy { id: addSpy; target: tabs; signalName: "addRequested" }
    SignalSpy { id: btnSpy; target: btn; signalName: "clicked" }
    SignalSpy { id: dlgAccepted; target: dlg; signalName: "accepted" }
    SignalSpy { id: dlgRejected; target: dlg; signalName: "rejected" }
    SignalSpy { id: menuSpy; target: menu; signalName: "activated" }
    SignalSpy { id: gearSpy; target: panel; signalName: "settingsRequested" }
    SignalSpy { id: settingsClosed; target: settings; signalName: "closed" }
    SignalSpy { id: viewSpy; target: vs; signalName: "chose" }

    TestCase {
        name: "kit"
        when: windowShown

        function init() {
            swSpy.clear(); swOffSpy.clear(); cbSpy.clear(); rbSpy.clear(); movedSpy.clear(); stepsSpy.clear();
            clearedSpy.clear(); viewSpy.clear(); dlgAccepted.clear(); dlgRejected.clear(); menuSpy.clear(); dlg.close(); menu.close(); gearSpy.clear(); settingsClosed.clear(); tooltip.hide(); tooltip.blocked = false; panel.close(); settings.close(); aboutCard.close(); shortcutsCard.close(); pickedSpy.clear(); rowSpy.clear(); tabSpy.clear(); orderSpy.clear(); closeSpy.clear(); detachSpy.clear(); tabCtxSpy.clear(); addSpy.clear(); tabs.closable = true; tabs.detachable = true; btnSpy.clear();
            tf.text = "";
        }
        function center(item) { return item.mapToItem(root, item.width / 2, item.height / 2); }

        // A button narrower than its label cuts it with "…" inside its own width
        function test_a_narrow_button_cuts_its_label() {
            verify(narrow.cut);
            verify(narrow.implicitWidth > 80);
            const label = narrow.children.find(c => c.spacing !== undefined).children.find(c => c.text !== undefined && c.elide !== undefined);
            verify(label.width <= 80 - 2 * narrow.pad);
            verify(label.truncated);
            verify(!btn.cut);
        }

        function test_switch_asks_the_owner_to_flip() {
            const c = center(sw);
            mouseClick(root, c.x, c.y);
            compare(swSpy.count, 1);
            compare(sw.checked, false, "the switch never flips itself");
            sw.forceActiveFocus();
            keyClick(Qt.Key_Space);
            compare(swSpy.count, 2);
            compare(backend.keyNav, true, "the keyboard was used: the focus ring shows");
        }
        function test_a_switch_that_cannot_be_switched() {
            const c = center(swOff);
            mouseClick(root, c.x, c.y);
            compare(swOffSpy.count, 0);
        }
        function test_check_box_and_radio() {
            let c = center(cb);
            mouseClick(root, c.x, c.y);
            compare(cbSpy.count, 1);
            c = center(rb);
            mouseClick(root, c.x, c.y);
            compare(rbSpy.count, 1);
            rb.checked = true;
            mouseClick(root, c.x, c.y);
            compare(rbSpy.count, 1, "a radio that is already chosen does not ask again");
            rb.checked = false;
        }
        function test_slider_click_and_keys() {
            let p = sl.mapToItem(root, sl.width * 0.75, sl.height / 2);
            mouseClick(root, p.x, p.y);
            verify(movedSpy.count >= 1);
            verify(Math.abs(movedSpy.signalArguments[movedSpy.count - 1][0] - 0.75) < 0.1, "a click moves to the clicked position");
            p = slSteps.mapToItem(root, slSteps.width * 0.5, slSteps.height / 2);
            mouseClick(root, p.x, p.y);
            const v = stepsSpy.signalArguments[stepsSpy.count - 1][0];
            verify([0, 0.25, 0.5, 0.75, 1].some(s => Math.abs(s - v) < 1e-9), "snaps to a step: " + v);
            sl.value = 0.5;
            sl.forceActiveFocus();
            movedSpy.clear();
            keyClick(Qt.Key_Right);
            compare(movedSpy.count, 1);
            verify(Math.abs(movedSpy.signalArguments[0][0] - 0.55) < 1e-9, "right = +5 %");
        }
        function test_search_field_clears() {
            tf.text = "abc";
            const x = tf.mapToItem(root, tf.width - 10, tf.height / 2);
            mouseClick(root, x.x, x.y);
            compare(tf.text, "");
            compare(clearedSpy.count, 1);
            tf.text = "xyz";
            tf.focusField();
            keyClick(Qt.Key_Escape);
            compare(tf.text, "", "Esc clears too");
            compare(clearedSpy.count, 2);
        }
        function test_a_search_field_gives_the_focus_back() {
            compare(sf.height, 30);
            compare(sf.border.width, 0, "no frame until it has the focus");
            sf.focusField();
            compare(sf.border.width, FiliTheme.borderWidth);
            keyClick(Qt.Key_A);
            keyClick(Qt.Key_Return);
            compare(sfAcceptedSpy.count, 1);
            sf.focusField();
            keyClick(Qt.Key_Escape);
            compare(sf.text, "", "Esc clears the words first");
            compare(sf.hasFocus, true);
            keyClick(Qt.Key_Escape);
            compare(sf.hasFocus, false, "Esc on an empty field leaves it");
            compare(sfClearedSpy.count, 2);
            sf.focusField();
            keyClick(Qt.Key_Down);
            compare(sf.hasFocus, false, "Down hands the keys back to the results");
            sf.active = true;
            compare(sf.border.width, FiliTheme.borderWidth, "an applied search keeps its outline");
            sf.active = false;
        }
        function test_a_filled_button_is_the_main_action() {
            compare(fb.height, 30);
            compare(fb.color, FiliTheme.accentColor);
            const p = center(fb);
            mouseClick(root, p.x, p.y);
            compare(fbSpy.count, 1);
        }
        function test_a_section_folded_by_its_owner_only_asks() {
            const h = ownSec.mapToItem(root, 40, FiliTheme.space4 + FiliTheme.sideRowHeight / 2);
            mouseClick(root, h.x, h.y);
            compare(ownSecSpy.count, 1);
            compare(ownSec.folded, false, "the owner decides");
            ownSec.folded = true;
            compare(ownRow.visible, false);
            ownSec.folded = false;
        }
        function test_the_empty_state_says_what_to_do() {
            compare(empty.Accessible.name, "Select a message to read it");
            verify(empty.implicitHeight > 40, "the mark is over the sentence");
            tryVerify(() => empty.mark.status === Image.Ready, 2000, "the brand file loads (an inline SVG, no resource to find)");
            empty.markWidth = 0;
            tryVerify(() => empty.implicitHeight < 40, 1000, "no mark in a small pane");
            empty.markWidth = 150;
        }
        function test_the_empty_state_sentence_wraps_only_when_it_must() {
            const label = findChild(empty, "label");
            verify(label !== null);
            // Wide enough for the sentence in any font (the CI container has no Jost)
            empty.width = 1000;
            tryCompare(label, "lineCount", 1, 1000, "a short sentence in a wide view stays on one line");
            empty.width = 90;
            tryVerify(() => label.lineCount > 1, 1000, "a narrow view wraps it");
            empty.width = 1000;
            tryCompare(label, "lineCount", 1, 1000, "it unwraps when the view grows again");
            empty.width = 300;
        }
        function test_a_tab_can_opt_out_of_closing() {
            compare(manyTabs.closableOf("One"), true);
            compare(manyTabs.closableOf({ label: "Fixed", closable: false }), false);
            compare(manyTabs.closableOf({ label: "Free" }), true);
        }
        function test_a_secret_field_shows_dots_and_no_clear_button() {
            const input = tfSecret.children[0];
            compare(input.echoMode, TextInput.Password);
            compare(tfSecret.text, "hunter2");
            compare(tfSecret.children[1].visible, false, "no × on a secret");
            tfSecret.readOnly = true;
            compare(input.readOnly, true);
            tfSecret.readOnly = false;
            tfSecret.inputMethodHints = Qt.ImhDigitsOnly;
            compare(input.inputMethodHints, Qt.ImhDigitsOnly);
            tfSecret.inputMethodHints = Qt.ImhNone;
        }
        function test_the_eye_of_a_secret_field_shows_and_hides_the_text() {
            const input = tfSecret.children[0];
            const eye = tfSecret.children[2];
            tfSecret.visible = true;
            wait(20);
            compare(eye.visible, true, "an eye on a secret");
            compare(eye.name, "eye");
            const p = eye.mapToItem(root, eye.width / 2, eye.height / 2);
            mouseClick(root, p.x, p.y);
            compare(tfSecret.revealed, true);
            compare(input.echoMode, TextInput.Normal, "the text shows");
            compare(eye.name, "eye-off");
            compare(input.activeFocus, true, "the focus stays in the field");
            mouseClick(root, p.x, p.y);
            compare(input.echoMode, TextInput.Password, "hidden again");
            mouseClick(root, p.x, p.y);
            tfSecret.visible = false;
            compare(tfSecret.revealed, false, "hidden when the field goes away");
            compare(input.echoMode, TextInput.Password);
            tfSecret.revealable = false;
            compare(eye.visible, false);
            tfSecret.revealable = true;
            compare(tf.children[2].visible, false, "no eye on a plain field");
        }
        function test_many_tabs_scroll_and_keep_the_current_one_in_view() {
            verify(manyTabs.overflows, "8 tabs of 80 do not fit in 300");
            compare(manyTabs.scrollX, 0);
            manyTabs.currentIndex = 7;
            verify(manyTabs.scrollX > 0, "the last tab is brought into view");
            verify(manyTabs.scrollX <= manyTabs.contentWidth - manyTabs.viewWidth);
            manyTabs.currentIndex = 0;
            compare(manyTabs.scrollX, 0);
            manyTabs.scrollX = manyTabs.clampScroll(10000);
            compare(manyTabs.scrollX, manyTabs.clampScroll(1e9), "clamped to the end");
            manyTabs.scrollX = 0;
        }
        function test_a_plain_field_has_no_clear_button() {
            tfPlain.text = "abc";
            tfPlain.focusField();
            keyClick(Qt.Key_Escape);
            compare(tfPlain.text, "abc");
            tfPlain.text = "";
        }
        function test_select_chooses_and_skips_unavailable() {
            se.open();
            compare(se.opened, true);
            se.pick(1);
            compare(pickedSpy.count, 0, "an unavailable choice is refused");
            se.open();
            se.pick(2);
            compare(pickedSpy.count, 1);
            compare(pickedSpy.signalArguments[0][0], 3);
            compare(se.opened, false);
            se.open();
            se.forceActiveFocus();
            keyClick(Qt.Key_Escape);
            compare(se.opened, false);
            compare(pickedSpy.count, 1, "Esc closes without choosing");
        }
        function test_select_keyboard_skips_unavailable() {
            se.current = 1;
            se.forceActiveFocus();
            keyClick(Qt.Key_Down);
            compare(se.opened, true);
            keyClick(Qt.Key_Down);
            compare(se.cursor, 2, "the unavailable Two is skipped");
            keyClick(Qt.Key_Return);
            compare(pickedSpy.signalArguments[pickedSpy.count - 1][0], 3);
        }
        function test_sidebar_section_folds_and_rows_click() {
            compare(row1.visible, true);
            const h = sec.mapToItem(root, 40, FiliTheme.space4 + FiliTheme.sideRowHeight / 2);
            mouseClick(root, h.x, h.y);
            compare(sec.folded, true);
            compare(row1.visible, false, "folded rows are hidden");
            mouseClick(root, h.x, h.y);
            compare(sec.folded, false);
            const p = center(row1);
            mouseClick(root, p.x, p.y);
            compare(rowSpy.count, 1);
        }
        function test_layer_row_selects_and_its_eye_only_toggles() {
            layerSpy.clear();
            layerRow.layerVisible = true;
            const p = layerRow.mapToItem(root, layerRow.width / 2, layerRow.height / 2);
            mouseClick(root, p.x, p.y);
            compare(layerSpy.count, 1, "a click on the row selects");
            const e = layerRow.mapToItem(root, FiliTheme.margin + 8, layerRow.height / 2);
            mouseClick(root, e.x, e.y);
            compare(layerRow.layerVisible, false, "the eye hides the layer");
            compare(layerSpy.count, 1, "the eye does not select");
        }
        function test_tool_strip_picks_a_tool_and_ignores_separators() {
            toolSpy.clear();
            const cell = i => toolStrip.children[1].children[i];   // children[0] is the border line, [1] the column of tools
            const c = cell(2).mapToItem(root, 16, 16);
            mouseClick(root, c.x, c.y);
            compare(toolSpy.count, 1);
            compare(toolSpy.signalArguments[0][0], "brush");
            const s = cell(1).mapToItem(root, 16, 4);
            mouseClick(root, s.x, s.y);
            compare(toolSpy.count, 1, "a separator picks nothing");
        }
        function test_options_bar_closes_and_lays_out_its_options() {
            optionsCloseSpy.clear();
            const p = optionsBar.mapToItem(root, optionsBar.width - 14 - (optionsBar.height - 24) / 2, optionsBar.height / 2);
            mouseClick(root, p.x, p.y);
            compare(optionsCloseSpy.count, 1);
            verify(optionsCheck.mapToItem(optionsBar, 0, 0).x >= FiliTheme.margin, "options start at the margin");
        }
        function test_dock_group_shows_only_the_current_panel_and_fills() {
            compare(panelOne.visible, true);
            compare(panelTwo.visible, false);
            compare(panelThree.visible, false);
            dockGroup.currentIndex = 2;
            compare(panelOne.visible, false);
            compare(panelThree.visible, true);
            verify(panelThree.width === dockGroup.width && panelThree.height > 0, "the panel fills the group");
            dockGroup.currentIndex = 0;
        }
        function test_dock_is_resized_by_its_edge_within_its_limits() {
            const w0 = dock.width;
            const e = dock.mapToItem(root, 2, 100);
            mousePress(root, e.x, e.y);
            mouseMove(root, e.x - 60, e.y);
            mouseRelease(root, e.x - 60, e.y);
            compare(dock.dockWidth, Math.min(dock.maxWidth, w0 + 60));
            const e2 = dock.mapToItem(root, 2, 100);   // the edge has moved with the new width
            mousePress(root, e2.x, e2.y);
            mouseMove(root, e2.x + 1000, e2.y);
            mouseRelease(root, e2.x + 1000, e2.y);
            compare(dock.dockWidth, dock.minWidth);
        }
        function test_curve_editor_adds_moves_and_removes_points() {
            curveSpy.clear();
            curveEditor.points = [[0, 0], [255, 255]];
            const at = (vx, vy) => curveEditor.mapToItem(root, vx / 255 * 200, 200 - vy / 255 * 200);
            // A click in the middle of the graph adds a point there
            let p = at(128, 192);
            mousePress(root, p.x, p.y);
            mouseRelease(root, p.x, p.y);
            compare(curveSpy.count, 1);
            let pts = curveSpy.signalArguments[0][0];
            compare(pts.length, 3);
            compare(pts[1][0], 128);
            verify(Math.abs(pts[1][1] - 192) <= 2, "the point is where the pointer was");
            curveEditor.points = pts;
            // Dragging it moves it, and it cannot pass its neighbour
            p = at(128, 192);
            mousePress(root, p.x, p.y);
            mouseMove(root, p.x + 500, p.y - 500);
            mouseRelease(root, p.x + 500, p.y - 500);
            pts = curveSpy.signalArguments[curveSpy.count - 1][0];
            compare(pts[1][0], 254);
            compare(pts[1][1], 255);
            curveEditor.points = pts;
            // Double click removes it, the two ends stay
            p = at(254, 255);
            mouseDoubleClickSequence(root, p.x, p.y);
            pts = curveSpy.signalArguments[curveSpy.count - 1][0];
            compare(pts.length, 2);
            curveEditor.points = pts;
            p = at(0, 0);
            mouseDoubleClickSequence(root, p.x, p.y);
            compare(curveEditor.drawn.length, 2, "a curve keeps its two ends");
        }
        // The tabs are the Repeater's items in the strip (the first child of the bar)
        function tabItem(i) { return tabs.children[0].children[i]; }
        function tabCenter(i) { const t = tabItem(i); return t.mapToItem(root, t.width / 2, t.height / 2); }
        // Tabs take the whole band (no pill): from its top down to its line, square
        function test_a_tab_fills_the_band() {
            const t = tabItem(0);
            compare(t.height, tabs.height - FiliTheme.borderWidth);
            compare(t.mapToItem(tabs, 0, 0).y, 0);
            compare(t.radius, 0);
        }
        function test_tabs_click() {
            const c = tabCenter(1);
            mouseClick(root, c.x, c.y);
            compare(tabSpy.count, 1);
            compare(tabSpy.signalArguments[0][0], 1);
        }
        function test_tabs_reorder_with_the_others_making_room() {
            const c0 = tabCenter(0), c2 = tabCenter(2);
            mousePress(root, c0.x, c0.y);
            mouseMove(root, c0.x + 10, c0.y);
            mouseMove(root, c2.x, c2.y);
            compare(tabs.dragFrom, 0);
            compare(tabs.dragTo, 2);
            compare(tabs.shiftOf(1), -tabs.slot, "the tabs it passes shift to make room");
            compare(tabs.shiftOf(2), -tabs.slot);
            mouseRelease(root, c2.x, c2.y);
            compare(orderSpy.count, 1);
            compare(orderSpy.signalArguments[0][0], 0);
            compare(orderSpy.signalArguments[0][1], 2);
            compare(tabSpy.count, 0, "the release of a drag is not a click");
            compare(detachSpy.count, 0);
            compare(tabs.dragFrom, -1);
        }
        function test_tab_dragged_far_from_the_bar_is_detached() {
            const c1 = tabCenter(1);
            mousePress(root, c1.x, c1.y);
            mouseMove(root, c1.x + 5, c1.y);
            mouseMove(root, c1.x + 5, -60);
            compare(tabs.leaving, true, "half transparent: it will become a window");
            mouseRelease(root, c1.x + 5, -60);
            compare(detachSpy.count, 1);
            compare(detachSpy.signalArguments[0][0], 1);
            compare(orderSpy.count, 0, "a detached tab is not reordered");
            compare(tabSpy.count, 0);
        }
        function test_a_tab_that_cannot_be_detached_stays() {
            tabs.detachable = false;
            const c1 = tabCenter(1);
            mousePress(root, c1.x, c1.y);
            mouseMove(root, c1.x + 5, c1.y);
            mouseMove(root, c1.x + 5, -60);
            mouseRelease(root, c1.x + 5, -60);
            compare(detachSpy.count, 0);
        }
        function test_tab_let_go_where_the_owner_takes_it_is_not_detached() {
            let taken = null;
            tabs.dropInto = (i, x, y) => { taken = [i, x, y]; return y < -50; };
            const c1 = tabCenter(1);
            mousePress(root, c1.x, c1.y);
            mouseMove(root, c1.x + 5, c1.y);
            mouseMove(root, c1.x + 5, -60);
            mouseRelease(root, c1.x + 5, -60);
            tabs.dropInto = null;
            verify(taken !== null);
            compare(taken[0], 1);
            compare(detachSpy.count, 0, "taken by the owner");
            compare(tabs.dropTarget, -1);
            // Where the owner does not take it, it is detached as before
            tabs.dropInto = () => false;
            mousePress(root, c1.x, c1.y);
            mouseMove(root, c1.x + 5, c1.y);
            mouseMove(root, c1.x + 5, -60);
            mouseRelease(root, c1.x + 5, -60);
            tabs.dropInto = null;
            compare(detachSpy.count, 1);
        }
        function test_index_under_a_point_of_the_row() {
            const c1 = tabCenter(1), p = tabs.mapToItem(null, 0, 0);
            const s = root.mapToItem(null, c1.x, c1.y);
            compare(tabs.indexAt(s.x, s.y), 1);
            compare(tabs.indexAt(s.x, p.y + tabs.height + 30), -1, "below the row");
            compare(tabs.indexAt(p.x + tabs.width - FiliTheme.margin - 4, s.y), 3, "after the last tab: the end of the row");
        }
        function test_tab_close_button_middle_click_and_delete() {
            // The × shows on the current tab, at its right edge
            tabs.currentIndex = 0;
            const t = tabItem(0), x = t.mapToItem(root, t.width - 12, t.height / 2);
            mouseClick(root, x.x, x.y);
            compare(closeSpy.count, 1);
            compare(closeSpy.signalArguments[0][0], 0);
            const c1 = tabCenter(1);
            mouseClick(root, c1.x, c1.y, Qt.MiddleButton);
            compare(closeSpy.count, 2);
            compare(closeSpy.signalArguments[1][0], 1);
            tabItem(2).forceActiveFocus();
            keyClick(Qt.Key_Delete);
            compare(closeSpy.count, 3);
            compare(closeSpy.signalArguments[2][0], 2);
            tabs.closable = false;
            mouseClick(root, c1.x, c1.y, Qt.MiddleButton);
            keyClick(Qt.Key_Delete);
            compare(closeSpy.count, 3, "nothing closes when tabs are not closable");
        }
        function test_tab_context_menu_and_add_button() {
            const c0 = tabCenter(0);
            mouseClick(root, c0.x, c0.y, Qt.RightButton);
            compare(tabCtxSpy.count, 1);
            compare(tabCtxSpy.signalArguments[0][0], 0);
            const add = tabs.children[0].children[tabs.count + 1];
            const a = add.mapToItem(root, add.width / 2, add.height / 2);
            mouseClick(root, a.x, a.y);
            compare(addSpy.count, 1);
        }
        function test_tab_keyboard_moves_chooses_and_reorders() {
            tabItem(1).forceActiveFocus();
            keyClick(Qt.Key_Right);
            compare(tabSpy.signalArguments[tabSpy.count - 1][0], 2);
            keyClick(Qt.Key_Left);
            compare(tabSpy.signalArguments[tabSpy.count - 1][0], 0);
            keyClick(Qt.Key_Right, Qt.ControlModifier | Qt.ShiftModifier);
            compare(orderSpy.count, 1);
            compare(orderSpy.signalArguments[0][0], 1);
            compare(orderSpy.signalArguments[0][1], 2);
        }
        function test_tab_with_an_icon_shifts_its_label() {
            waitForRendering(iconTabs);
            verify(iconTabs.iconOf(iconTabs.model[1]) === "check");
            verify(iconTabs.iconOf(iconTabs.model[0]) === "");
            verify(iconTabs.iconOf("A") === "");
        }
        function test_tab_dots_and_field_selection() {
            compare(iconTabs.dotsOf(iconTabs.model[3]).length, 2);
            compare(iconTabs.dotsOf("A").length, 0);
            compare(iconTabs.dotsOf(iconTabs.model[1]).length, 0);
            hdrSearch.text = "abc";
            hdrSearch.focusField();
            hdrSearch.selectAll();
            hdrSearch.blurField();
            verify(!hdrSearch.hasFocus);
            hdrSearch.clear();
            compare(hdrSearch.text, "");
        }
        // The bug that was seen: in the software renderer a Shape ignores the clip of a scrolling view, so an icon is an image
        function test_an_icon_is_an_image_clipped_like_the_rest() {
            const img = plainIcon.children[0];
            verify(img instanceof Image, "an Image, not a Shape");
            tryVerify(() => img.status === Image.Ready, 2000, "the SVG of the path loads");
            compare(img.sourceSize.width, Math.ceil(20 * (Screen.devicePixelRatio || 1)));
        }
        function test_icon_button_draws_a_line_icon_or_a_glyph() {
            verify(lineIcon.name === "search");
            verify(lineIcon.filled);
            verify(lineIcon.iconSize === 16);
            compare(hdrIcon.name, "");
        }
        function test_view_switch_with_three_modes() {
            compare(vs3.items.length, 3);
            compare(vs3.implicitWidth, 3 * vs3.segmentWidth + 2 * FiliTheme.space1 + 2);
            compare(vs3.Accessible.name, "Right");
            const got = [];
            vs3.chose.connect(m => got.push(m));
            vs3.pick("bottom");
            vs3.step(-1);
            compare(got.join(","), "bottom,auto", "Left from the current mode goes one segment back");
            vs3.pick("side");
            compare(got.length, 2, "the mode already shown does nothing");
        }
        // A narrow header: one segment (the current mode), the others in a list it opens
        function test_a_compact_view_switch_lists_the_modes() {
            compare(vsc.implicitWidth, vsc.segmentWidth + 12 + 2 * FiliTheme.space1 + 2);
            const shown = [];
            for (let i = 0; i < vsc.children.length; i++)
                if (vsc.children[i].modelData !== undefined && vsc.children[i].visible)
                    shown.push(vsc.children[i].modelData.key);
            compare(shown.join(","), "side", "only the current mode is shown");
            const got = [];
            vsc.chose.connect(m => got.push(m));
            const seg = vsc.children.find(c => c.modelData !== undefined && c.visible);
            const c = seg.mapToItem(root, seg.width / 2, seg.height / 2);
            mouseClick(root, c.x, c.y);
            verify(vsc.opened, "a click opens the list");
            compare(got.length, 0, "opening the list chooses nothing");
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Return);
            verify(!vsc.opened);
            compare(got.join(","), "bottom");
            vsc.open();
            keyClick(Qt.Key_Escape);
            verify(!vsc.opened, "Esc closes the list");
            compare(got.length, 1);
        }
        function test_view_switch() {
            // The segments are the capsule's children: list on the left, grid on the right
            const grid = vs.children[2];
            let c = grid.mapToItem(root, grid.width / 2, grid.height / 2);
            mouseClick(root, c.x, c.y);
            compare(viewSpy.count, 1);
            compare(viewSpy.signalArguments[0][0], "grid");
            compare(vs.mode, "list", "the owner sets the mode, the switch never changes it");
            const list = vs.children[1];
            c = list.mapToItem(root, list.width / 2, list.height / 2);
            mouseClick(root, c.x, c.y);
            compare(viewSpy.count, 1, "choosing the mode already shown does nothing");
            vs.forceActiveFocus();
            keyClick(Qt.Key_Right);
            compare(viewSpy.count, 2);
            compare(viewSpy.signalArguments[1][0], "grid");
        }
        // The bug that was seen: a capsule of 30 beside buttons of 24 must share one centre line, not one top edge
        function test_header_tools_share_a_centre_line() {
            const mid = item => item.mapToItem(root, 0, item.height / 2).y;
            const ref = mid(hdrView);
            verify(Math.abs(mid(hdrIcon) - ref) < 1, "icon button centre " + mid(hdrIcon) + " vs " + ref);
            verify(Math.abs(mid(hdrSearch) - ref) < 1, "search field centre");
            verify(Math.abs(mid(hdrNav) - ref) < 1, "back/forward capsule centre");
            verify(hdrSearch.mapToItem(root, hdrSearch.width, 0).x <= hdr.mapToItem(root, hdr.width - FiliTheme.space3 - 20, 0).x, "room before the close button");
        }
        // The two lines are one block centred in the header: as much room above the capitals of the title as below the baseline of the second line
        function test_header_text_block_is_centred() {
            const above = hdr.titleBaseline - hdr.capHeight, below = hdr.height - hdr.subtitleBaseline;
            verify(Math.abs(above - below) < 1.5, "room above " + above + " vs below " + below);
            verify(hdr.subtitleBaseline - hdr.titleBaseline < 2 * FiliTheme.sizeList, "the lines are close together");
        }
        function test_dialog_buttons_keys_and_scrim() {
            dlg.open();
            compare(dlg.visible, true);
            keyClick(Qt.Key_Escape);
            compare(dlg.visible, false);
            compare(dlgRejected.count, 1);
            dlg.open();
            keyClick(Qt.Key_Return);
            compare(dlgAccepted.count, 1);
            compare(dlg.visible, false);
            dlg.confirmEnabled = false;
            dlg.open();
            keyClick(Qt.Key_Return);
            compare(dlgAccepted.count, 1, "Enter does nothing while the main action is unavailable");
            compare(dlg.visible, true);
            dlg.confirmEnabled = true;
            mouseClick(root, 2, root.height - 2);
            compare(dlg.visible, false);
            compare(dlgRejected.count, 2, "a click on the scrim rejects");
        }
        function test_share_sheet_sends_to_a_peer_or_opens_the_application() {
            shareSheet.open(["/home/ana/report.pdf"]);
            compare(shareSheet.title, "Share “report.pdf”");
            compare(shareSheet.protocols.map(p => p.id).join(","), "mail,im,bluetooth", "unavailable AirDrop is left out");
            compare(shareSheet.proto, "mail", "the first available destination is chosen");
            compare(shareSheet.showConfirm, true, "Facteur has no peers: a main button");
            keyClick(Qt.Key_Return);
            compare(shareSheet.visible, false);
            compare(JSON.stringify(backend.shared[0]), JSON.stringify(["mail", "-", "Facteur", "/home/ana/report.pdf"]));
            shareSheet.open(["/a.pdf", "/b.png"]);
            compare(shareSheet.title, "Share 2 files");
            shareSheet.choose("im");
            compare(shareSheet.showConfirm, false, "no main button until a peer is chosen");
            compare(shareSheet.peers.length, 2);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Return);
            compare(JSON.stringify(backend.shared[1]), JSON.stringify(["im", "22", "Paul", "/a.pdf\n/b.png"]));
            shareSheet.open(["/a.pdf"]);
            shareSheet.choose("bluetooth");
            compare(shareSheet.peers.length, 0, "an unavailable destination lists nothing");
            compare(shareSheet.showConfirm, false);
            keyClick(Qt.Key_Escape);
            compare(shareSheet.visible, false);
            compare(backend.shared.length, 2);
        }
        function test_information_cards_close_with_the_keys_they_name() {
            aboutCard.show();
            compare(aboutCard.visible, true);
            keyClick(Qt.Key_Return);
            compare(aboutCard.visible, false);
            compare(dlgAccepted.count, 0);
            shortcutsCard.show();
            keyClick(Qt.Key_F1);
            compare(shortcutsCard.visible, false);
        }
        function test_long_shortcut_descriptions_wrap_instead_of_being_cut() {
            shortcutsCard.show();
            wait(50);
            const t = findChild(shortcutsCard, "shortcutDescription");
            verify(t !== null);
            verify(!t.truncated, "the description is cut");
            verify(t.lineCount >= 1);
        }
        function test_menu_skips_separators_and_unavailable_entries() {
            menu.open(20, 20, [{ id: "a", label: "A" }, { separator: true }, { id: "b", label: "B", enabled: false }, { id: "c", label: "C", danger: true }]);
            compare(menu.visible, true);
            keyClick(Qt.Key_Down);
            compare(menu.current, 0);
            keyClick(Qt.Key_Down);
            compare(menu.current, 3, "the separator and the unavailable B are skipped");
            keyClick(Qt.Key_Return);
            compare(menuSpy.count, 1);
            compare(menuSpy.signalArguments[0][0], "c");
            compare(menu.visible, false);
        }
        function test_menu_submenu_and_escape() {
            menu.openAt(20, 20, [{ id: "m", label: "More", children: [{ id: "x", label: "X" }, { id: "y", label: "Y" }] }]);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Right);
            compare(menu.subOpen, true);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Return);
            compare(menuSpy.signalArguments[0][0], "y");
            menu.openAt(20, 20, [{ id: "z", label: "Z" }]);
            keyClick(Qt.Key_Escape);
            compare(menu.visible, false);
            compare(menuSpy.count, 1, "Esc chooses nothing");
        }
        function test_menu_third_level_with_the_keys() {
            menu.openAt(20, 20, [{ id: "m", label: "More", children: [{ id: "x", label: "X" }, { id: "n", label: "N", children: [{ id: "a", label: "A" }, { separator: true }, { id: "b", label: "B" }] }] }]);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Down);
            compare(menu.deepOpen, false);
            keyClick(Qt.Key_Right);
            compare(menu.deepOpen, true);
            keyClick(Qt.Key_Left);
            compare(menu.deepOpen, false);
            compare(menu.subOpen, true, "Left goes back one level");
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Return);
            compare(menuSpy.signalArguments[0][0], "b");
            compare(menu.visible, false);
            menu.openAt(20, 20, [{ id: "z", label: "Z" }]);
            compare(menu.deepOpen, false, "opened again, no level is left open");
            keyClick(Qt.Key_Escape);
        }
        function test_menu_without_room_beside_it() {
            const list = [{ id: "m", label: "More", children: [{ id: "x", label: "X" }, { id: "n", label: "N", children: [{ id: "a", label: "A" }, { id: "b", label: "B" }] }] }, { id: "z", label: "Z" }];
            const box = createTemporaryObject(narrowMenu, root, { width: 300, height: 400 });
            box.menu.open(150, 20, list);
            const panels = box.menu.children.filter(c => c.back !== undefined);
            waitForItemPolished(panels[0].children.find(c => c.contentY !== undefined).contentItem.children[0]);
            mouseClick(panels[0], 30, 14);
            compare(panels.length, 3);
            compare(panels.map(p => p.visible), [false, true, false], "the submenu takes the place of the menu");
            compare(panels[1].back, "More");
            verify(panels[1].x >= 0 && panels[1].x + panels[1].width <= 300);
            waitForItemPolished(panels[1].children.find(c => c.contentY !== undefined).contentItem.children[0]);
            mouseClick(panels[1], 30, 24 + 24 + 14);
            compare(panels.map(p => p.visible), [false, false, true]);
            compare(panels[2].back, "N");
            waitForItemPolished(panels[2].children.find(c => c.contentY !== undefined).contentItem.children[0]);
            mouseClick(panels[2], 30, 14);
            compare(panels.map(p => p.visible), [false, true, false], "the first row goes back");
            waitForItemPolished(panels[1].children.find(c => c.contentY !== undefined).contentItem.children[0]);
            mouseClick(panels[1], 30, 14);
            compare(panels.map(p => p.visible), [true, false, false]);
            compare(box.menu.visible, true);
            // Room on one side: next to each other, never one over the other
            box.width = 500;
            box.menu.open(270, 20, list);
            waitForItemPolished(panels[0].children.find(c => c.contentY !== undefined).contentItem.children[0]);
            mouseClick(panels[0], 30, 14);
            compare(panels.map(p => p.visible), [true, true, false]);
            verify(panels[1].x + panels[1].width <= panels[0].x + 2);
            box.menu.close();
        }
        function test_menu_taller_than_the_window_scrolls() {
            const box = createTemporaryObject(narrowMenu, root, { width: 300, height: 120 });
            const list = Array.from({ length: 12 }, (x, i) => ({ id: "e" + i, label: "Entry " + i }));
            box.menu.open(10, 60, list);
            const panel = box.menu.children.find(c => c.back !== undefined);
            verify(panel.y >= 0 && panel.y + panel.height <= 120);
            const flick = panel.children.find(c => c.contentY !== undefined);
            waitForItemPolished(flick.contentItem.children[0]);
            keyClick(Qt.Key_Up);
            verify(flick.contentY > 0, "the entry reached with the keys is in sight");
            box.menu.close();
        }
        function test_menu_over_the_whole_window() {
            const box = createTemporaryObject(narrowMenu, root, { x: 60, y: 40, width: 100, height: 100 });
            box.menu.overWindow = true;
            box.menu.open(10, 10, [{ id: "z", label: "Z" }]);
            const panel = box.menu.children.find(c => c.back !== undefined);
            verify(box.menu.width > 100, "not held in the item it was declared in");
            const at = panel.mapToItem(box, 0, 0);
            compare(at.x, 10);
            compare(at.y, 10);
            box.visible = false;
            compare(box.menu.visible, false, "gone with its page");
        }
        function test_menu_submenu_skips_separators_and_unavailable_entries() {
            menu.openAt(20, 20, [{ id: "m", label: "More", children: [{ id: "x", label: "X" }, { separator: true }, { id: "n", label: "N", enabled: false }, { id: "y", label: "Y" }] }]);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Return);
            compare(menuSpy.signalArguments[0][0], "y");
        }
        function test_value_field_accepts_only_what_is_right() {
            valueSpy.clear();
            valueClosed.clear();
            valueCard.open(20, 20, "");
            compare(valueCard.problem, "", "nothing typed, nothing wrong yet");
            valueCard.field.text = "1";
            compare(valueCard.problem, "Start with a letter");
            keyClick(Qt.Key_Return);
            compare(valueSpy.count, 0);
            valueCard.field.text = " late ";
            keyClick(Qt.Key_Return);
            compare(valueSpy.signalArguments[0][0], "late");
            compare(valueCard.visible, false);
            valueCard.open(20, 20, "late");
            keyClick(Qt.Key_Escape);
            compare(valueCard.visible, false);
            compare(valueSpy.count, 1, "Esc accepts nothing");
            compare(valueClosed.count, 1);
        }
        // Hovering from an entry with a submenu to one without: current changes before subOpen, the submenu must not
        // read the missing children (TypeError in the incident of Casier)
        function test_menu_hover_from_submenu_to_plain_entry() {
            failOnWarning(/TypeError/);
            menu.openAt(20, 20, [{ id: "m", label: "More", children: [{ id: "x", label: "X" }] }, { id: "p", label: "Plain" }]);
            menu.current = 0;
            menu.subOpen = true;
            menu.current = 1;
            menu.subOpen = false;
            compare(menu.visible, true);
            keyClick(Qt.Key_Escape);
        }
        // Drawn by Shapes: it must show under the software renderer of the Filigrane session too
        function test_icon_is_drawn() {
            wait(100);
            const g = grabImage(ico);
            let lit = 0;
            for (let x = 0; x < 24; ++x) for (let y = 0; y < 24; ++y) { const c = g.pixel(x, y); if (c.a > 0.3) lit++; }
            verify(lit > 10, "the x icon has pixels: " + lit);
        }
        function test_avatar_with_a_picture_draws_it() {
            tryVerify(() => avatarPic.loaded, 3000, "the picture is not loaded");
            wait(100);
            const g = grabImage(avatarPic);
            const c = g.pixel(20, 20);
            // The gradient is red to blue: the middle is neither the grey of the initial's disc nor transparent
            verify(c.r > 0.15 || c.b > 0.15, "the picture is not drawn: " + c);
        }
        function test_avatar_without_a_picture_shows_the_initial() {
            compare(avatar.loaded, false);
        }
        function test_tooltip_opens_after_a_delay_and_not_when_blocked() {
            tooltip.show(anchorItem, { title: "T", text: "x" });
            compare(tooltip.shown, false, "not at once");
            tryCompare(tooltip, "shown", true, 1500);
            tooltip.hide(anchorItem);
            compare(tooltip.shown, false);
            tooltip.blocked = true;
            tooltip.show(anchorItem, { title: "T", text: "x" });
            wait(550);
            compare(tooltip.shown, false, "nothing while a panel is open");
            tooltip.blocked = false;
            tooltip.show(anchorItem, {});
            wait(550);
            compare(tooltip.shown, false, "an empty card is never shown");
        }
        function test_panel_toggles_and_closes_with_esc() {
            panel.toggle(anchorItem);
            compare(panel.opened, true);
            panel.toggle(anchorItem);
            compare(panel.opened, false, "the same item again closes it");
            panel.openAt(anchorItem);
            keyClick(Qt.Key_Escape);
            compare(panel.opened, false);
        }
        function test_panel_gear_opens_the_settings_page() {
            panel.openAt(anchorItem);
            const card = panel.children[1];
            const g = card.mapToItem(root, card.width - 14, 14);
            mouseClick(root, g.x, g.y);
            compare(gearSpy.count, 1);
            compare(gearSpy.signalArguments[0][0], "sound");
            compare(panel.opened, false, "the panel closes first");
        }
        function test_panel_click_elsewhere_closes() {
            panel.openAt(anchorItem);
            mouseClick(root, 2, root.height - 2);
            compare(panel.opened, false);
        }
        function test_settings_pages_and_esc() {
            settings.open("b");
            compare(settings.opened, true);
            compare(settings.page, "b");
            settings.open("unknown");
            compare(settings.page, "b", "an unknown page keeps the current one");
            keyClick(Qt.Key_Escape);
            compare(settings.opened, false);
            compare(settingsClosed.count, 1);
        }
        function test_button_keyboard() {
            btn.forceActiveFocus();
            keyClick(Qt.Key_Return);
            compare(btnSpy.count, 1);
        }
    }
}
