// Share sheet: hands files to an application (marked `draft`: it opens with them, nothing is sent) or sends them to a
// device (Bluetooth, LocalSend, AirDrop), through `fili-share` (Filigrane). No application is named here: each one declares
// its name, its `hint` and the extensions it `accepts`. A FiliDialog with the destinations on top and,
// under the chosen one, its peers (conversations, devices): a click or Enter on a peer sends. A destination without peers
// (`direct`) has a main button instead; a peer chosen with ↑ ↓ is taken with Enter. The backend runs fili-share (docs/host-contract.md):
//     shareProtocols()                         -> signal shareProtocolsReady(json)   (fili-share protocols --apps)
//     sharePeers(proto, tag)                   -> signal sharePeersReady(proto, tag, json)
//     shareSend(proto, id, name, paths)        paths joined by "\n"; fili-share notifies the end itself
// Use: FiliShareSheet { id: share; onSent: name => notice(...) } then share.open([path, ...]). Parent it to the window.
pragma ComponentBehavior: Bound
import QtQuick

FiliDialog {
    id: sheet
    property var paths: []
    property var protocols: []
    property string proto: ""
    property var peers: []
    property bool loading: false
    // The peer chosen with ↑ ↓ (-1: none; the list's own currentIndex jumps to 0 whenever the model changes)
    property int cursor: -1
    // Destinations left out when they are unavailable (AirDrop needs a radio most computers lack)
    property var hideUnavailable: ["airdrop"]
    readonly property var current: protocols.find(p => p.id === proto) || null
    readonly property bool direct: current !== null && current.available && current.direct === true
    // An application: it only opens with the files, the user finishes there
    readonly property bool draft: current !== null && current.draft === true
    // Files handed to a device: not emitted for an application, whose window opening says it all
    signal sent(string name)

    // `accepts`: the extensions a destination takes, none listed meaning any file
    function takes(p) {
        const a = p.accepts || [];
        return a.length === 0 || paths.every(f => a.includes(f.slice(f.lastIndexOf(".") + 1).toLowerCase()));
    }

    title: paths.length === 1 ? FiliHost.tr("Share “%1”").replace("%1", paths[0].split("/").pop())
                              : FiliHost.tr("Share %1 files").replace("%1", paths.length)
    cardWidth: 440
    // The main button: open the application (no peers), or send to the peer chosen with the keyboard (Enter)
    readonly property bool peerChosen: !loading && cursor >= 0 && cursor < peers.length
    showConfirm: direct || peerChosen
    confirmLabel: (direct || draft) && current ? FiliHost.tr("Open in %1").replace("%1", current.label) : FiliHost.tr("Send")
    onAccepted: direct ? send({ id: "-", name: current.label }) : peerChosen ? send(peers[cursor]) : undefined

    function open(files) {
        paths = files || [];
        protocols = [];
        peers = [];
        cursor = -1;
        proto = "";
        loading = true;
        visible = true;
        forceActiveFocus();
        FiliHost.backend.shareProtocols();
    }
    function choose(id) {
        proto = id;
        peers = [];
        cursor = -1;
        if (current && current.available && !current.direct) {
            loading = true;
            FiliHost.backend.sharePeers(id, "sheet");
        } else {
            loading = false;
        }
    }
    function send(peer) {
        FiliHost.backend.shareSend(proto, peer.id, peer.name, paths.join("\n"));
        const app = draft;
        if (visible)
            close();
        if (!app)
            sent(peer.name);
    }

    Keys.onUpPressed: if (peers.length > 0) { cursor = Math.max(0, cursor - 1); list.positionViewAtIndex(cursor, ListView.Contain); }
    Keys.onDownPressed: if (peers.length > 0) { cursor = Math.min(peers.length - 1, cursor + 1); list.positionViewAtIndex(cursor, ListView.Contain); }

    Connections {
        target: FiliHost.backend
        ignoreUnknownSignals: true
        function onShareProtocolsReady(json) {
            if (!sheet.visible)
                return;
            let all = [];
            try { all = JSON.parse(json); } catch (e) {}
            all = all.filter(p => (p.available || !sheet.hideUnavailable.includes(p.id)) && sheet.takes(p));
            sheet.protocols = all;
            const first = all.find(p => p.available) || all[0];
            if (first)
                sheet.choose(first.id);
            else
                sheet.loading = false;
        }
        function onSharePeersReady(p, tag, json) {
            if (tag !== "sheet" || !sheet.visible || p !== sheet.proto)
                return;
            try { sheet.peers = JSON.parse(json); } catch (e) { sheet.peers = []; }
            sheet.loading = false;
        }
    }

    // Destinations: a Flow, so that they wrap instead of overflowing a narrow card
    Flow {
        width: parent.width
        spacing: FiliTheme.space2
        Repeater {
            model: sheet.protocols
            FiliButton {
                required property var modelData
                label: modelData.label
                primary: modelData.id === sheet.proto
                opacity: modelData.available ? 1 : 0.5
                onClicked: sheet.choose(modelData.id)
            }
        }
    }
    Text {
        visible: text !== ""
        width: parent.width
        wrapMode: Text.Wrap
        text: sheet.loading ? FiliHost.tr("Searching…")
              : sheet.protocols.length === 0 ? FiliHost.tr("Nothing to share with: fili-share is missing.")
              : !sheet.current ? ""
              : !sheet.current.available ? sheet.current.why
              : sheet.direct ? sheet.current.hint || FiliHost.tr("%1 opens with the selection.").replace("%1", sheet.current.label)
              : sheet.peers.length > 0 ? sheet.current.hint || ""
              : sheet.draft ? FiliHost.tr("Nothing to choose in %1 yet.").replace("%1", sheet.current.label)
              : sheet.proto === "bluetooth" ? FiliHost.tr("No paired device. Pair one in the Bluetooth panel.")
              : sheet.proto === "localsend" ? FiliHost.tr("No device found on this network. LocalSend must be open on the other device.")
              : FiliHost.tr("No device found.")
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeList
        color: FiliTheme.textSecondary
    }
    // Peers: what the application offers, or devices, a click chooses one
    Item {
        visible: !sheet.loading && sheet.peers.length > 0
        width: parent.width
        height: visible ? Math.min(list.contentHeight, 26 * 8) : 0
        ListView {
            id: list
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            model: sheet.loading ? [] : sheet.peers
            KineticScroll {}
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                width: list.width
                height: 26
                radius: FiliTheme.radiusControl
                color: area.pressed ? FiliTheme.selectionPressed : sheet.cursor === index ? FiliTheme.selection : area.containsMouse ? FiliTheme.hoverFill : "transparent"
                Text {
                    anchors { left: parent.left; leftMargin: FiliTheme.space2; right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                    text: row.modelData.name
                    elide: Text.ElideRight
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                    color: FiliTheme.text
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: sheet.send(row.modelData)
                }
                Accessible.role: Accessible.Button
                Accessible.name: row.modelData.name
            }
        }
        FiliScrollBar {
            flick: list
            anchors { top: list.top; bottom: list.bottom; right: list.right }
        }
    }
}
