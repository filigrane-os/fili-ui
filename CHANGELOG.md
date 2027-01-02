# Changelog

## Unreleased

- `FiliBlockEditor` as a field of a form, for a message: `inForm`, `leaving(direction)`, and `under` / `underTop` for what is
  shown under the text. `FiliMarkdown.fromPlain` and `fili_ui::markdown::plain::escaped` turn the text of someone else into
  Markdown that shows it as it is; `export::export_inside` sends only the pictures of one folder.
- `FiliBlockEditor`: the "/", "[[" and "@" lists are never cut by a small editor, they scroll in the room there is.
- `FiliBlockEditor`: "/code" in an empty block gives an empty block of code, no longer one filled with the HTML of the field.
- The plain text of an export no longer ends with a backslash the lines that go on with the next one.
- `FiliBlockEditor`: blocks selected with the mouse scroll the page at its edges as long as the button is held, and the
  selection follows the block under the pointer (one was missing, and nothing moved with the mouse still).

## 0.46.0

- `FiliBlockEditor`: the look of any block (Fili Layout, `<!-- fili: .boxed width=wide -->` above it), from Block Layout in
  the menus: named styles, background, width, alignment of the block and of the text, padding, margin, border, corners. The
  annotations are no longer in the text of a block; those of a list go around all its items and stay when the first one
  changes. `openLookMenu("layout")` opens the menu from the host. HTML export and printing show them.
- Breaking: `doc::Block` has the annotations of a block in `above` (tables keep theirs in `text`); `insert::placed` is
  gone, `fili_ui::markdown::frames` reads and writes them. A float is written `width=40% float=right`.
- `FiliMenu`: a submenu may have submenus of its own. Without room beside its menu it takes its place, under a row that goes
  back; a menu taller than the window scrolls. `overWindow` draws it over the whole window rather than in its parent: the
  menus of `FiliBlockEditor` do.

## 0.45.0

- `FiliBlockEditor`: blocks beside each other in 2 to 4 columns, regions of Fili Layout (`begin columns=2`, `break=column`,
  `end`). `/2` in an empty block makes them, a block dropped at the right edge of another goes beside it, Ctrl+Shift+Up and
  Down go through them, Add Column and Remove Columns are in the menu of the blocks. A narrow page shows them one under the
  other. HTML export and printing keep them side by side.
- `fili_ui::markdown::regions`; `doc::Block` has the place of a block (`region`, `keys`, `col`, `pre`) and `Doc` a `tail`.
- `FiliBlockRow`: `foot(item)` gives the bottom of a block as it is drawn, for the menus of the host.

## 0.44.0

- `FiliBlockEditor`: coloured text, backgrounds and named styles (Fili Layout), from the bar over a selection and the context
  menu: eight colours of the theme, an exact colour, the styles of the document, of its style sheets and the built-in ones,
  New Style from Selection. Enter and Backspace cut and join a coloured text; half a comment deleted is put back; Clear
  Formatting takes the colours away. The comments that hold them are never seen while editing, and the cursor passes them. HTML export and printing show them. `openLookMenu` opens the menus from the host.
- `fili_ui::markdown::spans`: `stripped` gives a text without its colour comments, for excerpts and search.
- `FiliValueField`: a small card to type one checked value.
- `FiliMenu`: the arrow keys skip separators and unavailable entries in a submenu too; a submenu opens beside its entry when
  separators come before it.
- The feature `editor` depends on `fili-layout`.

## 0.43.1

- `FiliWindowDecor`: a window that was open before a theme with a frame was chosen, or that went through a theme without
  one, takes the outline of the frame too. It kept an opaque strip above the snow until it was opened again.
- At a fractional scale (1.5, 1.75), no more dashed line across the header or above the footer: the frame lies on whole pixels.

## 0.43.0

- Themes may bring ornaments (`[decor]`, `[decor.dark]`, `[decor.light]`): images of the theme's folder for named places of
  the interface. `FiliHeader` and `FiliSidebar` draw them around the window (`FiliWindowDecor`: a frame in nine slices and a
  strip on top, on a transparent window, so that its outline is no longer a rectangle), at the bottom of the sidebar, on
  filled buttons, dialogs and empty states (`FiliOrnament`). A strip can taper off at its two ends (`window_top_slice`,
  `card_top_slice`, `button_slice`). Nothing changes under a theme without them.
- `[niri] corner_radius`.

## 0.42.1

- `FiliBlockEditor`: selecting text with the mouse near the edge of the editor no longer makes the list scroll by itself
  (following the cursor is paused while a button is held).

## 0.42.0

- `FiliIconPicker` (new): every kit icon in a scrollable grid with a search field and an "Original icon" button;
  arrows, Enter and Escape. Casier uses it for favorites and pinned tabs.
- `FiliTabBar`: pinned tabs can be compact (icon only, name in a tooltip); a long drag along the bar is no longer taken
  for a tear-off (the position is read before the tab moves).
- `FiliBlockEditor`: Shift+click on another block (its text, handle or divider) selects the blocks from the one being
  edited (or the start of the block selection) up to it; `extendSelection(i)` and `anchorBlock`.
- `FiliBlockEditor`: pressing the handle of an indented block no longer drops the block selection, so dragging the
  handle of any selected block moves all of them.
- `FiliBlockProperties` and the `markdown::props` reader: a text property may hold several lines. It is shown in a
  field that wraps (Shift+Enter for a new line) and written as a YAML literal block (`key: |-`); such blocks are read
  back, `|` and `|+` too.
- `FiliBlockEditor`: what is dropped on the text goes where the pointer is, shown by a caret while it is carried. A
  file that is not an embed is a link at that place in the words, spaced from them; embeds are blocks after the block
  they fell on, without an empty line after them. `dropKeys` and `itemDropped(key, drop, ticket)` let the host take
  drags of its own (Carnet: a note of its list becomes a `[[link]]`), answered with `insertAt`; `dropPlace(x, y)`,
  `takeDrop(drop)`, and `addFiles(urls, at, pos)` with a character position.

## 0.41.0

- `FiliPaneTools`: faded over the text of the pane, full opacity while the pointer is on the tools.

## 0.40.1

- `FiliBlockRow`: the float layout follows the row's position once the layout has settled, which removes a binding loop when a block above the view grows (the list moves the row, which changed the height).

## 0.40.0

- `FiliChoiceCard` (new): one of a few choices that each need a sentence, in its own frame (radio dot, title, sentence;
  chosen: accent frame on `surfaceActive`). Douane shows its three modes with it.

## 0.39.0

- `FiliIcon`: eight icons for power, heat and calls (Synoptique draws them as diagrams): `battery`, `plug`,
  `thermometer`, `fan`, `hard-drive`, `gauge`, `video`, `screen-share`.

## 0.38.1

- `FiliBlockEditor`: copy and cut from the block menu with a block selection no longer fail with "copySelection is not defined".

## 0.38.0

- `FiliIcon`: six icons for the network and Bluetooth devices (Synoptique draws the Wi-Fi and Bluetooth as diagrams):
  `wifi`, `globe`, `router`, `network`, `keyboard`, `mouse`.

## 0.37.0

- `FiliButton`: narrower than its label (a button under a card of a diagram), the label ends in "…" inside the button
  instead of running out of it; `cut` says so, for a tooltip with the whole label.

## 0.36.0

- `FiliIcon`: eight icons for the sound and the hardware (Synoptique draws the sound of the computer as a diagram):
  `speaker`, `headphones`, `monitor`, `bluetooth`, `cpu`, `volume-x`, `circle-off`, `undo`.

## 0.35.1

- `FiliAboutCard`: a long line under the name wraps inside the card instead of running out of it.
- `FiliDialog`: Esc and Enter go to the open dialog even when the window has a shortcut on them (Esc did nothing on the
  About card of an application with an Esc shortcut).

## 0.35.0

- `fili_ui::watch::watch_dir`: follows a folder by inotify (the thread the applications each wrote) and reports why when the
  watcher cannot be created (limit of instances or watches reached), so the application can write it in its journal
  instead of missing changes without a word. Plain Rust, no Qt.

## 0.34.0

- `FiliPaneTools`: a Close Pane button (×) after the grip, which emits `closeRequested()`; `closable: false` hides it
  (the last pane of a tab).
- New text to translate: "Close Pane".

## 0.33.0

- Block editor: a media or a card can float left or right and the following blocks run beside it (context menu,
  `floatCurrent(side)`), read and written as `<!-- fili: float=right width=40% -->`; dragging its corner changes its
  share of the column.
- New texts to translate: "Float Left", "Float Right", "No Float".

## 0.32.0

- `FiliIcon`: a "pin" icon (pinned tabs).

## 0.31.0

- Block editor: web links (a small card from "/", the selection bar, the context menu and Ctrl+K, `addLink()`; an
  address pasted over words makes them a link), embeds (a line that is only `![[…]]` or `![](…)` is drawn as a picture or
  a card), "#" and "[[Note#" completions, and what the host offers to insert (`inserts`, `rowsRequested`, `offerRows`,
  `insertRequested`, `insertAt`, `importsFiles`, `resolveFile`, `openEmbed`). The "/" menu is grouped and scrolls.
- Embeds take a size (`|300`, `|300x200`), changed by dragging their corner; videos and PDF pages show a preview
  (`previewFor`), audio and videos play in the note with a `player` of the host, and a line that is only a link to a
  person, an event or a conversation is a card (`cardFor`, `FiliLinkCard`).
- New texts to translate: "Play", "Open", "Insert", "Web Link", "People", "New tag", "Address (https://…)", "Title", "File not found",
  "On the web, click to show", "Page %1".

## 0.30.0

- Panes, from Aéroport, for any application: `FiliSplitView` (a tree of splits whose leaves are the application's own
  items: layout, keyboard, zoom, neighbours, resize, graft, swap, take, save and restore; a pane moved to another view
  outlives the one it left), `FiliSplitDividers` (draws and drags the dividers), `FiliPaneTools` (Split Right, Split
  Down and a grip that moves the pane) and `FiliPaneDrop` (the half a dragged pane would take, the new-tab band, the
  label under the pointer). The application decides what a drop does.

## 0.29.0

- `FiliTabBar`: a tab let go far from the bar can be taken by the owner instead of detached (`dropInto(index, x, y)`, a
  function returning true), with `tabDragMoved(index, x, y)` and `tabDragEnded()` to show where it would go meanwhile.
  `indexAt(x, y)` and `dropTarget` let the owner drag its own things over the row (a tab, or the space after the tabs, is
  marked as the target).

## 0.28.0

- Fixed: the block being edited in `FiliBlockEditor` was drawn again without end, using the processor at rest.
- A bar over a selection of text in `FiliBlockEditor` (`FiliSelectionBar`): turn into, bold, italic, strike,
  highlight, code, links, change of case, clear formatting. Ctrl+B, Ctrl+I and Ctrl+E now remove a mark already there.
- `FiliBlockTable` (new, editor feature): a Markdown table of a note is a grid of cells in `FiliBlockEditor`, typed in
  place. Tab and Enter move on (at the last cell they add a row), Up and Down leave the table at its edges, Escape selects
  the block, "+" at the right and at the bottom add a column and a row, a right click opens Insert Row/Column, Delete and
  Align. The table is written back as aligned Markdown with its alignment marks, one undo step per change; a text that
  only looks like a table stays source. The host translates "Insert Row Above", "Insert Row Below", "Insert Column Left",
  "Insert Column Right", "Align Left", "Align Center", "Align Right", "Delete Row" and "Delete Column".
- Tables: cells selected by dragging, Shift+click, Escape then Shift+arrows, or by the row and column handles; merge and
  split, background colours (both in the Fili Layout annotation `<!-- fili: … -->` above the table), move, sort, copy and paste as
  tabs, delete. `insertTable(i)` on the editor, "Table" in the "/" menu, "Insert Table" in the context menu.
- `FiliMenu`: an entry may carry a colour (`swatch`).

## 0.27.0

- `fili_ui::share` (`available`, `protocols`, `peers`, `send`): the Rust side of `FiliShareSheet`, so an application that
  adds "Share…" only wires it to Qt.
- `fili_ui::share::draft`: writes what is not a file yet (an event, a contact) to a private folder of the cache, kept a
  week.

## 0.26.0

- `FiliHScrollBar`: horizontal scroll bar for a view that scrolls sideways (Casier's column view).

## 0.25.0

- `FiliShareSheet` names no application any more: it shows the `hint` each destination declares and hides those whose
  `accepts` does not cover the selected files. A `draft` destination opens with the files: its button reads "Open in %1"
  and `sent` is not emitted for it. New strings for the host's translations: "Open in %1", "%1 opens with the selection.",
  "Nothing to choose in %1 yet.".

## 0.24.1

- `FiliIcon`: `columns` (a square with two vertical bars, for a column view switch).

## 0.24.0

- `FiliWindowButton`: a Minimize segment (28 wide) to the left of the Window button, `minimizable: true` by default. Under niri it calls
  `FiliHost.backend.windowAction("minimize")` (the application runs `fili-window minimize`), elsewhere `showMinimized()`. `WindowGlyph`: `dash`.
  The control is now 56 wide: anchor to its left edge as before.

## 0.23.2

- `FiliIcon`: `kanban`.

## 0.23.1

- `FiliIcon`: `bar-chart`.

## 0.23.0

- `fili_ui::print` (new): the shared print stylesheet, `page`, `escape`, `data_uri`, `spool_dir`, `print_html` and
  `print_file`, which hand a page to `fili-print`. Fonts are read from the page folder (a `fili-jost.ttf` link is set).
- `markdown::export::print_page`: a Markdown document as a printable page.

## 0.22.0

- `FiliChip`: a value as a coloured pill (the theme's hues, from the text when none is chosen).
- `FiliOptionPicker`: values chosen among options or created, their colours.
- `FiliPropertyTypes`: text, number, select, multi-select, status, date, person, files, checkbox, URL, phone, email.
- `FiliBlockEditor`: with `propertySchema`, properties take these types; their lists show as pills.
- `FiliBlockEditor`: `contacts(type, text)` fills the person, e-mail and phone fields from an address book, with each
  contact's photo and a hint (the name of an address, the address of a name); `personOf(name)` lets the people of a person
  field be opened (`contactOpened`), from a menu when there are several. E-mail and phone take one value, without
  the options of another type.
- `FiliOptionPicker`: options may carry `hint`, `person` and `photo` (shown with `FiliAvatar`).
- `FiliDatePicker` (new): a day, a time or a range of days on a small calendar.
- `FiliBlockEditor`: context menu on a right click (cut, copy, paste, formats, links, Turn Into, duplicate, move,
  delete). Turn Into (`turnInto(id)`, "/" while blocks are selected) merges the selected blocks into one first.
  Each property shows its type; a click on it changes it.
- `FiliBlockEditor`: Delete and the other keys act on selected blocks even when one of them was being typed in; several
  lines pasted in a callout, a quote or code stay inside it.
- `FiliBlockEditor`: a click on a `message:` link (a mail, copied from Facteur) opens it.

## 0.21.0

- `FiliSelect`: 34 high like `FiliTextField` (it was 26); its list closes when the focus leaves it, and a click outside it
  closes it inside a `FiliDialog` too (the dialog was disabling the layer that catches that click).
- `FiliDivider` (new): a thin line, horizontal or vertical (`vertical: true`), with an optional text in the middle (`text`, given
  translated by the application: "or", "and"). Without text it is a plain line.

## 0.20.0

- Theme: colours by what they are (`red`, `orange`, `yellow`, `green`, `cyan`, `blue`, `magenta`) and two more roles
  (`secondary`, `info`); a role may name a hue (`danger = "red"`). A theme that only gives a terminal palette has its
  hues taken from it. `FiliTheme` exposes them, with `success`.

## 0.19.0

- `FiliBlockEditor` (new, crate feature `editor`): the Markdown block editor of Carnet (blocks, "/" menu, `[[` and `@`
  completion, properties, files dropped, undo over the whole file), with its Rust side `FiliMarkdown` and the plain Rust
  model `fili_ui::markdown`. It edits a file, or text in memory (`openText`, `text()`); `fili_ui::markdown::export`
  converts that Markdown to what is sent (HTML for a mail, plain text, images to attach). Applications that do not enable the feature carry none of it.

## 0.18.0

- `FiliMenu`: an entry may carry an `iconName`, drawn before its label in the accent colour.

## 0.17.0

- `FiliSeekBar` (new): the position bar of something that plays (click or drag to seek, grows under the pointer, moving segments
  while loading), from Baladeur's own.
- `FiliTextField.bare`: no frame and no fill, only the text and its placeholder (a filter in a bar of its own).
- `FiliChoiceRow` (new): a selectable row of a short list in a dialog.

## 0.16.0

- `FiliSidebarRow` carries what Casier's hand-written sidebar did, so that no application keeps its own copy: `indent` (a share
  under its server), `badge` (a dot on the icon: a full trash), `dim` (an unmounted device), `trailing` (a button at the right end:
  eject; hidden on a rail), `dropEnabled` + `dropped(drop)` + `dropHover` (files dropped on the row), and the reorder of a row
  inside its section (`reorderable`, `reorderStarted()`, `reorderMoved(yInContent, yInSidebar)`, `reorderFinished()`,
  `reorderCanceled()`, `dragging`, `insertMark`).
- `FiliIcon`: `eject`.
- `FiliSidebarRow.unread`: on the rail, a dot of the accent on the corner of the icon.
- The folded rail is 72 px wide (was 60) and names its rows under their icons (`FiliSidebar.railLabels`, on by default): one
  word per line, two at most, `FiliSidebarRow.railLabel` for a shorter name. The counts leave the rail for the tooltips.

## 0.15.0

- `FiliSidebarRow`: the icons (line icon, glyph; full and folded form) take the accent of the interface (`accentColor`), whatever the
  row's state.
- `FiliSidebarRow.railDot` (new): a small dot under the icon in the folded form, where the count would be (an account's state).
- `FiliIcon`: `whatsapp` and `gmessages` (one-colour marks of the two platforms, so that they take the accent like the other icons).
- `FiliSidebar`: the items of `actions` also show while the sidebar is folded; each picks its folded form (icon rows).

## 0.14.0

- The folded sidebar, for every application: `FiliSidebar.folded` turns the sidebar into a rail of `side_folded_width` (60 px)
  where each `FiliSidebarRow` shows its icon (or dot, or the first letter of its label) with its count under it (`1.2k` above
  9,999), the chosen row looks like a vertical tab (selection wash, 1 px accent line on its whole height), the label shows
  in the window's tooltip; a `FiliSidebarSection` becomes a gap and a 1 px line (none for the first) and its rows always show.
  A child that cannot fold sets `visible: !sidebar.folded`.
- `FiliSidebarState` (new): the choice (`side_folded` in the state file, `uiState` / `setUiState` of the backend) and the width
  rule (folds below `autoBelow`, 900 px, until the user chooses). `FiliSidebarToggle` (new): the header button, hint `Ctrl+B`.
- `FiliDialog` is modal for real: its scrim takes every mouse button, the wheel and the hover (a right click or a wheel turn no longer reached the list behind), and the items it covers are disabled while it is open (no click, key, Tab or shortcut of their own).
- `FiliTextField`: a text field is 34 px high (was 26), the height that reads well in a form; the search field stays 30.
- Tokens `side_folded_width`, `side_folded_row_height`, `side_group_gap` (defaults used when a theme file lacks them).

## 0.13.0

- `FiliTranscript` (new): the "Text" view of a conversation, a chat or a thread: the entries (a day line, or who / time /
  text) as ONE selectable text, so a selection runs over as many messages as one wants (drag, Shift+click, Ctrl+A, Ctrl+C),
  Ctrl + drag takes a block (`FiliBlockSelect`). Only the last `limit` entries are laid out, "Load earlier messages" shows
  more then asks the window (`loadEarlier`); a selection is kept while messages come in.
- `FiliPicker` (new): the set of picked items of a list (check on a bubble, Shift+click range). `FiliPickBar` (new): "3
  selected", Copy, Cancel.

## 0.12.0

- `FiliBlockSelect` (new): block selection of a read-only text, the rule of every fili-* application: Ctrl + drag selects
  only the text inside the rectangle, line by line (a column of a table, the messages of a log without their times). A
  plain drag stays the text's own selection, a Ctrl+click without a drag still opens a link. The highlight is drawn under
  the glyphs; Ctrl+C copies, Esc or a plain click clears; with `flick`, the view scrolls along at its edges. The
  window's Copy asks it first (`block.active`, `block.copy()`).
- `FiliBlockSelect.takeFocus` (default true): false where another field keeps the focus (a chat).
- `FiliDebugPanel`: block selection in the log.
- `scripts/run-tests.sh` runs every `tests/tst_*.qml`.

## 0.11.0

- `fili_ui::theme` (new): the theme reader of every application, in one place (it was copied in each one). Same files
  and the same JSON as before, plus the **named themes**: `[theme] base = "<id>"` of `~/.config/filigrane/theme.toml`
  puts a theme between the user's files and the defaults; the user's tweaks stay on top. A named theme changes the look
  only (its layout keys are ignored), may draw one mode only (`[meta] modes`), names its default accent (`[meta]
  accent`), its terminal palette (`[terminal.<mode>]`), its niri border widths (`[niri]`) and its wallpaper
  (`[wallpaper]`). `theme_json`, `resolve`, `watch_paths`, `list`, `check` (format and WCAG AA contrast),
  `window_part`, `setting`. The JSON gains `terminal`, `niri` and `meta` (id, name, found).
- `themes/filigrane.toml` (new): the reference theme, the single copy of the defaults (it replaces `demo/theme.toml`
  and each application's `theme.toml`).
- Feature `qml` (default): without it (`default-features = false`) the crate is the theme reader alone and builds
  without Qt.

## 0.10.0

- `FiliShareSheet` (new): the Share sheet of the applications, over `fili-share`: Facteur (a new message with the files
  attached), Conversations (a conversation), Bluetooth, LocalSend; the peers of the chosen destination in a list (click or
  Enter sends), a main button for a destination without peers. Backend members in `docs/host-contract.md`.
- `FiliIcon`: `share` (a box with an arrow going up).

## 0.9.1

- `FiliEmptyState`: the sentence takes its measured width, so it stays on one line when the view has room (it could settle
  on one word per line in an application window).

## 0.9.0

The "night ink" look of Facteur, for every window: quieter headers, a sidebar of icons under small-capital headings.

- `FiliButton`: `filled`, the one main action of a header (Write): 30 high, radius 8, filled with the accent, label and icon
  in the background colour.
- `FiliTextField`: `search`, the search field of a header: a magnifier on the left, no frame until it has the focus, clearable;
  Esc on an empty field and ↓ give the focus back. `active` (a search is applied) keeps it tinted and outlined; `accented` +
  `ink` on the accent band of a header.
- `FiliEmptyState` (new): the Filigrane mark (the brand's own file for the mode: `filigrane-sombre.svg` on dark,
  `filigrane-couleur.svg` on light, inline) over what to do ("Select a message to read it"); `markWidth` 0 hides the mark.
- `FiliSidebarSection`: the title in tracked small capitals, aligned on the icons of the rows; the fold arrow on the right, shown
  while folded or under the pointer; `count` while folded; `autoFold: false` lets the owner keep the fold state; `cursor`
  (keyboard cursor of a sidebar that moves it itself), `contextRequested`, `header`.
- `FiliSidebarRow`: `iconName` (a line icon), `dotColor`, `cursor`; icons in `textSecondary` (`text` when selected) instead of
  the accent; the count in the mono font.
- `FiliHeader`: the second line (counts, states) in the mono font.
- `FiliNavCapsule`: two frameless 30 x 30 arrow buttons (line chevrons) instead of a framed capsule; `backTip`, `forwardTip`,
  `accented` + `ink`.
- `FiliViewSwitch`: no frame around the segments (a frame stays on the accent band); the current mode in `text`, not the
  accent; `compact` (a narrow header) shows the current mode only, with a ▾ that opens the list of the modes. A mouse choice
  no longer turns the keyboard focus ring on.
- `FiliTheme`: the selection is a lighter tone of the theme (a wash of the text colour) instead of the accent; `divider`, the
  lines that split the window (header, sidebar, footer, tab row, list rows) at half the weight of a control border.
- `FiliTabBar`: tabs take the whole height of the band (no pill), square, with a 1 px `divider` between them; the current tab
  on `selection`, without the accent line.
- `FiliIcon`: drawn as an SVG image of its path instead of a Shape. In the software renderer of the session a Shape ignores
  the clip of a scrolling view (icons of a scrolled message stayed over the list).
- `FiliHeader`: the cap height falls back to 0.8 of the font size when the glyph box comes back empty in an application
  (the title and its second line sat high in the header).

## 0.8.1

- `FiliMenu`: a submenu without room on the right of the menu opens on its left instead of covering the menu (a menu
  opened near the right edge of the window could only reach its last entry).

## 0.8.0

- `FiliIcon`: the icons of a document viewer (Épreuve): `zoom-out`, `rotate-cw` (with `reset` for the other way), `info`,
  `highlighter`, `printer`, `arrow-up-right`, `file-text`, `file-plus`, `book-open`, `sticky-note`, `line`, `list-ordered`, `grid`,
  `flip-horizontal`, `flip-vertical`, `presentation`.
- `FiliSidebar`: `flick`, its scrolling list, for content that draws only what is in view (page thumbnails).

## 0.7.1

- A stronger selection: the accent wash of a selected row, tab or tile is twice as dense (28 % instead of 14 %, hover 34 %,
  pressed 40 %, selected text 45 %), so it reads at a glance in both modes.
- `FiliIcon`: a `calendar` icon (an invitation in Facteur).

## 0.7.0

- `FiliTextField`: a secret field has an eye at its right end that shows or hides the password (`revealable`, on by default;
  `revealed`). The focus stays in the field; the text is hidden again when the field is hidden or `secret` changes.

## 0.6.0

A softer selection, a standard dialog and a window button.

- Selection is a translucent wash of the accent (`FiliTheme.selection`, `selectionHover`, `selectionPressed`, `selectionText`,
  `hoverFill`) instead of opaque grey steps: `FiliTabBar` (plus a 2 px accent line under the current tab), `FiliSidebarRow`,
  `FiliLayerRow`, the tiles of `FiliWindowPanel`, text selection of `FiliTextField` and `FiliDebugPanel`. The text of a selected row
  stays in the text colour. The detail of a `FiliLayerRow` (80 %) is in the text colour, not muted.
- `FiliDialog`: a × at the top right on every dialog (`closeButton`, on by default; the About card has it too), `actions` for the extra
  buttons left of Cancel (Join Teams, Edit), `showConfirm: false` for a card with no main action (Enter closes), more room between
  the content and the buttons.
- `FiliWindowButton`: the Window button of a header. A click toggles the maximized column (niri's Mod+F, Qt's maximize elsewhere),
  the glyph (`window` / `window-maximized`) shows the state, one second of hover opens the `FiliWindowPanel`, a right click opens it at once.
- `FiliButton.iconName`: an icon before the label ("New", "Add"), instead of a "+" typed in the label.
- `FiliTextField.suggestions`: a list under the field (strings or {label, detail, value}) while it has the focus, ↑ ↓ Enter Esc and
  click; `textEdited` and `suggestionPicked(item)` for the owner (a place, an address, a contact). `FiliSelect` uses the new selection.

## 0.5.0

The parts of an image editor around its canvas (fili-photocraft), which does not use the sidebar of the usual window.

- `FiliToolStrip`: the column of tools (44 wide), separators between the groups, the current tool in the accent colour, a corner mark
  for a tool with variants, a hover label drawn by the window, the foreground and background colours at the bottom.
- `FiliOptionsBar`: the band under the top edge (options of the current tool, `trailing`, close button as `FiliHeader` has it).
- `FiliDock` and `FiliDockGroup`: the column of panels on the right, resizable by its left edge, each group a row of text tabs and the
  panel of the current tab (Properties / Adjustments, Layers / Channels / Paths).
- `FiliCurveEditor`: the graph of the Curves adjustment (add, drag, remove points, arrows, the engine's own `samples` drawn between
  them, an optional histogram behind).
- `FiliLayerRow` (new in this release, with the eye icons): a `subtitle` (the kind of layer) under the name, a `thumbnail` and the picture of the layer mask (`maskThumbnail`, `maskSelected`, `maskClicked`).
- `FiliIcon`: the tool icons of an editor (move, marquee, lasso, crop, pipette, brush, stamp, eraser, paint bucket, pen, type, path
  selection, square, hand, zoom, layers, sliders, history, palette, compass…), 81 in all.
- The demo has an Editor page with all of it.

- `FiliTabBar.maxTabWidth` (180 by default): an editor whose tab carries the zoom and the mode lets it grow.
- `FiliIcon`: also pencil, droplet, triangle, pointer, sun, moon, sponge, bandage, circle, wand, gradient, star, hexagon.

## 0.4.0

What the six applications needed to leave their own copies (Cassette, Baladeur, Aeroport, Conversations, Facteur, Lia).

- `FiliViewSwitch` takes any number of segments (`modes: [{ key, icon, tip }]`, icons of the kit; default still list / grid with drawn pictograms), a hover label per segment and the accent-band tints (`accented`, `ink`): where the reader goes in Facteur (automatic, right, below).

- `FiliTabBar` items take `closable: false` (a fixed tab, such as the categories of a mailbox: no ×, no middle click, no Delete).

- `FiliTextField.secret`: dots instead of the text (passwords), no ×; `readOnly`, `inputMethodHints` and `tabNext` (the field Tab goes to), for the account forms of Facteur.

- `FiliTabBar` scrolls with the wheel when the tabs do not fit (each keeps 80 at least) and keeps the current tab in view (`overflows`, `scrollX`): Facteur's many pinned folders.

- `FiliAvatar` shows its picture: the Canvas never said `imageLoaded` for a picture already read by the probe image, so it stayed hidden behind the initial. Tested with a real picture (`tests/avatar.png`).

- `FiliShortcutsCard`: a long description (or key combination) wraps onto several lines instead of being cut with an ellipsis.

- `FiliTabBar` items take `dots` (colours of small discs before the label, such as the platforms of a conversation); `FiliTextField.selectAll()` and `blurField()`.

- `FiliDebugPanel`: the header goes on two lines when the panel is narrow (a drawer): title and filters, then the actions; one line as before when it fits.

- `FiliIconButton` draws a line icon of the kit when `name` is set (`filled`, `iconSize`, 16 by default), the font glyph otherwise: the toolbar buttons of Facteur, Conversations and Aeroport.
- `FiliTabBar` items take an `icon` (a FiliIcon name before the label), an `iconColor` and `spin` (the icon turns while the window is active): a command running, a check, a bell.

## 0.3.0

- `FiliTabBar` is the one tab row of every application and a tab can always be moved, closed and detached, the same way everywhere
  (it merges what Casier, Facteur and Conversations each wrote): drag a tab sideways, it follows the pointer and the others make room
  (`reordered(from, to)`; Ctrl+Shift+Left / Right on the keyboard); the × on hover and on the current tab, a middle click or Delete
  closes it (`closeRequested`); dragged far from the bar it turns half transparent and becomes a window (`detachRequested`);
  right click `contextRequested`; the + button (`addable`, `addRequested`); files dragged over a tab (`tabDropped`, resting on one
  for `springDelay` selects it); a muted `count` after the label; `closable` and `detachable` to switch a behaviour off.
- The demo's tab row shows all of it (close, add, detach, move, menu).

## 0.2.0

The controls and the window anatomy the applications were still writing by hand, from the Filigrane HIG and the application
window page (`agents/skills/filigrane-ui/references/app-window.md`).

- Controls: `FiliSwitch`, `FiliCheckBox`, `FiliRadioButton`, `FiliSlider` (0..1, steps, keyboard), `FiliTextField` (placeholder,
  accent border on focus, × and Esc clear it when `clearable`), `FiliSelect` (list drawn over the whole window, keyboard,
  unavailable choices), `FiliProgressBar` (determinate or indeterminate).
- Window anatomy: `FiliHeader` (44, title and second line, `leading` / `tools`, close button), `FiliNavCapsule`, `FiliViewSwitch` (the list / icons capsule),
  `FiliSidebar` with `FiliSidebarSection` (foldable header) and `FiliSidebarRow` (glyph or icon, count, selected), `FiliFooter`
  (28, left and right text, error), `FiliTabBar` (40 band, 28 tabs, drag to reorder: `reordered(from, to)`).
- From the other applications (Facteur, Conversations, Aeroport, Baladeur, Cassette, Lia), where each kept its own copy:
  `FiliDialog` (the modal card: title, content, Cancel and the main action), `FiliMenu` (context menu: separators, shortcuts, check
  marks, submenus, unavailable and `danger` entries, width fitted to the longest label), `FiliAboutCard`, `FiliShortcutsCard`,
  `FiliWindowPanel` (niri's window actions), `FiliLiaButton`, `FiliDebugPanel` (the log panel), `FiliIcon` (the 49 line icons of the
  three apps that had one), `FiliSpinner` (the logo's veils), `FiliAvatar` (round picture drawn without a shader mask).
- The three cards of the fili-shell, so that the bar, the panel and the settings are defined once: `FiliTooltip` / `FiliTooltipCard`
  (under the hovered item after 400 ms, read-only: title, label / value rows with a gauge that turns `warning` from 80 % and `danger` from
  95 %, hint line), `FiliPanel` (340 wide, sections, buttons, sliders, switches, a gear to the matching settings page,
  `FiliPanelSection`, `FiliPanelButton`), `FiliSettings` (640 wide: list of pages, the chosen page, close button). The demo's "Fili-bar"
  tab is a bar whose icons show them: hover, click, gear.
- The two lines of a header are one block centred vertically (title `sizeList` over a `sizeSmall` line, baselines `sizeList + 2` apart), measured with the font so it holds for any theme font; a test covers it.
- What an application gives these components is listed in `docs/host-contract.md`; `FiliHost.tr()` translates.
- Components have implicit sizes, and the header lays its tools out in a `RowLayout`: a 30 high capsule and 24 high buttons share one
  centre line, and the tools keep `space3` from the close button (they were top-aligned and 4 px from it). A test covers it.
- `FiliHost.keyboard()`: the controls tell the application that the keyboard was used, so the focus ring shows.
- Demo (`make demo`) is now a whole window with every part and control, a Colors page (the tokens) and a Type page, with the
  Jost and Fili Icons fonts it ships (licenses next to them).
- Behaviour tests (`scripts/run-tests.sh`, run by `make check`): 26 headless tests of the controls, the sidebar and the tabs, and
  a guard against shader effects (the Filigrane session renders in software, where they draw nothing).

## 0.1.0

First version: the QML module `Fili.UI` as a crate (cxx-qt-build interface).

- `FiliHost` (the link with the application's theme object) and `FiliTheme` (tokens of the fili-shell).
- `FocusRing`, `KineticScroll`, `FiliScrollBar`, `FiliButton`, `FiliIconButton`, `WindowGlyph`, taken from the copies of
  the fili-* applications (see `docs/inventory.md`).
- The build exports the path of `FiliTheme.qml` to dependents (`DEP_FILI_UI_THEME_QML`) so each application can check the
  `FiliTheme.*` names its QML uses.
