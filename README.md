# Fili UI

Shared QML controls and tokens for the Filigrane applications (`fili-*`), following the Filigrane desktop HIG
(`agents/skills/filigrane-ui/` in the Filigrane repository).

Every Filigrane application uses it; the current version is in `Cargo.toml` and `CHANGELOG.md`. See `docs/inventory.md` for what the applications copied by hand and `docs/adoption.md` to use the kit and `docs/host-contract.md` for what an application gives it.

| Part | Components |
|---|---|
| Tokens, link with the application | `FiliTheme`, `FiliHost` |
| Buttons | `FiliButton`, `FiliIconButton`, `FiliViewSwitch` (list / icons) |
| Choices | `FiliSwitch`, `FiliCheckBox`, `FiliRadioButton`, `FiliSelect` |
| Values and fields | `FiliSlider`, `FiliTextField`, `FiliProgressBar` |
| Text | `FiliBlockSelect` (Ctrl + drag: block selection of a read-only text), `FiliTranscript` (the "Text" view: messages as one selectable text) |
| Picking | `FiliPicker` (the set of picked items, Shift+click range), `FiliPickBar` ("3 selected", Copy, Cancel) |
| Dialogs, menus, cards | `FiliDialog`, `FiliShareSheet` (Share: Facteur, Conversations, Bluetooth, LocalSend), `FiliMenu` (context menu with submenus), `FiliIconPicker` (every icon, search and grid), `FiliAboutCard`, `FiliShortcutsCard` |
| Window actions, assistant, logs | `FiliWindowPanel`, `FiliLiaButton`, `FiliDebugPanel` |
| Shell cards | `FiliTooltip` (`FiliTooltipCard`), `FiliPanel` (`FiliPanelSection`, `FiliPanelButton`), `FiliSettings` |
| Pictures, icons, loader | `FiliIcon` (159 line icons), `FiliAvatar`, `FiliSpinner` (the logo's veils) |
| Image editor | `FiliToolStrip` (tools and colours), `FiliOptionsBar`, `FiliDock` with `FiliDockGroup` (tabbed panels), `FiliCurveEditor` (the Curves graph), `FiliLayerRow` (eye, thumbnail, kind) |
| Window anatomy | `FiliHeader`, `FiliNavCapsule`, `FiliSidebar`, `FiliSidebarSection`, `FiliSidebarRow`, `FiliTabBar`, `FiliFooter`, `FiliSplitView`, `FiliSplitDividers`, `FiliPaneTools`, `FiliPaneDrop` |
| Scrolling, focus, window actions | `KineticScroll`, `FiliScrollBar`, `FiliHScrollBar`, `FocusRing`, `WindowGlyph` |

```qml
import Fili.UI

// the application's own object that reads the theme files, set in the FIRST binding of the root item (see below)
readonly property bool kitReady: { FiliHost.backend = Fili; return true; }

FiliButton { label: qsTr("Save"); primary: true; onClicked: save() }
```

`FiliHost.backend` needs `light`, `accent`, `settingsRev`, `keyNav` and `themeJson()`. The kit imports nothing from an
application.

The backend must be set before anything reads `FiliTheme`: a `Component.onCompleted` or a `Binding` child is too late, the
first tokens are 0 and a `ListView` does not move again when its `leftMargin` changes after creation (the sidebar and
list of Casier shifted by a few pixels). Declare the assignment as the first property of the root item.

## Theme reader (`fili_ui::theme`)

Every application reads its theme through the same Rust module, instead of a copy of its own:

```rust
// themeJson() of the backend: the merged {dark, light, accents, terminal, niri, meta} the kit's FiliTheme.qml reads
QString::from(&fili_ui::theme::theme_json(Some("fili-music")))
// The files to watch to follow the theme live (global file, application file, theme in use)
fili_ui::theme::watch_paths(Some("fili-music"))
// [window] header|footer, flags included; a plain setting of fili-music.toml
fili_ui::theme::window_part("fili-music", "header", &args); fili_ui::theme::setting("fili-music", "debug", "incidents")
```

Layers, the strongest first: `~/.config/filigrane/<app>.toml` > `~/.config/filigrane/theme.toml` > the named theme in use
(`[theme] base`, found in `~/.config/filigrane/themes/`, then `$XDG_DATA_HOME/filigrane/themes/` and the system data
folders) > `themes/filigrane.toml`, embedded, which holds every default. A named theme changes the look only (colours,
fonts, type sizes, radii, borders, terminal palette, niri borders, wallpaper), never the layout. The format is in
`docs/themes.md` of the distribution. `fili_ui::theme::check` validates a theme (format and WCAG AA contrast).

The module is plain Rust: `fili-ui = { ..., default-features = false }` builds it without Qt (the `fili-theme` tool).

- `make check`: lint, the theme reader's tests, demo theme in sync with `themes/filigrane.toml`, the headless behaviour tests (`scripts/run-tests.sh`).
- `make demo` (`make demo TAB=5 OPEN=panel` opens a given tab and a card: panel, settings or tooltip): the kit as a whole window (`demo/Demo.qml`): header, sidebar, tabs, footer, every control, the tokens, the type scale, the icons, the dialogs and menus.

No component uses a shader effect (`MultiEffect`, `ShaderEffect`…): the Filigrane session renders Qt Quick in software, where they draw
nothing. The tests refuse them.

License: GPL-3.0-or-later.
