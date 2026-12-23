pragma Singleton
// Tokens of the fili-shell (dotfiles/config/quickshell/FiliTheme.qml), without Quickshell: same names; default values
// identical to themes/filigrane.toml. Everything comes from FiliHost.backend (the application calls fili_ui::theme::theme_json).
import QtQuick

QtObject {
    readonly property var host: FiliHost.backend
    readonly property bool light: host ? host.light : false
    readonly property string accent: host ? host.accent : "default"

    // Merged theme (fili_ui::theme): themes/filigrane.toml < the theme in use < theme.toml < ~/.config/filigrane/<app>.toml (sections [theme],
    // [theme.dark], [theme.light], [theme.accents]); the keys are in English, the token names are the shell's
    // Re-read when the settings files change (host.settingsRev): a font or colour edited by hand, or chosen in Settings, shows at once
    readonly property var theme: { if (!host) return ({ dark: ({}), light: ({}), accents: ({ default: ["#fff", "#fff", "#000", "#000"] }) }); const rev = host.settingsRev; return JSON.parse(host.themeJson()); }
    // Ornaments of the theme in use for the mode ([decor]: slot -> file address, or a number); empty for most themes
    readonly property var decor: (theme.decor && theme.decor[light ? "light" : "dark"]) || ({})
    readonly property var m: light ? theme.light : theme.dark
    readonly property color background: m.background
    readonly property color backgroundDeep: m.background_deep
    readonly property color surface: m.surface
    readonly property color surfaceHover: m.surface_hover
    readonly property color surfaceActive: m.surface_active
    readonly property color border: m.border
    // Lines that split the window into parts (header, sidebar, footer, list rows): half the weight of a control border
    readonly property color divider: alpha(border, 0.5)
    readonly property color muted: m.muted
    readonly property color textSecondary: m.text_secondary
    // Accent color (fili-theme accent): [dark, dark bright, light, light bright]; default = text color in dark mode, black (background) in light mode.
    // An `accent` set in the mode takes precedence.
    readonly property var accentTones: theme.accents
    readonly property var tone: accentTones[accent] || accentTones.default
    readonly property color accentColor: m.accent || (light ? tone[2] : tone[0])
    readonly property color accentBright: m.accent_bright || (light ? tone[3] : tone[1])
    readonly property color text: m.text
    readonly property color warning: m.warning
    readonly property color danger: m.danger
    readonly property color success: m.success
    readonly property color secondary: m.secondary
    readonly property color info: m.info
    // The theme's shade of each colour, for what is not a role (tags, charts, file kinds)
    readonly property color red: m.red
    readonly property color orange: m.orange
    readonly property color yellow: m.yellow
    readonly property color green: m.green
    readonly property color cyan: m.cyan
    readonly property color blue: m.blue
    readonly property color magenta: m.magenta
    // Selection: a lighter tone of the theme, a wash of the text colour strong enough to stand out from the background (no
    // accent: a selected row or text is a state, the accent is kept for the main action). It follows the mode and never jumps
    // a full luminosity step. Hover is fainter; selected + hover and pressed are a little stronger.
    readonly property color hoverFill: alpha(text, 0.06)
    readonly property color selection: alpha(text, 0.11)
    readonly property color selectionHover: alpha(text, 0.14)
    readonly property color selectionPressed: alpha(text, 0.17)
    readonly property color selectionText: alpha(text, 0.30)
    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    readonly property string font: m.font
    readonly property string mono: m.mono
    readonly property string icons: m.icons
    readonly property int size: m.size
    readonly property int sizeList: m.size_list
    readonly property int sizeSmall: m.size_small
    readonly property int sizeLabel: m.size_label
    readonly property int sizeTitle: m.size_title
    // Fallback: the theme is read once before the application has set FiliHost.backend (an empty theme gives 0, invalid for a font)
    readonly property int weightAccent: m.weight_accent || 600
    readonly property int radiusMark: m.radius_mark
    readonly property int radiusControl: m.radius_control
    readonly property int radiusWindow: m.radius_window
    readonly property int borderWidth: m.border_width
    readonly property int space1: m.space_1
    readonly property int space2: m.space_2
    readonly property int space3: m.space_3
    readonly property int space4: m.space_4
    readonly property int space5: m.space_5
    readonly property int space6: m.space_6

    // Specific to the fili-* windows (to be validated): list and sidebar row, list icon, bars
    readonly property int rowHeight: m.row_height
    readonly property int sideRowHeight: m.side_row_height
    readonly property int iconSize: m.icon_size
    // Outer margin of the window: navigation capsule, glyphs and headings of the sidebar, breadcrumb,
    // search and selection info align on it
    readonly property int margin: m.margin
    readonly property int toolbarHeight: m.toolbar_height
    readonly property int statusHeight: m.status_height
    readonly property int sidebarWidth: m.sidebar_width
    // The folded sidebar (a rail of icons and counts); a theme file without these keys gets the defaults
    readonly property int sideFoldedWidth: m.side_folded_width ?? 72
    readonly property int sideFoldedRowHeight: m.side_folded_row_height ?? 50
    // The gap that stands for the title of a section while the sidebar is folded
    readonly property int sideGroupGap: m.side_group_gap ?? 24
    // Tab row and tab (shared by every fili-* application)
    readonly property int tabBarHeight: m.tab_bar_height
    readonly property int tabHeight: m.tab_height
}
