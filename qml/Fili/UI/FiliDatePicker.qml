// A date chosen on a small calendar, with an hour if wanted, or a range of days (a second click on another day ends it,
// "End" times it). The value is written "2026-12-24", "2026-12-24 09:30" or "2026-12-24 09:30 → 2026-12-26 18:00" and given
// back (`picked`) when the card closes, if it changed. Esc or a click elsewhere closes.
import QtQuick

Item {
    id: picker
    // What the card opened on, and what it holds now
    property string value: ""
    property var target: null
    signal picked(string value)
    signal closed()

    visible: false
    anchors.fill: parent
    focus: visible
    z: 100
    readonly property int cardWidth: 256

    // The days of the range, as Date at noon (no summer-time slip); null when none
    property var start: null
    property var end: null
    property bool timed: false
    property string startTime: "09:00"
    property string endTime: ""
    property int viewYear: 2026
    property int viewMonth: 0
    property string opened: ""

    function pad(n) { return (n < 10 ? "0" : "") + n; }
    function day(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()); }
    function same(a, b) { return a && b && a.getTime() === b.getTime(); }
    function at(y, m, d) { return new Date(y, m, d, 12); }
    function parse(text) {
        const m = text.match(/^(\d{4})-(\d{2})-(\d{2})(?: (\d{2}:\d{2}))?(?: → (\d{4})-(\d{2})-(\d{2})(?: (\d{2}:\d{2}))?)?$/);
        if (!m)
            return null;
        return { start: at(+m[1], +m[2] - 1, +m[3]), startTime: m[4] || "", end: m[5] ? at(+m[5], +m[6] - 1, +m[7]) : null, endTime: m[8] || "" };
    }
    function open(x, y, text) {
        const p = parse(text.trim());
        const now = new Date();
        start = p ? p.start : null;
        end = p ? p.end : null;
        timed = p ? p.startTime !== "" || p.endTime !== "" : false;
        startTime = p && p.startTime !== "" ? p.startTime : "09:00";
        endTime = p ? p.endTime : "";
        const shown = start || now;
        viewYear = shown.getFullYear();
        viewMonth = shown.getMonth();
        opened = text.trim();
        card.x = Math.max(FiliTheme.space1, Math.min(x, width - cardWidth - FiliTheme.space1));
        card.wanted = y;
        visible = true;
        forceActiveFocus();
    }
    // What the card says now
    readonly property string current: {
        if (!start)
            return "";
        const ok = t => /^([01]\d|2[0-3]):[0-5]\d$/.test(t);
        const t1 = timed && ok(startTime) ? " " + startTime : "";
        const t2 = timed && ok(endTime) ? " " + endTime : "";
        const last = end || (t2 !== "" ? start : null);
        return day(start) + t1 + (last ? " → " + day(last) + t2 : "");
    }
    function close() {
        if (!visible)
            return;
        visible = false;
        if (current !== opened)
            picked(current);
        closed();
    }
    function click(d) {
        if (!start || end || d < start) {
            start = d;
            end = null;
        } else if (same(d, start)) {
            end = null;
        } else {
            end = d;
        }
    }
    function step(by) {
        const d = new Date(viewYear, viewMonth + by, 1);
        viewYear = d.getFullYear();
        viewMonth = d.getMonth();
    }
    Keys.onEscapePressed: close()

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: picker.close()
        onWheel: w => w.accepted = true
    }

    Rectangle {
        id: card
        property real wanted: 0
        width: picker.cardWidth
        height: col.implicitHeight + 2 * FiliTheme.space2
        y: Math.max(FiliTheme.space1, Math.min(wanted, picker.height - height - FiliTheme.space1))
        radius: FiliTheme.radiusControl + 2
        color: FiliTheme.surface
        border.width: FiliTheme.borderWidth
        border.color: FiliTheme.border
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: FiliTheme.space2 }
            spacing: FiliTheme.space1

            Item {
                width: parent.width
                height: 26
                Text {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text: "‹"
                    font.pixelSize: FiliTheme.size + 4
                    color: FiliTheme.textSecondary
                    leftPadding: FiliTheme.space1
                    rightPadding: FiliTheme.space1
                    MouseArea { anchors.fill: parent; onClicked: picker.step(-1) }
                    Accessible.role: Accessible.Button
                    Accessible.name: FiliHost.tr("Previous month")
                }
                Text {
                    anchors.centerIn: parent
                    text: Qt.locale().monthName(picker.viewMonth) + " " + picker.viewYear
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                    font.bold: true
                    color: FiliTheme.text
                }
                Text {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: "›"
                    font.pixelSize: FiliTheme.size + 4
                    color: FiliTheme.textSecondary
                    leftPadding: FiliTheme.space1
                    rightPadding: FiliTheme.space1
                    MouseArea { anchors.fill: parent; onClicked: picker.step(1) }
                    Accessible.role: Accessible.Button
                    Accessible.name: FiliHost.tr("Next month")
                }
            }
            Grid {
                id: grid
                columns: 7
                width: parent.width
                readonly property real cell: width / 7
                readonly property int first: Qt.locale().firstDayOfWeek
                // The day the grid starts on: back to the first day of the week
                readonly property var origin: {
                    const f = new Date(picker.viewYear, picker.viewMonth, 1, 12);
                    return new Date(picker.viewYear, picker.viewMonth, 1 - (f.getDay() - first + 7) % 7, 12);
                }
                Repeater {
                    model: 7
                    delegate: Text {
                        required property int index
                        width: grid.cell
                        height: 20
                        horizontalAlignment: Text.AlignHCenter
                        text: Qt.locale().dayName((grid.first + index) % 7, Locale.NarrowFormat)
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                        color: FiliTheme.muted
                    }
                }
                Repeater {
                    model: 42
                    delegate: Rectangle {
                        id: cell
                        required property int index
                        readonly property var date: new Date(grid.origin.getFullYear(), grid.origin.getMonth(), grid.origin.getDate() + index, 12)
                        readonly property bool edge: picker.same(date, picker.start) || picker.same(date, picker.end)
                        readonly property bool inside: picker.start && picker.end && date > picker.start && date < picker.end
                        width: grid.cell
                        height: 26
                        radius: FiliTheme.radiusControl
                        color: edge ? FiliTheme.accentColor : inside ? FiliTheme.selection : cellArea.containsMouse ? FiliTheme.hoverFill : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: cell.date.getDate()
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                            color: cell.edge ? FiliTheme.background : cell.date.getMonth() === picker.viewMonth ? FiliTheme.text : FiliTheme.alpha(FiliTheme.muted, 0.6)
                        }
                        MouseArea {
                            id: cellArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: picker.click(cell.date)
                        }
                    }
                }
            }
            Rectangle { width: parent.width; height: 1; color: FiliTheme.divider }
            Row {
                spacing: FiliTheme.space2
                height: 24
                FiliCheckBox {
                    anchors.verticalCenter: parent.verticalCenter
                    label: FiliHost.tr("Time")
                    checked: picker.timed
                    onToggled: picker.timed = !picker.timed
                }
                Row {
                    visible: picker.timed
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: FiliTheme.space1
                    component Clock: Rectangle {
                        id: clock
                        property alias text: input.text
                        property string hint
                        signal edited(string text)
                        width: 52
                        height: 22
                        radius: FiliTheme.radiusControl
                        color: "transparent"
                        border.width: FiliTheme.borderWidth
                        border.color: !picker.timed || input.text === "" || /^([01]\d|2[0-3]):[0-5]\d$/.test(input.text) ? FiliTheme.border : FiliTheme.danger
                        TextInput {
                            id: input
                            anchors.fill: parent
                            anchors.margins: 3
                            horizontalAlignment: TextInput.AlignHCenter
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                            color: FiliTheme.text
                            selectByMouse: true
                            inputMethodHints: Qt.ImhDigitsOnly
                            validator: RegularExpressionValidator { regularExpression: /^\d{0,2}(:\d{0,2})?$/ }
                            onTextEdited: clock.edited(text)
                            Text {
                                anchors.fill: parent
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                visible: input.text === "" && !input.activeFocus
                                text: clock.hint
                                font: input.font
                                color: FiliTheme.muted
                            }
                        }
                    }
                    Clock { text: picker.startTime; hint: "09:00"; onEdited: t => picker.startTime = t }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "→"; color: FiliTheme.muted }
                    Clock { text: picker.endTime; hint: FiliHost.tr("End"); onEdited: t => picker.endTime = t }
                }
            }
            Item {
                width: parent.width
                height: 26
                Text {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text: FiliHost.tr("Clear")
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                    color: clearArea.containsMouse ? FiliTheme.text : FiliTheme.muted
                    MouseArea {
                        id: clearArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: { picker.start = null; picker.end = null; picker.close(); }
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                }
                Text {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: FiliHost.tr("Done")
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                    font.bold: true
                    color: FiliTheme.text
                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: picker.close() }
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                }
            }
        }
    }
}
