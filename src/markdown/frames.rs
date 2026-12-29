//! The annotations above a block (Fili Layout, `<!-- fili: .boxed width=wide padding=m -->`): what they make of it on the
//! screen and in what goes out, and the changes the menus make to them. `above` is the lines as a block keeps them
//! (`Block::above`), without a newline at the end.
use super::spans::{Look, Target};
use fili_layout::annotation::{Annotation, Item, Kind, canonical, parse_line};
use fili_layout::style::Pairs;
use fili_layout::vocab::{Context, percent};
use serde::Serialize;
use std::collections::BTreeMap;
use std::fmt::Write as _;

/// The annotations of a block as one
#[derive(Default)]
struct Notes {
    items: Vec<Item>,
    /// The lines that cannot be read: kept as they are
    odd: Vec<String>,
}

fn is_side(key: &str, of: &str) -> bool {
    key.strip_prefix(of).is_some_and(|k| k.starts_with('.'))
}

impl Notes {
    fn read(above: &str) -> Notes {
        let mut notes = Notes::default();
        for line in above.lines().filter(|l| !l.trim().is_empty()) {
            match parse_line(line) {
                Some(Ok(a)) if a.kind == Kind::Block => {
                    a.items.into_iter().for_each(|i| notes.add(i));
                }
                _ => notes.odd.push(line.trim().to_string()),
            }
        }
        notes
    }

    /// The later one wins, `margin` over the `margin.top` before it too
    fn add(&mut self, item: Item) {
        match &item {
            Item::Style { .. } => self.items.retain(|i| *i != item),
            Item::Pair { key, .. } => self.drop_key(key),
        }
        self.items.push(item);
    }

    fn drop_key(&mut self, key: &str) {
        self.items.retain(|i| !matches!(i, Item::Pair { key: k, .. } if k == key || is_side(k, key) && key != "fill"));
    }

    fn write(self) -> String {
        let mut lines = self.odd;
        if !self.items.is_empty() {
            let items = canonical(&self.items);
            lines.push(
                Annotation {
                    kind: Kind::Block,
                    items,
                }
                .write(),
            );
        }
        lines.join("\n")
    }

    fn value(&self, name: &str) -> Option<&[String]> {
        self.items.iter().find_map(|i| match i {
            Item::Pair { key, values } if key == name => Some(values.as_slice()),
            _ => None,
        })
    }
}

/// A border as it is drawn; without a colour, that of the theme
#[derive(Debug, Default, PartialEq, Serialize)]
pub struct Border {
    pub width: u32,
    pub color: String,
}

/// How a block is drawn. Sizes are in em of the text of the note; null: not said, the interface keeps its own
#[derive(Debug, Default, PartialEq, Serialize)]
pub struct Frame {
    /// "text", "wide", "full", or empty with `share`: percent of the column
    pub width: String,
    pub share: u32,
    pub align: String,
    /// The lines: "left", "center", "right", "justify"
    pub text: String,
    /// "left" or "right": the blocks after it run beside it
    pub side: String,
    /// Top, right, bottom, left
    pub margin: [Option<f32>; 4],
    pub padding: [Option<f32>; 4],
    pub fill: String,
    pub border: Option<Border>,
    pub radius: Option<u32>,
    /// The letters: colour, percent of the size, weight, "serif" or "mono"
    pub color: String,
    pub size: u32,
    pub weight: u32,
    pub font: String,
    /// The styles and the keys written, for the menus
    pub styles: Vec<String>,
    pub keys: BTreeMap<String, String>,
}

fn em(size: &str) -> f32 {
    match size {
        "xs" => 0.25,
        "s" => 0.5,
        "m" => 1.0,
        "l" => 1.5,
        "xl" => 2.5,
        _ => 0.0,
    }
}

/// 1, 2 or 4 sizes, then the sides said apart
fn sides(pairs: &Pairs, name: &str) -> [Option<f32>; 4] {
    let mut out = [None; 4];
    for (key, values) in pairs {
        let sizes: Vec<f32> = values.iter().map(|v| em(v)).collect();
        if key == name {
            out = match sizes[..] {
                [a] => [a; 4],
                [a, b] => [a, b, a, b],
                [top, right, bottom, left] => [top, right, bottom, left],
                _ => continue,
            }
            .map(Some);
        } else if is_side(key, name)
            && let Some(at) = ["top", "right", "bottom", "left"]
                .iter()
                .position(|s| key.ends_with(s))
        {
            out[at] = sizes.first().copied();
        }
    }
    out
}

/// The keys that apply to the block, and those of its styles that apply to its letters
fn resolved(notes: &Notes, table: bool, look: &Look) -> (Pairs, Pairs) {
    let styles: Vec<Item> = (notes.items.iter())
        .filter(|i| matches!(i, Item::Style { .. }))
        .cloned()
        .collect();
    let mut letters = look.resolve(&styles);
    letters.retain(|(k, _)| k != "fill");
    let context = if table {
        Context::Table
    } else {
        Context::Block
    };
    (look.resolve_in(context, &notes.items), letters)
}

/// `table`: the block is a table, whose keys are more
pub fn frame(above: &str, table: bool, look: &Look) -> Frame {
    if above.is_empty() {
        return Frame::default();
    }
    let notes = Notes::read(above);
    let (block, letters) = resolved(&notes, table, look);
    let target = Target::Qt(100);
    let mut f = Frame {
        margin: sides(&block, "margin"),
        padding: sides(&block, "padding"),
        ..Frame::default()
    };
    for (key, values) in &block {
        let one = values.first().map_or("", String::as_str);
        match key.as_str() {
            "width" => match percent(one) {
                Some(n) => f.share = n,
                None => f.width = one.into(),
            },
            "align" => f.align = one.into(),
            "text" => f.text = one.into(),
            "float" if one != "none" => f.side = one.into(),
            "fill" => f.fill = look.colour(one, true, target).unwrap_or_default(),
            "border" => {
                f.border = Some(Border {
                    width: border(one),
                    color: values
                        .get(1)
                        .and_then(|c| look.colour(c, false, target))
                        .unwrap_or_default(),
                });
            }
            "radius" => f.radius = Some(radius(one)),
            _ => {}
        }
    }
    for (key, values) in &letters {
        let one = values.first().map_or("", String::as_str);
        match key.as_str() {
            "color" => f.color = look.colour(one, false, target).unwrap_or_default(),
            "size" => {
                f.size = match one {
                    "xs" => 75,
                    "s" => 88,
                    "l" => 125,
                    "xl" => 150,
                    _ => 100,
                }
            }
            "weight" => {
                f.weight = match one {
                    "light" => 300,
                    "medium" => 500,
                    "bold" => 700,
                    _ => 400,
                }
            }
            "font" => f.font = one.into(),
            _ => {}
        }
    }
    for item in &notes.items {
        match item {
            Item::Style { name } => f.styles.push(name.clone()),
            Item::Pair { key, values } => _ = f.keys.insert(key.clone(), values.join(",")),
        }
    }
    f
}

fn border(v: &str) -> u32 {
    match v {
        "thin" => 1,
        "thick" => 2,
        _ => 0,
    }
}

fn radius(v: &str) -> u32 {
    match v {
        "s" => 4,
        "m" => 8,
        _ => 0,
    }
}

/// The padding of a block with a background or a border that says none: its letters do not touch the edge
pub const PADDING: f32 = 0.5;

/// The look of the block for a message or a page (CSS 2, what mail readers and the printing engine know)
pub fn css(above: &str, table: bool, look: &Look) -> String {
    let notes = Notes::read(above);
    let (block, letters) = resolved(&notes, table, look);
    let f = frame(above, table, look);
    let mut css = String::new();
    // Writing to a String does not fail
    let mut put = |name: &str, value: &str| _ = write!(css, "{name}:{value};");
    let names = ["top", "right", "bottom", "left"];
    for (name, side) in names.iter().zip(f.margin) {
        if let Some(em) = side {
            put(&format!("margin-{name}"), &format!("{em}em"));
        }
    }
    let floats = !f.side.is_empty();
    if floats {
        put("float", &f.side);
        put(
            "width",
            &format!("{}%", if f.share > 0 { f.share } else { 40 }),
        );
    } else if f.share > 0 && f.share < 100 {
        if table {
            put("width", &format!("{}%", f.share));
        }
        let room = 100 - f.share;
        let (left, right) = match f.align.as_str() {
            "right" => (room, 0),
            "center" => (room / 2, room - room / 2),
            _ => (0, room),
        };
        put("margin-left", &format!("{left}%"));
        put("margin-right", &format!("{right}%"));
    } else if table && (f.width == "wide" || f.width == "full") {
        put("width", "100%");
    } else if table && !f.align.is_empty() {
        put("margin-left", if f.align == "left" { "0" } else { "auto" });
        put(
            "margin-right",
            if f.align == "right" { "0" } else { "auto" },
        );
    }
    if !f.text.is_empty() {
        put("text-align", &f.text);
    }
    let fill = block
        .iter()
        .find(|(k, _)| k == "fill")
        .and_then(|(_, v)| look.colour(&v[0], true, Target::Web));
    let framed = fill.is_some() || f.border.as_ref().is_some_and(|b| b.width > 0);
    for (name, side) in names.iter().zip(f.padding) {
        if let Some(em) = side.or(framed.then_some(PADDING)) {
            put(&format!("padding-{name}"), &format!("{em}em"));
        }
    }
    if let Some(fill) = fill {
        put("background-color", &fill);
    }
    if let Some((_, v)) = block.iter().find(|(k, _)| k == "border") {
        let colour = v.get(1).and_then(|c| look.colour(c, false, Target::Web));
        match border(&v[0]) {
            0 => put("border", "none"),
            w => put(
                "border",
                &format!("{w}px solid {}", colour.as_deref().unwrap_or("#c8c8cc")),
            ),
        }
    }
    if let Some(r) = f.radius {
        put("border-radius", &format!("{r}px"));
    }
    for (key, values) in &block {
        match (key.as_str(), values[0].as_str()) {
            ("break", "page") => put("page-break-before", "always"),
            ("keep", "next") => put("page-break-after", "avoid"),
            ("keep", _) => put("page-break-inside", "avoid"),
            ("clear", side) => put("clear", side),
            ("float", "none") => put("clear", "both"),
            _ => {}
        }
    }
    css.push_str(&look.css(&letters, Target::Web));
    css
}

/// What "Clear Layout" takes away; what places the block (float, columns, pages) stays
const LOOKS: [&str; 7] = [
    "align", "text", "margin", "padding", "fill", "border", "radius",
];

/// The annotations with a key set (`value`: its values, a comma between them; empty: taken away). `key` may be "style"
/// (one, or none), and "clear-look": no style and none of the keys that change how the block looks.
pub fn with(above: &str, key: &str, value: &str) -> String {
    let mut notes = Notes::read(above);
    if key == "style" || key == "clear-look" {
        notes.items.retain(|i| !matches!(i, Item::Style { .. }));
    }
    match key {
        "clear-look" => {
            for k in LOOKS {
                notes.drop_key(k);
            }
            if notes.value("float").is_none() {
                notes.drop_key("width");
            }
        }
        "style" if !value.is_empty() => notes.items.push(Item::style(value)),
        "style" => {}
        _ if value.is_empty() => notes.drop_key(key),
        _ => notes.add(Item::pair(key, &value.split(',').collect::<Vec<_>>())),
    }
    notes.write()
}

/// The block on a side ("left", "right"; anything else: not floating), `width` percent of the column (0: kept, 40 when it
/// had none)
pub fn floated(above: &str, side: &str, width: u32) -> String {
    let notes = Notes::read(above);
    if side != "left" && side != "right" {
        // The width was that of the float
        return match notes.value("float") {
            Some(_) => with(&with(above, "float", ""), "width", ""),
            None => above.to_string(),
        };
    }
    let before = notes.value("width").and_then(|v| percent(v.first()?));
    let width = if width > 0 {
        width
    } else {
        before.unwrap_or(40)
    };
    with(&with(above, "float", side), "width", &format!("{width}%"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn look() -> Look {
        Look::from_json(
            r##"{"hues":{"gray":"#808080","red":"#ff0000"},"styles":[["boxed",[["fill",["gray"]],["padding",["m"]],["radius",["s"]]]],["late",[["color",["red"]],["size",["l"]],["weight",["bold"]],["fill",["red"]]]]]}"##,
        )
    }
    fn of(above: &str) -> Frame {
        frame(above, false, &look())
    }

    #[test]
    fn a_block_is_drawn_as_its_annotations_say() {
        assert_eq!(of(""), Frame::default());
        let f = of(
            "<!-- fili: .boxed width=40% align=center margin=0,l margin.top=xl -->\n<!-- fili: padding.left=s border=thick,red -->",
        );
        assert_eq!(
            (f.share, f.align.as_str(), f.width.as_str()),
            (40, "center", "")
        );
        assert_eq!(f.margin, [Some(2.5), Some(1.5), Some(0.0), Some(1.5)]);
        assert_eq!(f.padding, [Some(1.0), Some(1.0), Some(1.0), Some(0.5)]);
        assert_eq!((f.fill.as_str(), f.radius), ("#3d808080", Some(4)));
        assert_eq!(
            f.border,
            Some(Border {
                width: 2,
                color: "#ff0000".into()
            })
        );
        assert_eq!(
            (f.styles.join(" "), f.keys["margin"].as_str()),
            ("boxed".into(), "0,l")
        );
        // A style of the letters; a colour is not a key of a block; the later line wins
        let f =
            of("<!-- fili: .late width=wide color=gray -->\n<!-- fili: width=full fill=none -->");
        assert_eq!(
            (f.color.as_str(), f.size, f.weight, f.fill.as_str()),
            ("#ff0000", 125, 700, "")
        );
        assert_eq!(f.width, "full");
        // What means nothing is not drawn
        let f = of("<!-- fili: width=big fill=nice radius=9 -->\n<!-- fili: \"broken -->");
        assert_eq!(
            (f.width.as_str(), f.share, f.fill.as_str(), f.radius),
            ("", 0, "", None)
        );
    }

    #[test]
    fn the_menus_change_one_key() {
        assert_eq!(with("", "fill", "yellow"), "<!-- fili: fill=yellow -->");
        assert_eq!(with("<!-- fili: fill=yellow -->", "fill", ""), "");
        assert_eq!(
            with("<!-- fili: padding.top=s x-a.b=c -->", "padding", "m"),
            "<!-- fili: padding=m x-a.b=c -->"
        );
        assert_eq!(
            with("<!-- fili: .boxed fill=red -->", "style", "late"),
            "<!-- fili: .late fill=red -->"
        );
        assert_eq!(with("<!-- fili: .boxed -->", "style", ""), "");
        // The backgrounds of the cells are not that of the table
        assert_eq!(
            with("<!-- fili: fill.red=A1 -->", "fill", "gray"),
            "<!-- fili: fill=gray fill.red=A1 -->"
        );
        // Several lines become one, a line that cannot be read stays
        assert_eq!(
            with(
                "<!-- fili: fill=red -->\n<!-- fili: a=\"b -->\n<!-- fili: fill=gray -->",
                "radius",
                "s"
            ),
            "<!-- fili: a=\"b -->\n<!-- fili: fill=gray radius=s -->"
        );
        assert_eq!(
            with(
                "<!-- fili: .late width=wide text=center padding=m pin=top keep=next -->",
                "clear-look",
                ""
            ),
            "<!-- fili: pin=top keep=next -->"
        );
        assert_eq!(
            with(
                "<!-- fili: width=30% float=left fill=red -->",
                "clear-look",
                ""
            ),
            "<!-- fili: width=30% float=left -->"
        );
    }

    #[test]
    fn a_block_floats_and_keeps_its_other_keys() {
        assert_eq!(
            floated("", "right", 0),
            "<!-- fili: width=40% float=right -->"
        );
        assert_eq!(
            floated("<!-- fili: float=right width=30% -->", "left", 0),
            "<!-- fili: width=30% float=left -->"
        );
        assert_eq!(
            floated("<!-- fili: float=right width=30% radius=s -->", "none", 0),
            "<!-- fili: radius=s -->"
        );
        assert_eq!(
            floated("<!-- fili: width=30% -->", "none", 0),
            "<!-- fili: width=30% -->"
        );
        assert_eq!(of("<!-- fili: float=right width=35% -->").side, "right");
    }

    #[test]
    fn it_goes_out_as_css() {
        let of = |a: &str| css(a, false, &look());
        assert_eq!(of(""), "");
        assert_eq!(
            of("<!-- fili: width=50% align=right text=center -->"),
            "margin-left:50%;margin-right:0%;text-align:center;"
        );
        assert_eq!(
            of("<!-- fili: fill=yellow border=thin -->"),
            "padding-top:0.5em;padding-right:0.5em;padding-bottom:0.5em;padding-left:0.5em;background-color:#fff4c2;border:1px solid #c8c8cc;"
        );
        assert!(
            of("<!-- fili: .late -->").ends_with("color:#c62828;font-size:1.25em;font-weight:700;")
        );
        assert_eq!(of("<!-- fili: break=page -->"), "page-break-before:always;");
        assert!(css("<!-- fili: width=50% -->", true, &look()).starts_with("width:50%;"));
    }
}
