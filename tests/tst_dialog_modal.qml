// A dialog is modal for real: nothing behind it answers to the mouse (any button, the wheel) or is left enabled.
import QtQuick
import QtTest
import Fili.UI

Item {
    id: root
    readonly property bool kitReady: { FiliHost.backend = backend; return true; }
    width: 400
    height: 300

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
    property int hits: 0
    Item {
        id: scene
        anchors.fill: parent
        Item {
            id: behind
            anchors.fill: parent
            MouseArea {
                id: area
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: root.hits++
            }
        }
        FiliTextField { id: field; width: 100 }
        FiliDialog { id: dlg; title: "Modal"; cardWidth: 200 }
    }

    TestCase {
        name: "DialogModal"
        when: windowShown

        function init() { root.hits = 0; dlg.close(); }
        function test_clicks_do_not_pass() {
            mouseClick(scene, 350, 250, Qt.LeftButton);
            compare(root.hits, 1, "sanity: the area answers while the dialog is closed");
            dlg.open();
            // the corner is on the scrim, outside the card; a left click on the scrim closes the dialog, so use the others first
            mouseClick(scene, 395, 295, Qt.RightButton);
            mouseClick(scene, 395, 295, Qt.MiddleButton);
            compare(root.hits, 1, "right and middle clicks stop at the scrim");
            compare(dlg.visible, true);
            mouseClick(scene, 395, 295, Qt.LeftButton);
            compare(root.hits, 1, "a left click closes the dialog and goes no further");
            compare(dlg.visible, false);
        }
        function test_siblings_disabled_while_open() {
            dlg.open();
            compare(behind.enabled, false);
            compare(field.enabled, false);
            compare(dlg.enabled, true);
            dlg.close();
            compare(behind.enabled, true);
            compare(field.enabled, true);
        }
        function test_already_disabled_stays_disabled() {
            field.enabled = false;
            dlg.open();
            dlg.close();
            compare(field.enabled, false, "an item disabled before is not re-enabled");
            field.enabled = true;
        }
    }
}
