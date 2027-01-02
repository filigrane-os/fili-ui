# What an application gives the kit (`FiliHost.backend`)

The kit imports nothing from an application. At startup the application sets, in the first binding of its root item,
`FiliHost.backend = <its Rust object>` (README). The components only call the members below; a component that needs none of
them works with a bare backend.

| Needed by | Members of the backend |
|---|---|
| `FiliTheme`, `FocusRing` and every control | `light`, `accent`, `settingsRev`, `keyNav` (writable), `themeJson()` |
| Everything with a text of its own (`FiliDialog`, `FiliDebugPanel`, `FiliWindowPanel`…) | `tr(text)`: the application's translation (the text itself when absent) |
| `FiliWindowButton`, `FiliWindowPanel` | `windowControl()` (true under niri), `windowState()` (comma separated names), `windowAction(name)` (`minimize` too: the application runs `fili-window minimize`) |
| `FiliLiaButton` | `askLia()` |
| `FiliSidebarState` | `uiState(key)`, `setUiState(key, value)` (key `side_folded`: "1" folded, "0" unfolded, absent: the width decides) |
| `FiliDebugPanel` | `logs(since)` → `{seq, entries: [[level, text], …]}`, `logFile()`, `clearLogs()`, `openPath(path)`, `copyText(text)`, `reportProblem(text)`, `uiState(key)`, `setUiState(key, value)` |
| `FiliShareSheet` | `shareProtocols()` → signal `shareProtocolsReady(json)` (output of `fili-share protocols --apps`), `sharePeers(proto, tag)` → signal `sharePeersReady(proto, tag, json)` (`fili-share peers PROTO`), `shareSend(proto, id, name, paths)` (`fili-share send-files PROTO ID NAME FILE…`, detached; `paths` joined by `\n`) |
| `FiliAboutCard` (`show()`) | `aboutRows()` → JSON `[[label, value], …]` (or set `rows` yourself) |

The share functions only wrap `fili_ui::share` (`protocols`, `peers`, `send`).

These are the functions every fili-* application already exposes the same way (`agents/skills/filigrane-ui/references/app-window.md`).

## Button labels

`FiliIconButton` and `FiliViewSwitch` do not draw their hover label (a Qt Quick Controls `ToolTip` costs about 3 MB per window
process): they call `showTip(item, text)` and `hideTip(item)` on their **window**. The window defines both over a `FiliTooltip`:

```qml
function showTip(owner, text) { tooltip.show(owner, { text: text }); }
function hideTip(owner) { tooltip.hide(owner); }
FiliTooltip { id: tooltip }
```

Without them the buttons work but show no label.

## Layouts and sizes

Components give an `implicitWidth` / `implicitHeight`, so they sit in a layout. The header and its `leading` / `tools` are
`RowLayout`s: each tool is centred vertically on the header's centre line whatever its height (a 30 high capsule beside 24 high
buttons). Size a tool in a header with `implicitWidth` or `Layout.preferredWidth`, not `width` (a layout ignores it).

## No shader effects

The Filigrane session renders Qt Quick in software (`QT_QUICK_BACKEND=software`). `MultiEffect`, `ShaderEffect`, `ColorOverlay`,
`DropShadow` and `layer.effect` draw nothing there. The kit tints icons in the file (Casier's sidebar glyphs), masks a round
picture with a Canvas (`FiliAvatar`) and uses Shapes and Canvas for pictograms; `scripts/run-tests.sh` refuses the others.

## Block editor (`FiliBlockEditor`, crate feature `editor`)

`fili-ui = { ..., features = ["editor"] }`, and `fili_ui::init_editor();` before the QML engine loads. The application gives `path` (a Markdown file) and calls `open(path)`,
`saveNow()` before leaving it, `checkDisk()` when its window is focused again; `error`, `pending` and `saved()` tell the
state of the file.

| Optional | Use |
|---|---|
| `showTitle`, `renameRequested(name)`, `moved(path)` | the file name as a title that renames |
| `titles`, `openLink(target)` | `[[` completion and clicks on wikilinks |
| `backlinks`, `openNote(path)` | "Mentioned in" under the text |
| `people` (function: prefix → `[{name, insert}]`), `personClicked(link)` | people after `@`; without it, dates only |
| `linkDays`, `dayClicked(day)` | dates as links in the preview |
| `conflicted(copy)` | the file changed on disk while edited: the text went to a copy |
| `inserts` (`[{id, label, hint, pick}]`) | the host's entries of the "/" menu. `pick`: a list to search (`rowsRequested` with the id), else `insertRequested(id, [], ticket)` |
| `importsFiles` | files dropped, or a picture pasted, give `insertRequested("files" or "clipboard-image", urls, ticket)`; without it a dropped file is a `file:` link |
| `dropKeys`, `itemDropped(key, drop, ticket)` | drags of the host's own (internal `Drag.keys`, or external formats) dropped on the text; the ticket is the place under the pointer |
| `rowSources` (`"@"`, `"#"`, `"heading"`), `rowsRequested(trigger, query, ticket)` | completion rows from the host; for `"heading"` the query is `Note#typed` |
| `resolveFile` (function: target → path) | the file an embed names; without it, a file beside the note |
| `openEmbed` (function: embed, path), `embedRev` | opening a card or a picture (`embed.page` for a PDF); raise `embedRev` when files, previews or card data appear |
| `previewFor` (function: embed, path → file) | the picture of a video or of a PDF page, `""` while it is being made |
| `player` (Component: `source`, `video`) | plays audio and video in the note, created on a click only |
| `cardFor` (function: target → `{title, subtitle, lines, picture, day, month, icon}`) | a line that is only an `agenda:`, `conversation:`, `mailto:` or `tel:` link is a card; `null` keeps the text |

**Inserting**: the host answers `rowsRequested` with `offerRows(ticket, [{group, label, hint, insert}])` and
`insertRequested` with `insertAt(ticket, markdown)`, at once or later (commands of other applications run off the
interface thread). A ticket of a note that was closed does nothing. One line of words goes where the cursor was; embeds
and several lines are blocks of their own. Links with a scheme of the host (`agenda:`, `conversation:`) arrive in
`openLink`.

Menu commands: `undo`, `redo`, `format(mark)`, `openLookMenu("colour"|"style")`, `addLink`, `moveCurrent(-1|1)`, `duplicateCurrent`, `addProperty`.

**Coloured text and styles** are written as in Fili Layout: `<!--fili: color=red-->text<!--/fili-->`, `<!--fili: .late-->`.
The colours are those of the theme; the styles come from `fili.define` in the front matter, from the notes linked by
`fili.styles` (looked up with `resolveFile("<name>.md")`) and from the built-in ones. A host that reads the text itself
(excerpt, search, titles) takes the comments out with `fili_ui::markdown::spans::stripped`.

**Without a file** (a message being written): `openText(markdown)`, `text()`, `edited()`; set `showTitle: false`.
`inForm: true` makes it a field of a form: it takes its whole width but the room of the + and the handle, Tab leaves it
(`leaving(direction)`: 1 to the next field, -1 to the one before) and Esc with nothing open goes on to the parent. `under`
is a component drawn under the text and scrolled with it (the message answered); `underTop` is where it starts in the view.
Text written by someone else (a `mailto:` link, a plain message) enters through `FiliMarkdown.fromPlain(text)`, which
escapes it: it can hold no picture, link or HTML.

**Sending the content**: the source is always Markdown, the output format is a conversion at the end,
`fili_ui::markdown::export::export(markdown, base)` in Rust or `FiliMarkdown.convert(markdown, base)` in QML. It returns
`html` (styles in the tags), `text` (clean Markdown without the colours, for `text/plain`) and `attachments` (local images, referred to by
`cid:`). `export_inside(markdown, folder)` only takes the images of that folder. Front matter, `%% comments %%`, local paths and the address behind a mention are left out. The host shows the
attachments before sending. A received HTML message to quote, or a signature, is appended after the conversion, never
edited here.

