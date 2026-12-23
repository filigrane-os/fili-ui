//! The theme reader shared by every Filigrane application (and by `fili-theme`): one parser, one resolution order.
//!
//! Layers, from the strongest to the weakest; each one tries its `[theme.<mode>]` section, then its `[theme]`:
//!
//! ```text
//! ~/.config/filigrane/<app>.toml  >  ~/.config/filigrane/theme.toml  >  themes/<base>  >  themes/filigrane.toml (embedded)
//! ```
//!
//! The theme in use is `[theme] base = "<id>"` of the global file; it is found in `~/.config/filigrane/themes/` (the
//! user's), then `$XDG_DATA_HOME/filigrane/themes/` and `/usr/share/filigrane/themes/` (the distribution's), as
//! `<id>.toml` or `<id>/theme.toml`. A named theme changes the look only: its layout keys are ignored (see [`is_look`]).
//! Plain Rust with no dependency, no Qt: `default-features = false` builds this module alone.
use std::collections::BTreeMap;
use std::env;
use std::fmt::Write as _;
use std::path::{Path, PathBuf};

/// The reference theme, and the defaults of every key
pub const DEFAULT_THEME: &str = include_str!("../themes/filigrane.toml");
/// Id of the reference theme
pub const DEFAULT_ID: &str = "filigrane";

// ---- Parsing --------------------------------------------------------------------------------------------------

#[derive(Clone, Debug, PartialEq)]
pub enum Val {
    Str(String),
    List(Vec<String>),
}

impl Val {
    pub fn as_str(&self) -> Option<&str> {
        match self {
            Val::Str(s) => Some(s),
            Val::List(_) => None,
        }
    }
}

/// `section -> key -> value`; keys before any section are in the section ""
pub type Sections = BTreeMap<String, BTreeMap<String, Val>>;

fn strip_comment(line: &str) -> &str {
    let mut quoted = false;
    for (i, ch) in line.char_indices() {
        match ch {
            '"' => quoted = !quoted,
            '#' if !quoted => return &line[..i],
            _ => {}
        }
    }
    line
}

fn parse_value(v: &str) -> Val {
    let v = v.trim();
    if let Some(inner) = v.strip_prefix('[').and_then(|r| r.strip_suffix(']')) {
        Val::List(
            inner
                .split(',')
                .map(|x| x.trim().trim_matches('"').trim().to_string())
                .filter(|x| !x.is_empty())
                .collect(),
        )
    } else {
        Val::Str(v.trim_matches('"').trim().to_string())
    }
}

/// The subset of TOML the theme files use: `[section]`, `key = value`, strings, integers, booleans, arrays of strings
/// (an array may span several lines), `#` comments.
pub fn parse_sections(text: &str) -> Sections {
    let mut out = Sections::new();
    let mut section = String::new();
    let mut lines = text.lines();
    while let Some(line) = lines.next() {
        let line = strip_comment(line).trim();
        if let Some(name) = line.strip_prefix('[').and_then(|r| r.strip_suffix(']')) {
            section = name.trim().to_string();
        } else if let Some((k, v)) = line.split_once('=') {
            let mut v = v.trim().to_string();
            while v.starts_with('[') && !v.ends_with(']') {
                let Some(next) = lines.next() else { break };
                v.push(' ');
                v.push_str(strip_comment(next).trim());
            }
            out.entry(section.clone())
                .or_default()
                .insert(k.trim().to_string(), parse_value(&v));
        }
    }
    out
}

fn get<'a>(s: &'a Sections, section: &str, key: &str) -> Option<&'a Val> {
    s.get(section).and_then(|m| m.get(key))
}

fn get_str<'a>(s: &'a Sections, section: &str, key: &str) -> Option<&'a str> {
    get(s, section, key).and_then(Val::as_str)
}

// ---- Keys -----------------------------------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Kind {
    Color,
    Int,
    Str,
}

/// (key, type) of `[theme]` and `[theme.<mode>]`
pub const KEYS: &[(&str, Kind)] = &[
    ("background", Kind::Color),
    ("background_deep", Kind::Color),
    ("surface", Kind::Color),
    ("surface_hover", Kind::Color),
    ("surface_active", Kind::Color),
    ("border", Kind::Color),
    ("muted", Kind::Color),
    ("text_secondary", Kind::Color),
    ("text", Kind::Color),
    ("warning", Kind::Color),
    ("danger", Kind::Color),
    ("success", Kind::Color),
    // Roles added next to the former ones: a second colour that sets apart without drawing the eye, neutral information
    ("secondary", Kind::Color),
    ("info", Kind::Color),
    // Colours by what they are (the theme's own shade of each), for what is not a role: terminal, icons, charts, tags
    ("red", Kind::Color),
    ("orange", Kind::Color),
    ("yellow", Kind::Color),
    ("green", Kind::Color),
    ("cyan", Kind::Color),
    ("blue", Kind::Color),
    ("magenta", Kind::Color),
    ("accent", Kind::Color), // optional: without a value, the accent follows `fili-theme accent`
    ("accent_bright", Kind::Color), // optional
    ("font", Kind::Str),
    ("mono", Kind::Str),
    ("icons", Kind::Str),
    ("size", Kind::Int),
    ("size_list", Kind::Int),
    ("size_small", Kind::Int),
    ("size_label", Kind::Int),
    ("size_title", Kind::Int),
    ("weight_accent", Kind::Int),
    ("radius_mark", Kind::Int),
    ("radius_control", Kind::Int),
    ("radius_window", Kind::Int),
    ("border_width", Kind::Int),
    ("space_1", Kind::Int),
    ("space_2", Kind::Int),
    ("space_3", Kind::Int),
    ("space_4", Kind::Int),
    ("space_5", Kind::Int),
    ("space_6", Kind::Int),
    ("row_height", Kind::Int),
    ("side_row_height", Kind::Int),
    ("icon_size", Kind::Int),
    ("margin", Kind::Int),
    ("toolbar_height", Kind::Int),
    ("status_height", Kind::Int),
    ("sidebar_width", Kind::Int),
    ("tab_bar_height", Kind::Int),
    ("tab_height", Kind::Int),
];

/// The colour keys named after what they are
pub const HUES: &[&str] = &[
    "red", "orange", "yellow", "green", "cyan", "blue", "magenta",
];

/// The keys that say what a colour is for: their value may be the name of a hue (`danger = "red"`)
pub const ROLES: &[&str] = &[
    "accent",
    "accent_bright",
    "secondary",
    "info",
    "success",
    "warning",
    "danger",
];

/// Place of a hue in the 16 ANSI colours of a terminal palette (orange has none)
fn ansi_index(hue: &str) -> Option<usize> {
    ["red", "green", "yellow", "blue", "magenta", "cyan"]
        .iter()
        .position(|h| *h == hue)
        .map(|i| i + 1)
}

fn valid_value(key: &str, kind: Kind, s: &str) -> bool {
    valid(kind, s) || (ROLES.contains(&key) && HUES.contains(&s))
}

/// Keys of `[terminal.<mode>]`
pub const TERMINAL_KEYS: &[(&str, Kind)] = &[
    ("foreground", Kind::Color),
    ("background", Kind::Color),
    ("selection_foreground", Kind::Color),
    ("selection_background", Kind::Color),
];

/// Keys of `[niri]` (pixels): only these, the rest of the niri configuration is not a theme's business
pub const NIRI_KEYS: &[&str] = &["gaps", "focus_ring_width", "border_width", "corner_radius"];

/// A key a named theme may set: colours, fonts, type sizes, weight, radii, border width. The layout (row and bar
/// heights, margins, sidebar width), the spacing scale and the icon font stay those of the reference theme.
pub fn is_look(key: &str) -> bool {
    !key.starts_with("space_")
        && !matches!(
            key,
            "icons"
                | "row_height"
                | "side_row_height"
                | "icon_size"
                | "margin"
                | "toolbar_height"
                | "status_height"
                | "sidebar_width"
                | "tab_bar_height"
                | "tab_height"
        )
}

pub fn valid_color(s: &str) -> bool {
    s.strip_prefix('#')
        .is_some_and(|h| matches!(h.len(), 3 | 6 | 8) && h.chars().all(|c| c.is_ascii_hexdigit()))
}

fn valid(kind: Kind, s: &str) -> bool {
    match kind {
        Kind::Color => valid_color(s),
        Kind::Int => s.parse::<u32>().is_ok(),
        Kind::Str => !s.is_empty(),
    }
}

fn valid_palette(l: &[String]) -> bool {
    l.len() == 16 && l.iter().all(|c| valid_color(c))
}

fn valid_tones(l: &[String]) -> bool {
    l.len() == 4 && l.iter().all(|c| valid_color(c))
}

const MODES: [&str; 2] = ["dark", "light"];

// ---- Paths ----------------------------------------------------------------------------------------------------

fn home() -> String {
    env::var("HOME").unwrap_or_default()
}

/// `~/.config/filigrane`
pub fn config_dir() -> PathBuf {
    let dir = env::var("XDG_CONFIG_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| format!("{}/.config", home()));
    PathBuf::from(dir).join("filigrane")
}

/// `~/.config/filigrane/<app>.toml`
pub fn app_path(app_id: &str) -> PathBuf {
    config_dir().join(format!("{app_id}.toml"))
}

/// `~/.config/filigrane/theme.toml`
pub fn global_path() -> PathBuf {
    config_dir().join("theme.toml")
}

/// `~/.config/filigrane/themes`: the user's themes, which win over the distribution's
pub fn user_themes_dir() -> PathBuf {
    config_dir().join("themes")
}

/// Folders searched for a theme, the first one winning: the user's, then the distribution's
pub fn theme_dirs() -> Vec<PathBuf> {
    let data = env::var("XDG_DATA_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| format!("{}/.local/share", home()));
    let mut dirs = vec![
        user_themes_dir(),
        PathBuf::from(data).join("filigrane/themes"),
    ];
    let system = env::var("XDG_DATA_DIRS")
        .ok()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "/usr/local/share:/usr/share".into());
    dirs.extend(
        system
            .split(':')
            .filter(|d| !d.is_empty())
            .map(|d| PathBuf::from(d).join("filigrane/themes")),
    );
    dirs
}

/// A theme id is a plain name: letters, digits, `-` and `_` (no path)
pub fn valid_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 64
        && id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

/// The file of the theme `id` in `dir`: `<id>.toml`, or `<id>/theme.toml` (a theme that ships a wallpaper)
fn file_in(dir: &Path, id: &str) -> Option<PathBuf> {
    [
        dir.join(format!("{id}.toml")),
        dir.join(id).join("theme.toml"),
    ]
    .into_iter()
    .find(|p| p.is_file())
}

/// The file of the theme `id` in the theme folders; None for an unknown theme (or for `filigrane` when no folder has
/// it: its values are embedded)
pub fn find(id: &str) -> Option<PathBuf> {
    if !valid_id(id) {
        return None;
    }
    theme_dirs().iter().find_map(|d| file_in(d, id))
}

/// The theme in use: `[theme] base` of the global file, `filigrane` when absent or invalid
pub fn base_id(global: &Sections) -> String {
    match get_str(global, "theme", "base") {
        Some(id) if valid_id(id) => id.to_string(),
        _ => DEFAULT_ID.to_string(),
    }
}

fn read(p: &Path) -> String {
    std::fs::read_to_string(p).unwrap_or_default()
}

// ---- Resolution -----------------------------------------------------------------------------------------------

/// The four layers of an application's theme, parsed
#[derive(Clone, Debug, Default)]
pub struct Layers {
    pub app: Sections,
    pub global: Sections,
    pub base: Sections,
    pub defaults: Sections,
    /// Id of the theme in use (`[theme] base`, `filigrane` by default)
    pub base_id: String,
    /// The file of that theme; None when it was not found (or is the embedded `filigrane`)
    pub base_path: Option<PathBuf>,
    /// False when `[theme] base` names a theme that cannot be found: the reference look is used, and says so
    pub base_found: bool,
}

impl Layers {
    /// The files of `app_id` (None: no application file, e.g. for the shell and `fili-theme`)
    pub fn load(app_id: Option<&str>) -> Layers {
        let app = app_id.map(|a| read(&app_path(a))).unwrap_or_default();
        let global = read(&global_path());
        let id = base_id(&parse_sections(&global));
        let path = find(&id);
        let base = path.as_deref().map(read).unwrap_or_default();
        let mut l = Layers::from_texts(&app, &global, &base);
        l.base_found = path.is_some() || id == DEFAULT_ID;
        l.base_path = path;
        l
    }

    /// The layers from their texts (tests, previews): `base` is the text of the theme in use
    pub fn from_texts(app: &str, global: &str, base: &str) -> Layers {
        let global = parse_sections(global);
        Layers {
            app: parse_sections(app),
            base_id: base_id(&global),
            global,
            base: parse_sections(base),
            defaults: parse_sections(DEFAULT_THEME),
            base_path: None,
            base_found: true,
        }
    }

    /// The same layers with another theme in use (the live preview of Settings)
    #[must_use]
    pub fn with_base(mut self, id: &str, base: &str) -> Layers {
        self.base_id = id.to_string();
        self.base = parse_sections(base);
        self.base_path = None;
        self.base_found = true;
        self
    }

    /// Modes the theme in use draws (`[meta] modes`); the other mode falls back to the reference theme
    pub fn base_modes(&self) -> Vec<String> {
        match get(&self.base, "meta", "modes") {
            Some(Val::List(l)) if !l.is_empty() => l.clone(),
            _ => MODES.iter().map(std::string::ToString::to_string).collect(),
        }
    }

    fn base_draws(&self, mode: &str) -> bool {
        self.base_modes().iter().any(|m| m == mode)
    }

    /// The value of `key` for `mode`, its type checked, through the layers
    pub fn value(&self, mode: &str, key: &str, kind: Kind) -> Option<String> {
        let section = format!("theme.{mode}");
        let base_ok = is_look(key) && self.base_draws(mode);
        let order: [(&Sections, &str, bool); 8] = [
            (&self.app, &section, true),
            (&self.app, "theme", true),
            (&self.global, &section, true),
            (&self.global, "theme", true),
            (&self.base, &section, base_ok),
            (&self.base, "theme", base_ok),
            (&self.defaults, &section, true),
            (&self.defaults, "theme", true),
        ];
        let mut found = None;
        for (i, (s, sec, on)) in order.iter().enumerate() {
            if !on {
                continue;
            }
            found = get_str(s, sec, key)
                .filter(|v| valid_value(key, kind, v))
                .map(str::to_string);
            // A theme that gives a terminal palette but does not name its colours: the palette's, before the reference's
            if found.is_none() && i == 5 && self.base_draws(mode) {
                found = self.palette_colour(mode, key);
            }
            if found.is_some() {
                break;
            }
        }
        match found {
            Some(name) if kind == Kind::Color && HUES.contains(&name.as_str()) => {
                self.value(mode, &name, Kind::Color)
            }
            v => v,
        }
    }

    /// The colour of `hue` in the terminal palette of the theme in use
    fn palette_colour(&self, mode: &str, hue: &str) -> Option<String> {
        let at = ansi_index(hue)?;
        match get(&self.base, &format!("terminal.{mode}"), "palette") {
            Some(Val::List(l)) if valid_palette(l) => Some(l[at].clone()),
            _ => None,
        }
    }

    /// Accent tones by name: [dark, dark bright, light, light bright]. The theme's tones complete or replace the
    /// reference's; its `[meta] accent` becomes `default` (the accent while the user has not picked one); the user's own
    /// `[theme.accents]` come last.
    pub fn accents(&self) -> BTreeMap<String, Vec<String>> {
        let mut out = BTreeMap::new();
        let add = |s: &Sections, out: &mut BTreeMap<String, Vec<String>>| {
            for (name, v) in s.get("theme.accents").into_iter().flatten() {
                if let Val::List(l) = v
                    && valid_tones(l)
                {
                    out.insert(name.clone(), l.clone());
                }
            }
        };
        add(&self.defaults, &mut out);
        add(&self.base, &mut out);
        if let Some(name) = get_str(&self.base, "meta", "accent")
            && let Some(t) = out.get(name).cloned()
        {
            out.insert("default".into(), t);
        }
        add(&self.global, &mut out);
        add(&self.app, &mut out);
        out
    }

    /// `[terminal.<mode>]`: palette (16 colours) and the colours of `TERMINAL_KEYS`, through the layers (a theme that
    /// does not draw the mode keeps the reference's)
    pub fn terminal(&self, mode: &str) -> BTreeMap<String, Val> {
        let section = format!("terminal.{mode}");
        let layers: Vec<&Sections> = if self.base_draws(mode) {
            vec![&self.app, &self.global, &self.base, &self.defaults]
        } else {
            vec![&self.app, &self.global, &self.defaults]
        };
        let mut out = BTreeMap::new();
        // Aéroport's former place, [theme.<mode>] palette, still counts in each layer
        let old = format!("theme.{mode}");
        if let Some(p) = layers.iter().find_map(|s| {
            [section.as_str(), old.as_str()]
                .iter()
                .find_map(|sec| match get(s, sec, "palette") {
                    Some(Val::List(l)) if valid_palette(l) => Some(l.clone()),
                    _ => None,
                })
        }) {
            out.insert("palette".into(), Val::List(p));
        }
        for (key, kind) in TERMINAL_KEYS {
            if let Some(v) = layers
                .iter()
                .filter_map(|s| get_str(s, &section, key))
                .find(|v| valid(*kind, v))
            {
                out.insert(key.to_string(), Val::Str(v.to_string()));
            }
        }
        out
    }

    /// `[niri]` widths: the global file over the theme over the reference
    pub fn niri(&self) -> BTreeMap<String, u32> {
        let mut out = BTreeMap::new();
        for key in NIRI_KEYS {
            if let Some(n) = [&self.global, &self.base, &self.defaults]
                .iter()
                .filter_map(|s| get_str(s, "niri", key))
                .find_map(|v| v.parse::<u32>().ok().filter(|n| *n <= 64))
            {
                out.insert(key.to_string(), n);
            }
        }
        out
    }

    /// `[wallpaper] dark|light` of the theme in use, as an absolute path to an existing file; None = Filigrane's
    pub fn wallpaper(&self, mode: &str) -> Option<PathBuf> {
        let name = get_str(&self.base, "wallpaper", mode)?;
        if name.is_empty() || name.contains("..") || name.starts_with('/') {
            return None;
        }
        let p = self.base_path.as_deref()?.parent()?.join(name);
        p.is_file().then_some(p)
    }

    /// `[decor]` of the theme in use for a mode (`[decor.<mode>]` over `[decor]`): the ornaments as `file://` addresses,
    /// the numbers as they are. A name that is not valid, or whose file is missing, is left out.
    pub fn decor(&self, mode: &str) -> BTreeMap<String, String> {
        let mut out = BTreeMap::new();
        let Some(dir) = self.base_path.as_deref().and_then(Path::parent) else {
            return out;
        };
        if !self.base_modes().iter().any(|m| *m == mode) {
            return out;
        }
        let own = format!("decor.{mode}");
        let value =
            |key| get_str(&self.base, &own, key).or_else(|| get_str(&self.base, "decor", key));
        for key in DECOR_FILES {
            if let Some(name) = value(key).filter(|n| valid_ornament(n)) {
                let p = dir.join(name);
                if p.is_file() {
                    out.insert((*key).to_string(), file_url(&p));
                }
            }
        }
        for (key, max) in DECOR_NUMBERS {
            if let Some(n) = value(key)
                .and_then(|v| v.parse::<u32>().ok())
                .filter(|n| n <= max)
            {
                out.insert((*key).to_string(), n.to_string());
            }
        }
        out
    }

    /// Display name of the theme in use
    pub fn base_name(&self) -> String {
        get_str(&self.base, "meta", "name").map_or_else(
            || {
                if self.base_id == DEFAULT_ID {
                    "Filigrane".into()
                } else {
                    self.base_id.clone()
                }
            },
            str::to_string,
        )
    }

    /// Every token of `mode`, merged, plus the accent of the user (`accent`: a name of [`Layers::accents`]) resolved
    /// into `accent` and `accent_bright` when no layer fixes them
    pub fn resolve(&self, mode: &str, accent: &str) -> BTreeMap<String, String> {
        let mut out = BTreeMap::new();
        for (key, kind) in KEYS {
            if let Some(v) = self.value(mode, key, *kind) {
                out.insert(key.to_string(), v);
            }
        }
        let accents = self.accents();
        let tones = accents.get(accent).or_else(|| accents.get("default"));
        let light = mode == "light";
        if let Some(t) = tones {
            out.entry("accent".into())
                .or_insert_with(|| t[if light { 2 } else { 0 }].clone());
            out.entry("accent_bright".into())
                .or_insert_with(|| t[if light { 3 } else { 1 }].clone());
        }
        out
    }

    /// The JSON the applications' QML reads (`FiliTheme.qml` of the kit):
    /// `{"dark":{..},"light":{..},"accents":{..},"terminal":{"dark":{..},"light":{..}},"niri":{..},"meta":{..}}`
    pub fn json(&self) -> String {
        let mut out = String::from("{");
        for mode in MODES {
            let _ = write!(out, "{}:{{", json_str(mode));
            let mut first = true;
            for (key, kind) in KEYS {
                let Some(v) = self.value(mode, key, *kind) else {
                    continue;
                };
                if !first {
                    out.push(',');
                }
                first = false;
                out.push_str(&json_str(key));
                out.push(':');
                out.push_str(&if *kind == Kind::Int { v } else { json_str(&v) });
            }
            out.push_str("},");
        }
        out.push_str("\"accents\":{");
        out.push_str(
            &self
                .accents()
                .iter()
                .map(|(n, l)| format!("{}:{}", json_str(n), json_list(l)))
                .collect::<Vec<_>>()
                .join(","),
        );
        out.push_str("},\"terminal\":{");
        let terms: Vec<String> = MODES
            .iter()
            .map(|m| {
                let fields: Vec<String> = self
                    .terminal(m)
                    .iter()
                    .map(|(k, v)| {
                        let v = match v {
                            Val::Str(s) => json_str(s),
                            Val::List(l) => json_list(l),
                        };
                        format!("{}:{v}", json_str(k))
                    })
                    .collect();
                format!("{}:{{{}}}", json_str(m), fields.join(","))
            })
            .collect();
        out.push_str(&terms.join(","));
        out.push_str("},\"niri\":{");
        out.push_str(
            &self
                .niri()
                .iter()
                .map(|(k, v)| format!("{}:{v}", json_str(k)))
                .collect::<Vec<_>>()
                .join(","),
        );
        out.push_str("},\"decor\":{");
        let decors: Vec<String> = MODES
            .iter()
            .map(|m| {
                let fields: Vec<String> = self
                    .decor(m)
                    .iter()
                    .map(|(k, v)| {
                        let number = DECOR_NUMBERS.iter().any(|(n, _)| n == k);
                        let v = if number { v.clone() } else { json_str(v) };
                        format!("{}:{v}", json_str(k))
                    })
                    .collect();
                format!("{}:{{{}}}", json_str(m), fields.join(","))
            })
            .collect();
        out.push_str(&decors.join(","));
        out.push_str("},\"meta\":{");
        let _ = write!(
            out,
            "\"id\":{},\"name\":{},\"found\":{}",
            json_str(&self.base_id),
            json_str(&self.base_name()),
            self.base_found
        );
        out.push_str("}}");
        out
    }
}

/// The merged theme of an application as JSON (`FiliHost.backend.themeJson()`); `app_id` None for no application file
pub fn theme_json(app_id: Option<&str>) -> String {
    Layers::load(app_id).json()
}

/// The merged values of one mode (see [`Layers::resolve`])
pub fn resolve(app_id: Option<&str>, mode: &str, accent: &str) -> BTreeMap<String, String> {
    Layers::load(app_id).resolve(mode, accent)
}

/// The files an application watches to follow the theme live: its own file, the global file, the theme in use. A
/// watcher on their folders also sees a file appear; the theme file changes when `[theme] base` does, so the list is
/// asked again after every change.
pub fn watch_paths(app_id: Option<&str>) -> Vec<PathBuf> {
    let mut out = vec![global_path()];
    if let Some(a) = app_id {
        out.push(app_path(a));
    }
    if let Some(p) = Layers::load(None).base_path {
        out.push(p);
    }
    out
}

// ---- Plain settings -------------------------------------------------------------------------------------------

/// A plain setting of `<app>.toml` (`[section] key = value`, no theme layers; a list is joined with commas)
pub fn setting(app_id: &str, section: &str, key: &str) -> Option<String> {
    match get(&parse_sections(&read(&app_path(app_id))), section, key)? {
        Val::Str(v) => Some(v.clone()),
        Val::List(l) => Some(l.join(",")),
    }
}

/// `[window] header|footer|attention`: the last command-line flag (`--no-<key>` / `--<key>`), then the application's
/// file, then the global file; absent or invalid = on
pub fn window_layers(key: &str, global: &str, app: &str, args: &[String]) -> bool {
    let (on, off) = (format!("--{key}"), format!("--no-{key}"));
    let flag = args.iter().rev().find_map(|a| {
        if *a == off {
            Some(false)
        } else if *a == on {
            Some(true)
        } else {
            None
        }
    });
    let pick = |text: &str| match get_str(&parse_sections(text), "window", key) {
        Some("true") => Some(true),
        Some("false") => Some(false),
        _ => None,
    };
    flag.or_else(|| pick(app))
        .or_else(|| pick(global))
        .unwrap_or(true)
}

/// [`window_layers`] on the files of `app_id`
pub fn window_part(app_id: &str, key: &str, args: &[String]) -> bool {
    window_layers(key, &read(&global_path()), &read(&app_path(app_id)), args)
}

// ---- Themes on disk -------------------------------------------------------------------------------------------

/// A theme found in the theme folders
#[derive(Clone, Debug, PartialEq)]
pub struct Info {
    pub id: String,
    pub name: String,
    pub description: String,
    pub modes: Vec<String>,
    /// None for the embedded `filigrane` when no folder has its file
    pub path: Option<PathBuf>,
    /// In `~/.config/filigrane/themes/`
    pub user: bool,
}

fn info(id: &str, text: &str, path: Option<PathBuf>, user: bool) -> Info {
    let s = parse_sections(text);
    let l = Layers::from_texts("", "", text);
    Info {
        id: id.to_string(),
        name: get_str(&s, "meta", "name")
            .filter(|n| !n.is_empty())
            .unwrap_or(id)
            .to_string(),
        description: get_str(&s, "meta", "description")
            .unwrap_or_default()
            .to_string(),
        modes: l.base_modes(),
        path,
        user,
    }
}

/// Every theme, sorted by id, `filigrane` always there; a user's theme hides a distribution theme of the same id
pub fn list() -> Vec<Info> {
    let user_dir = user_themes_dir();
    let mut out: BTreeMap<String, Info> = BTreeMap::new();
    for dir in theme_dirs() {
        let Ok(entries) = std::fs::read_dir(&dir) else {
            continue;
        };
        for e in entries.flatten() {
            let p = e.path();
            let (id, file) = if p.is_dir() {
                (
                    e.file_name().to_string_lossy().to_string(),
                    p.join("theme.toml"),
                )
            } else if p.extension().is_some_and(|x| x == "toml") {
                (
                    p.file_stem()
                        .unwrap_or_default()
                        .to_string_lossy()
                        .to_string(),
                    p.clone(),
                )
            } else {
                continue;
            };
            if !valid_id(&id) || !file.is_file() || out.contains_key(&id) {
                continue;
            }
            out.insert(
                id.clone(),
                info(&id, &read(&file), Some(file), dir == user_dir),
            );
        }
    }
    out.entry(DEFAULT_ID.into())
        .or_insert_with(|| info(DEFAULT_ID, DEFAULT_THEME, None, false));
    out.into_values().collect()
}

// ---- Validation -----------------------------------------------------------------------------------------------

/// A problem found by [`check`]: an error makes the theme invalid, a warning does not
#[derive(Clone, Debug, PartialEq)]
pub struct Issue {
    pub error: bool,
    pub message: String,
}

fn rgb(c: &str) -> Option<(f64, f64, f64)> {
    let h = c.strip_prefix('#')?;
    let h: String = match h.len() {
        3 => h.chars().flat_map(|c| [c, c]).collect(),
        6 => h.to_string(),
        8 => h[2..].to_string(),
        _ => return None,
    };
    let n = |i: usize| {
        u8::from_str_radix(&h[i..i + 2], 16)
            .ok()
            .map(|v| f64::from(v) / 255.0)
    };
    Some((n(0)?, n(2)?, n(4)?))
}

fn luminance((r, g, b): (f64, f64, f64)) -> f64 {
    let lin = |c: f64| {
        if c <= 0.03928 {
            c / 12.92
        } else {
            ((c + 0.055) / 1.055).powf(2.4)
        }
    };
    0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
}

/// WCAG contrast ratio of two colours (1 to 21); the alpha of `#aarrggbb` is ignored
pub fn contrast(a: &str, b: &str) -> f64 {
    let (Some(a), Some(b)) = (rgb(a), rgb(b)) else {
        return 1.0;
    };
    let (la, lb) = (luminance(a), luminance(b));
    (la.max(lb) + 0.05) / (la.min(lb) + 0.05)
}

/// `top` with opacity `alpha` over `under`, as `#rrggbb`
fn over(top: &str, alpha: f64, under: &str) -> String {
    let (Some(t), Some(u)) = (rgb(top), rgb(under)) else {
        return under.to_string();
    };
    // Channels and alpha are in 0..=1, so the mix is in 0..=255
    #[allow(clippy::cast_possible_truncation, clippy::cast_sign_loss)]
    let mix = |t: f64, u: f64| ((t * alpha + u * (1.0 - alpha)) * 255.0).round() as u8;
    format!(
        "#{:02x}{:02x}{:02x}",
        mix(t.0, u.0),
        mix(t.1, u.1),
        mix(t.2, u.2)
    )
}

const SECTIONS: &[&str] = &[
    "meta",
    "theme",
    "theme.dark",
    "theme.light",
    "theme.accents",
    "terminal.dark",
    "terminal.light",
    "niri",
    "wallpaper",
    "decor",
    "decor.dark",
    "decor.light",
];

/// Ornaments of `[decor]`: image files of the theme's folder, each drawn at one place of the interface
pub const DECOR_FILES: &[&str] = &[
    "window_top",
    "window_figures",
    "window_frame",
    "window_frame_inactive",
    "sidebar",
    "card_top",
    "card_corner",
    "button",
    "empty",
    "bar",
    "bar_alt",
    "taskbar",
    "flake",
];
/// Numbers of `[decor]` and their largest value (px, or a count for `flakes`)
pub const DECOR_NUMBERS: &[(&str, u32)] = &[
    ("window_top_inset", 64),
    ("window_top_slice", 64),
    ("card_top_slice", 64),
    ("button_slice", 64),
    ("window_frame_slice", 64),
    ("window_frame_width", 24),
    ("flakes", 60),
];
const ORNAMENT_MAX: u64 = 1 << 20;

/// An SVG or PNG file inside the theme's folder
fn valid_ornament(name: &str) -> bool {
    !name.contains("..")
        && !name.starts_with('/')
        && Path::new(name)
            .extension()
            .is_some_and(|e| e == "svg" || e == "png")
}

fn file_url(p: &Path) -> String {
    let mut out = String::from("file://");
    for b in p.to_string_lossy().bytes() {
        if b.is_ascii_alphanumeric() || b"/-_.~".contains(&b) {
            out.push(char::from(b));
        } else {
            let _ = std::fmt::Write::write_fmt(&mut out, format_args!("%{b:02X}"));
        }
    }
    out
}

/// What is wrong with an ornament file, if anything
fn ornament_issue(path: &Path) -> Option<&'static str> {
    let Ok(m) = std::fs::metadata(path) else {
        return Some("not found");
    };
    if m.len() > ORNAMENT_MAX {
        return Some("larger than 1 MB");
    }
    if path.extension().is_some_and(|e| e == "svg") {
        let Ok(text) = std::fs::read_to_string(path) else {
            return Some("not readable");
        };
        // An ornament is a drawing: nothing it loads from elsewhere
        if ["<image", "<script", "<!ENTITY"]
            .iter()
            .any(|t| text.contains(t))
        {
            return Some("an ornament cannot load another file or run a script");
        }
    }
    None
}

/// Validate a theme file: syntax, known sections and keys, value formats, contrast (WCAG AA) of each mode it draws,
/// wallpaper. `dir` is the folder of the theme (for the wallpaper); None skips that check.
// One arm per section and key: the accepted keys read as a table, so several arms are empty on purpose
#[allow(clippy::too_many_lines, clippy::match_same_arms)]
pub fn check(text: &str, dir: Option<&Path>) -> Vec<Issue> {
    let mut issues = Vec::new();
    let mut err = |m: String| {
        issues.push(Issue {
            error: true,
            message: m,
        });
    };
    for (n, line) in text.lines().enumerate() {
        let l = strip_comment(line).trim();
        if l.is_empty() {
            continue;
        }
        if let Some(name) = l.strip_prefix('[').and_then(|r| r.strip_suffix(']')) {
            let section = name.trim();
            if !SECTIONS.contains(&section) {
                err(format!("line {}: unknown section [{section}]", n + 1));
            }
        } else if !l.contains('=') && !l.ends_with(']') && !l.ends_with(',') && !l.starts_with('"')
        {
            err(format!("line {}: not `key = value`", n + 1));
        }
    }
    let s = parse_sections(text);
    let mut warnings = Vec::new();
    for (sec, keys) in &s {
        for (key, v) in keys {
            let at = format!("[{sec}] {key}");
            let text_val = v.as_str().unwrap_or_default();
            match sec.as_str() {
                "" => err(format!("{key}: outside any section")),
                "meta" => match key.as_str() {
                    "name" | "description" | "author" => {}
                    "modes" => match v {
                        Val::List(l)
                            if !l.is_empty() && l.iter().all(|m| MODES.contains(&m.as_str())) => {}
                        _ => err(format!("{at}: a list of \"dark\" and \"light\"")),
                    },
                    "accent" => {}
                    _ => warnings.push(format!("{at}: unknown key (ignored)")),
                },
                "theme" | "theme.dark" | "theme.light" => {
                    match KEYS.iter().find(|(k, _)| k == key) {
                        None if key == "base" && sec == "theme" => {
                            err(format!("{at}: a theme cannot name another theme"));
                        }
                        None if key == "palette" && sec != "theme" => warnings
                            .push(format!("{at}: put the palette in [terminal.{}]", &sec[6..])),
                        None => warnings.push(format!("{at}: unknown key (ignored)")),
                        Some(_) if !is_look(key) => warnings.push(format!(
                            "{at}: layout key, a theme cannot change it (ignored)"
                        )),
                        Some((_, kind)) => {
                            if !valid_value(key, *kind, text_val) {
                                err(format!("{at}: invalid value {text_val:?}"));
                            }
                        }
                    }
                }
                "theme.accents" => match v {
                    Val::List(l) if valid_tones(l) => {}
                    _ => err(format!(
                        "{at}: four colours [dark, dark bright, light, light bright]"
                    )),
                },
                "terminal.dark" | "terminal.light" => match (key.as_str(), v) {
                    ("palette", Val::List(l)) if valid_palette(l) => {}
                    ("palette", _) => err(format!("{at}: sixteen colours")),
                    (k, _) => match TERMINAL_KEYS.iter().find(|(t, _)| *t == k) {
                        Some((_, kind)) if valid(*kind, text_val) => {}
                        Some(_) => err(format!("{at}: invalid value {text_val:?}")),
                        None => warnings.push(format!("{at}: unknown key (ignored)")),
                    },
                },
                "niri" => {
                    if !NIRI_KEYS.contains(&key.as_str()) {
                        warnings.push(format!(
                            "{at}: unknown key (ignored; allowed: {})",
                            NIRI_KEYS.join(", ")
                        ));
                    } else if !text_val.parse::<u32>().is_ok_and(|n| n <= 64) {
                        err(format!("{at}: an integer from 0 to 64"));
                    }
                }
                "decor" | "decor.dark" | "decor.light" => {
                    if DECOR_FILES.contains(&key.as_str()) {
                        if !valid_ornament(text_val) {
                            err(format!("{at}: an .svg or .png file in the theme's folder"));
                        } else if let Some(why) =
                            dir.and_then(|d| ornament_issue(&d.join(text_val)))
                        {
                            err(format!("{at}: {text_val}: {why}"));
                        }
                    } else if let Some((_, max)) = DECOR_NUMBERS.iter().find(|(k, _)| k == key) {
                        if !text_val.parse::<u32>().is_ok_and(|n| n <= *max) {
                            err(format!("{at}: an integer from 0 to {max}"));
                        }
                    } else {
                        warnings.push(format!("{at}: unknown key (ignored)"));
                    }
                }
                "wallpaper" => {
                    if !MODES.contains(&key.as_str()) {
                        warnings.push(format!("{at}: unknown key (dark or light)"));
                    } else if text_val.contains("..") || text_val.starts_with('/') {
                        err(format!("{at}: a file in the theme's folder"));
                    } else if let Some(d) = dir {
                        match std::fs::metadata(d.join(text_val)) {
                            Ok(m) if m.len() > 16 << 20 => err(format!("{at}: larger than 16 MB")),
                            Ok(_) => {}
                            Err(_) => err(format!("{at}: {text_val} not found")),
                        }
                    }
                }
                _ => {}
            }
        }
    }
    let layers = Layers::from_texts("", "", text);
    if let Some(a) = get_str(&s, "meta", "accent")
        && !layers.accents().contains_key(a)
    {
        err(format!("[meta] accent: unknown accent {a:?}"));
    }
    for mode in layers.base_modes() {
        let declares_background = ["theme", &format!("theme.{mode}")]
            .iter()
            .any(|sec| get_str(&s, sec, "background").is_some());
        if !declares_background && get(&s, "meta", "modes").is_some() {
            err(format!(
                "mode {mode}: declared in [meta] modes but defines no background"
            ));
        }
        let v = layers.resolve(&mode, "default");
        let c = |k: &str| v.get(k).cloned().unwrap_or_default();
        let (bg, text_c) = (c("background"), c("text"));
        let selected = over(&text_c, 0.11, &bg);
        let pairs: [(&str, String, String, f64); 8] = [
            ("text on background", text_c.clone(), bg.clone(), 4.5),
            ("text on surface", text_c.clone(), c("surface"), 4.5),
            (
                "secondary text on background",
                c("text_secondary"),
                bg.clone(),
                4.5,
            ),
            ("text on a selected row", text_c.clone(), selected, 4.5),
            ("text on the accent", bg.clone(), c("accent"), 4.5),
            ("accent on background", c("accent"), bg.clone(), 3.0),
            ("muted marks on background", c("muted"), bg.clone(), 3.0),
            ("danger on background", c("danger"), bg.clone(), 3.0),
        ];
        for (what, a, b, min) in pairs {
            let r = contrast(&a, &b);
            if r + 1e-9 < min {
                err(format!(
                    "{mode}: {what} {a} / {b} has a contrast of {r:.2}:1, below {min}:1"
                ));
            }
        }
    }
    for w in warnings {
        issues.push(Issue {
            error: false,
            message: w,
        });
    }
    issues
}

// ---- JSON -----------------------------------------------------------------------------------------------------

pub fn json_str(s: &str) -> String {
    let mut o = String::from("\"");
    for c in s.chars() {
        match c {
            '"' => o.push_str("\\\""),
            '\\' => o.push_str("\\\\"),
            c if (c as u32) < 0x20 => o.push(' '),
            c => o.push(c),
        }
    }
    o.push('"');
    o
}

fn json_list(l: &[String]) -> String {
    format!(
        "[{}]",
        l.iter().map(|c| json_str(c)).collect::<Vec<_>>().join(",")
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_role_may_name_a_hue_and_hues_follow_the_palette_of_the_theme() {
        let palette: Vec<String> = (0..16).map(|i| format!("\"#0000{i:02x}\"")).collect();
        let base = format!(
            "[theme.dark]\ndanger = \"orange\"\norange = \"#aa5500\"\n[terminal.dark]\npalette = [{}]\n",
            palette.join(", ")
        );
        let l = Layers::from_texts("", "", &base);
        assert_eq!(mode_value(&l, "dark", "danger"), "#aa5500");
        assert_eq!(mode_value(&l, "dark", "red"), "#000001");
        assert_eq!(mode_value(&l, "dark", "blue"), "#000004");
        // The reference's info is its blue: it follows the blue of the theme
        assert_eq!(mode_value(&l, "dark", "info"), "#000004");
        // A user's own hue wins, and the roles that name it follow
        let l = Layers::from_texts("", "[theme]\norange = \"#123456\"\n", &base);
        assert_eq!(mode_value(&l, "dark", "danger"), "#123456");
        assert!(
            check("[theme.dark]\nwarning = \"orange\"\n", None)
                .iter()
                .all(|i| !i.error)
        );
        assert!(
            check("[theme.dark]\nbackground = \"orange\"\n", None)
                .iter()
                .any(|i| i.error)
        );
    }

    fn mode_value(l: &Layers, mode: &str, key: &str) -> String {
        l.resolve(mode, "default")
            .get(key)
            .cloned()
            .unwrap_or_default()
    }

    #[test]
    fn the_reference_theme_is_complete_and_valid() {
        let l = Layers::from_texts("", "", "");
        for mode in MODES {
            for (key, _) in KEYS
                .iter()
                .filter(|(k, _)| !matches!(*k, "accent" | "accent_bright"))
            {
                assert!(
                    l.value(mode, key, Kind::Str).is_some(),
                    "{mode}: {key} missing from themes/filigrane.toml"
                );
            }
            assert!(l.terminal(mode).contains_key("palette"));
        }
        // It carries the layout keys (the defaults of every application): only warnings for those
        let errors: Vec<Issue> = check(DEFAULT_THEME, None)
            .into_iter()
            .filter(|i| i.error)
            .collect();
        assert!(errors.is_empty(), "{errors:?}");
    }

    #[test]
    fn layers_resolve_from_the_app_down_to_the_defaults() {
        let base = "[theme]\nfont = \"Inter\"\nradius_control = 4\n[theme.dark]\nbackground = \"#000000\"\n";
        let global = "[theme]\nradius_control = 8\n";
        let app = "[theme.dark]\nradius_control = 2\n";
        let l = Layers::from_texts(app, global, base);
        assert_eq!(
            mode_value(&l, "dark", "radius_control"),
            "2",
            "the app wins"
        );
        assert_eq!(
            mode_value(&l, "light", "radius_control"),
            "8",
            "then the user's global file"
        );
        assert_eq!(mode_value(&l, "dark", "font"), "Inter", "then the theme");
        assert_eq!(mode_value(&l, "dark", "background"), "#000000");
        assert_eq!(
            mode_value(&l, "light", "background"),
            "#f3f1ec",
            "then the reference"
        );
    }

    #[test]
    fn the_users_tweaks_survive_a_change_of_theme() {
        let global = "[theme]\nbase = \"a\"\nsize = 15\n";
        let a = Layers::from_texts("", global, "[theme]\nsize = 13\nfont = \"A\"\n");
        let b = a
            .clone()
            .with_base("b", "[theme]\nsize = 12\nfont = \"B\"\n");
        assert_eq!(mode_value(&a, "dark", "size"), "15");
        assert_eq!(mode_value(&b, "dark", "size"), "15");
        assert_eq!(mode_value(&b, "dark", "font"), "B");
    }

    #[test]
    fn a_theme_cannot_change_the_layout() {
        let l = Layers::from_texts(
            "",
            "",
            "[theme]\ntoolbar_height = 60\nspace_2 = 3\nicons = \"X\"\n",
        );
        assert_eq!(mode_value(&l, "dark", "toolbar_height"), "44");
        assert_eq!(mode_value(&l, "dark", "space_2"), "8");
        assert_eq!(mode_value(&l, "dark", "icons"), "Fili Icons");
        let user = Layers::from_texts("", "[theme]\ntoolbar_height = 60\n", "");
        assert_eq!(
            mode_value(&user, "dark", "toolbar_height"),
            "60",
            "the user still can"
        );
    }

    #[test]
    fn a_mode_the_theme_does_not_draw_falls_back_to_the_reference() {
        let l = Layers::from_texts(
            "",
            "",
            "[meta]\nmodes = [\"dark\"]\n[theme]\nbackground = \"#000000\"\n",
        );
        assert_eq!(mode_value(&l, "dark", "background"), "#000000");
        assert_eq!(mode_value(&l, "light", "background"), "#f3f1ec");
    }

    #[test]
    fn invalid_values_fall_through() {
        let l = Layers::from_texts(
            "[theme]\nsize = big\n",
            "[theme.dark]\nbackground = \"red\"\n",
            "[theme]\nsize = 15\n",
        );
        assert_eq!(mode_value(&l, "dark", "size"), "15");
        assert_eq!(mode_value(&l, "dark", "background"), "#1c222b");
    }

    #[test]
    fn the_theme_accent_becomes_the_default_one() {
        let l = Layers::from_texts("", "", "[meta]\naccent = \"sauge\"\n");
        assert_eq!(mode_value(&l, "dark", "accent"), "#a3bfa8");
        assert_eq!(
            l.resolve("light", "cendre")["accent"],
            "#9a4f55",
            "a chosen accent wins"
        );
        let fixed = Layers::from_texts(
            "",
            "[theme.dark]\naccent = \"#123456\"\n",
            "[meta]\naccent = \"sauge\"\n",
        );
        assert_eq!(mode_value(&fixed, "dark", "accent"), "#123456");
    }

    #[test]
    fn json_keeps_the_shape_the_kit_reads() {
        let json = Layers::from_texts("[theme]\nsize = 16\n", "", "").json();
        assert!(
            json.starts_with("{\"dark\":{\"background\":\"#1c222b\""),
            "{json}"
        );
        assert!(json.contains("\"size\":16"));
        assert!(json.contains("\"light\":{") && json.contains("\"accents\":{\"ardoise\":["));
        assert!(json.contains("\"terminal\":{\"dark\":{"));
        assert!(json.contains("\"niri\":{\"border_width\":4,\"focus_ring_width\":1,\"gaps\":16}"));
        assert!(
            json.contains("\"meta\":{\"id\":\"filigrane\",\"name\":\"Filigrane\",\"found\":true}")
        );
    }

    #[test]
    fn multiline_arrays_are_read() {
        let s = parse_sections(
            "[theme.accents]\nx = [\"#000000\",\n  \"#111111\", # c\n \"#222222\", \"#333333\"]\n",
        );
        assert_eq!(
            get(&s, "theme.accents", "x"),
            Some(&Val::List(vec![
                "#000000".into(),
                "#111111".into(),
                "#222222".into(),
                "#333333".into()
            ]))
        );
    }

    #[test]
    fn check_reports_contrast_and_unknown_keys() {
        let bad = "[meta]\nmodes = [\"dark\"]\n[theme.dark]\nbackground = \"#1c222b\"\ntext = \"#2a2f36\"\nfoo = 1\n[bar]\n";
        let issues = check(bad, None);
        let msgs: Vec<&str> = issues.iter().map(|i| i.message.as_str()).collect();
        assert!(
            msgs.iter().any(|m| m.contains("text on background")),
            "{msgs:?}"
        );
        assert!(
            msgs.iter().any(|m| m.contains("unknown section [bar]")),
            "{msgs:?}"
        );
        assert!(issues.iter().any(|i| !i.error && i.message.contains("foo")));
        let no_bg = check(
            "[meta]\nmodes = [\"light\"]\n[theme.light]\ntext = \"#000000\"\n",
            None,
        );
        assert!(
            no_bg
                .iter()
                .any(|i| i.message.contains("defines no background")),
            "{no_bg:?}"
        );
    }

    #[test]
    fn window_parts_follow_flag_then_app_then_global() {
        let none: Vec<String> = Vec::new();
        assert!(window_layers("header", "", "", &none));
        assert!(!window_layers(
            "header",
            "[window]\nheader = false\n",
            "",
            &none
        ));
        assert!(window_layers(
            "header",
            "[window]\nheader = false\n",
            "[window]\nheader = true\n",
            &none
        ));
        let off = vec!["--no-header".to_string()];
        assert!(!window_layers(
            "header",
            "",
            "[window]\nheader = true\n",
            &off
        ));
    }

    #[test]
    fn decor_keeps_only_ornaments_of_the_theme_folder() {
        let dir = std::env::temp_dir().join(format!("fili ui decor {}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("snow.svg"), "<svg/>").unwrap();
        std::fs::write(dir.join("night.svg"), "<svg/>").unwrap();
        std::fs::write(
            dir.join("spy.svg"),
            "<svg><image href='/etc/passwd'/></svg>",
        )
        .unwrap();
        let text = "[decor]\nbar = \"snow.svg\"\nsidebar = \"../x.svg\"\nempty = \"gone.svg\"\nflakes = 26\nwindow_top_inset = 900\n[decor.dark]\nbar = \"night.svg\"\n";
        let mut layers = Layers::from_texts("", "", text);
        layers.base_path = Some(dir.join("theme.toml"));
        let (dark, light) = (layers.decor("dark"), layers.decor("light"));
        assert!(dark["bar"].starts_with("file:///") && dark["bar"].ends_with("/night.svg"));
        assert!(!dark["bar"].contains(' '), "{}", dark["bar"]);
        assert!(light["bar"].ends_with("/snow.svg"));
        assert_eq!(light["flakes"], "26");
        assert_eq!(light.len(), 2, "{light:?}");
        assert!(layers.json().contains("\"flakes\":26"));
        let bad = check(&format!("{text}card_top = \"spy.svg\"\n"), Some(&dir));
        for part in ["sidebar", "gone.svg", "window_top_inset", "spy.svg"] {
            assert!(
                bad.iter().any(|i| i.error && i.message.contains(part)),
                "{part}"
            );
        }
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn contrast_matches_wcag() {
        assert!((contrast("#000000", "#ffffff") - 21.0).abs() < 0.01);
        assert!((contrast("#777777", "#ffffff") - 4.48).abs() < 0.01);
    }
}
