// Ornaments of a theme ([decor]): the window is inset and turns transparent under a theme with a frame, and comes back whole
// when the theme changes; without them nothing is drawn.
import QtQuick
import QtQuick.Controls
import QtTest
import Fili.UI

Item {
    id: root
    readonly property bool kitReady: { FiliHost.backend = backend; return true; }
    width: 200
    height: 200

    QtObject {
        id: backend
        property bool light: false
        property string accent: "default"
        property int settingsRev: 0
        property bool keyNav: false
        property var decor: ({})
        function themeJson() {
            const x = new XMLHttpRequest();
            x.open("GET", Qt.resolvedUrl("../demo/theme.json"), false);
            x.send();
            return JSON.stringify(Object.assign(JSON.parse(x.responseText), { decor: { dark: decor } }));
        }
    }
    Component {
        id: app
        ApplicationWindow {
            width: 300
            height: 200
            visible: true
            color: "#123456"
            FiliWindowDecor { objectName: "a" }
            FiliWindowDecor { objectName: "b" }
        }
    }
    FiliOrnament { id: strip; slot: "window_top"; tiled: true; width: 150 }
    FiliOrnament { id: figures; slot: "window_figures"; whole: true; width: natural.width * 2.5 }
    TestCase {
        name: "decor"
        when: windowShown
        function set(d) { backend.decor = d; backend.settingsRev++; }
        function layers(w) { return Array.from(w.contentItem.parent.children).filter(c => c.objectName === "fili-window-decor"); }
        function drawn(o) { return Array.from(o.children).filter(c => c.visible && c.source !== undefined && c.source != ""); }
        // The parts of a strip: [x, width, copies side by side, width of a copy]
        function parts(o) {
            return Array.from(o.children).filter(c => c.clip !== undefined && c.span !== undefined).map(p => {
                const images = Array.from(p.children).filter(c => c.source !== undefined);
                return [p.x, p.width, images.length, images[0].width];
            });
        }
        // The two ends of a strip lie on its ends, and the repeated part stops in the middle of them
        function test_strip_tapers_off_at_both_ends() {
            const file = Qt.resolvedUrl("avatar.png").toString();
            set({ window_top: file, window_top_slice: 10, window_figures: file });
            tryVerify(() => parts(strip).length === 3);
            const middle = strip.natural.width - 20;
            compare(parts(strip), [[5, 140, Math.ceil(140 / middle), middle], [0, 10, 1, 10], [140, 10, 1, 10]]);
            // Never a figure cut in two
            tryVerify(() => drawn(figures).length === 2);
            for (const i of drawn(figures))
                verify(i.x >= 0 && i.x + i.width <= figures.width);
            set({ window_top: file });
            tryVerify(() => parts(strip).length === 1);
            set({});
        }
        // A picture named @2x is drawn at half its pixels, once over the height (Image.Tile drew it twice)
        function test_dense_picture_is_repeated_at_its_size() {
            set({ window_top: Qt.resolvedUrl("strip@2x.png").toString() });
            tryVerify(() => parts(strip).length === 1);
            compare([strip.natural.width, strip.natural.height], [20, 10]);
            tryVerify(() => { const c = grabImage(strip); return c.red(5, 2) > 200 && c.blue(5, 7) > 200 && c.red(5, 7) < 50; });
            compare(parts(strip)[0], [0, 150, 8, 20]);
            set({});
        }
        function test_frame_follows_the_theme() {
            const file = Qt.resolvedUrl("avatar.png").toString();
            set({ window_frame: file, window_frame_slice: 4, window_frame_width: 6, window_top: file, window_top_inset: 30 });
            const w = app.createObject(null);
            tryVerify(() => layers(w).length === 1);
            tryCompare(w, "topPadding", 30);
            compare(w.leftPadding, 6);
            compare(w.bottomPadding, 6);
            compare(w.contentItem.y, 30);
            compare(w.contentItem.height, 200 - 30 - 6);
            compare(layers(w)[0].height, 200);
            tryVerify(() => w.color.a === 0);
            set({});
            tryCompare(w, "topPadding", 0);
            compare(w.leftPadding, 0);
            compare(w.color.toString(), "#123456");
            verify(!layers(w)[0].visible);
            // Switched while open: the window has no transparency of its own to rely on, or keeps the one it was created with
            set({ window_frame: file, window_frame_width: 6 });
            tryCompare(w, "topPadding", 6);
            w.destroy();
            set({});
        }
    }
}
