# The "Glass" design

Approved by Brad on Dec 26, 2026. Mockup: ["Lumen: glass"](https://claude.ai/artifact/DTdGnRAFKaxWPVqVK14aFw), sources in the project files, `design/lumen-glass/`. The screen layout comes from "Screen" (below); the look has changed.

The interface is in Russian; this document gives its labels in English.

- **A bookmark shows the place in a book** (`Bookmarked`). It sticks out of the pages: the further right, the further the place. A finished book has a gold one with a check mark, a book not started has none. It appears on the home banner, book rows, the mini-player, shelves (covers and spines), the list and cards. Brad chose it on Dec 26, 2026 from [10 options](https://claude.ai/artifact/MHYX2eSpPNJN9NirAsipU8). **Brad did not like ribbed glass, so it is used nowhere**; the cover under a cover (catalog) is simply blurred (`CoverFill`).
- **The accent comes from the cover of the book being listened to** (`CoverTint` → `StyleScopeState.follow`): main buttons, the section circle, the spoken word. Its lightness is adjusted to the style so that everything stays readable (`Palette.tinted`). A catalog book page takes the accent from that book's cover. With no books it is a cold light blue.
- **Everything else is neutral.** The background is flat: `#22262B` in dark, `#E3E8EB` in light. Cards and panels are translucent glass with blur and an edge that is lighter at the top (`Glass`, `GlassEdge`). Over the flat background there is nothing to blur, so `blur: 0` there.
- **The interface font** is Wix Madefor Display; Geologica remains an option for book text and drawn covers.
- **The selected item in switches** is light glass, not the accent.
- **Shelves:** a new shelf is glass, wood is an option. **Books on a shelf have no reflections** (Brad, Dec 26, 2026).
- **Voices:** a glass disc with the voice's fingerprint as rays. **Add:** a book page.
- **Pictures and the widget** (Brad, Dec 28, 2026, [mockup](https://claude.ai/artifact/HY9LsxpaL9T6GtjY7qznw2)): everything is built from the cover. A quote is a page, the cover or its color; a month is a calendar made of pieces of covers, a year is shelves with a spine per day; the widget is a cover with a bookmark over its own blurred cover. Widget colors are kept separately: `Look` in `apple/LumenWidget/ListenView.swift` and `res/values*/colors.xml`.
- On a dark picture use `Shade.over(Graphite.dark, …)`, not `Palette.dark`: it carries the book's accent.

Where "Screen" below speaks of a sand accent, its colors, Geologica and progress bars, this section wins.

## The "Screen" design

Brad chose it on Dec 23, 2026 and approved it in full on Dec 24, 2026; it replaced "Graphite" (Nov 26, 2026). Mockup: [the "Screen (chosen)" canvas](https://claude.ai/artifact/AQEz6iTuYdnj9HvqkEmimg), sources in the project files, `design/lumen-catalog/`.

- **Two styles, dark and light**, plus "Same as system". Every screen is checked in both. Colors come from `Graphite` (it returns the colors of the current style); whatever lies on a dark picture in both styles is drawn inside `Shade.over(Palette.dark, …)`.
- **Neutral colors:**

  | | Dark | Light |
  |---|---|---|
  | Background | `#1C202B` | `#F4F1EB` |
  | Card | `#282E3B` | `#E7E2D9` |
  | Island | `#374050` | almost white |
  | Text | `#F2EEE7` | `#202430` |
  | Quiet text | `#A8B2BC` | `#525B69` |

  The accent in both is sand, `#C8AB8A`, with dark text `#202430`: the main button, the selected item, the spoken word. The progress bar and frames are darker in light style (`#8A6A47`).
- **Colorful** are only covers, shelves, decorations and the red delete button.
- **The app icon** uses the same colors and changes with the style.
- **Font:** Geologica; book text offers Literata, PT Serif and Geologica.
- **The island is at the bottom on every system**, there is no side menu: Home, Catalog, Library, Add, Voices. The open section is a circle that rises above the island with a notch under it, and the circle slides between sections (Brad, Dec 25, 2026: bring back the circle instead of a plate). The profile is a round button in the top-left corner, "Search" is on the right.
- **Home:** the "Continue listening" banner of the last book: the whole cover is visible and stands on its own blurred background, next to it the title, author, "listen" and the time left (Brad, Dec 29, 2026: a cover stretched across the whole window was unrecognizable on a Mac; cards were offered and not chosen). Its height is less than half a phone screen; below are the books in progress as rows and carousels of ready-narrated books by genre.
- **Catalog:** the book of the week and genres as carousels. **Book page:** cover, author, year, what it is about, an excerpt or introduction; Brad fills all of this in on the server panel, and empty parts are not shown.
- **Library:** shelves, a list, cards. "Shelves" is all books in a row on common planks (20 pt from the edges on a phone, 4 % in a wide window), without separate shelves, titles or groups (Brad, Dec 27, 2026; the decisions below about own shelves and groups no longer apply). Books stand both spine-out and cover-out, decorations are kept.
- **Wide window** (Brad, Dec 29, 2026): everything uses the full width, with side margins of 4 % of it (`pageSide`), 20 pt on a phone. There is no narrow centered column in the sections, calendar, recaps, statistics or "Narrate in advance". Profile and "Add" stand in columns side by side (`PageColumns`); "Voices" has the narrator on the left and the list on the right. Only windows over the screen and the book text do not stretch.
- **Buttons** are capsules: an accented main one and a quiet second one.
- **Server:** the interface never says "PC", only "server". There are two no-connection windows, "The server is not responding" (the internet works) and "No internet", each with a list of things to check.

Below are decisions from earlier stages. They hold while they don't contradict the list above: the white and amber accent is now the book's accent, and the library is a separate section again.

## Large screens: iPad, Mac, Windows

Approved by Brad on Nov 26, 2026. Mockups are in the project files, `design/lumen-5-concepts/`: the shared component `Wide.dc.html`, and `Ipad-all`, `Mac-all` and `Win-all`.

- **The island stays at the bottom on every system**, there is no side menu (Brad, Nov 26, 2026). The mini-player always stands above the island at any width (Brad, Dec 6, 2026).
- **Player and text:** the island turns into a control panel: progress on top, then 15 s back and forward, previous and next phrase, pause, speed, timer, voice, music, chapters and "Aa". On a computer the volume is there too.
- **Layout:**
  - player: cover on the left, highlighted text on the right;
  - full-screen text: a column of up to 760 px, contents on the side;
  - library and home: 6 columns of covers;
  - book card: cover on the left, details and chapters in two columns on the right;
  - characters, "Who is speaking?", settings and server: a list on the left, details on the right.
- **Top bar:** back, section title, search (⌘K / Ctrl+K), server state, profile.
- **Window frame by system:**
  - Mac: the menu bar, and the three window buttons inside the app's own bar;
  - Windows: a title bar with Minimize / Maximize / Close;
  - iPad: the status bar.

  Mockups are all gray; the OS provides the system colors.
- **Windows:** speed, timer, chapters, voice, music and "Text view" open as a panel above the island. Confirmations and "no connection" open as a centered window over a dimmed screen.
- **Mouse:** on hover a book rises and shows "play" and "⋯". Island buttons have a hint with their key. Keyboard focus is a white frame.
- **Right click** (long press on iPad) opens the book menu: Listen, Open text, Narrate in advance, Characters, Show file, Remove from library.
- **Add a book:** on a computer a file is dragged into a large area or chosen (⌘O / Ctrl+O). On iPad there is an "Open Files" button.
- **Keys** (the "Keys" window, ⌘/ or Ctrl+/; on Windows Ctrl replaces ⌘):

  | Action | Keys |
  |---|---|
  | Pause | Space |
  | 15 s back or forward | ← → |
  | Previous / next phrase | ⌘← ⌘→ |
  | Speed | ⌘↑ ⌘↓ |
  | Search | ⌘K |
  | Add a book | ⌘O |
  | Island sections | ⌘1…⌘5 |
  | Full-screen text | ⌘T |
  | Music | ⌘M |
  | Profile and settings | ⌘, |

  "Who is speaking?": 1–4 choose the speaker, ↑ ↓ move to the neighboring line.

## Panels and buttons in the Apple Music manner

Approved by Brad on Dec 2, 2026. Mockup: [the "Lumen: Apple Music style" canvas](https://claude.ai/artifact/2jaMXVaMCiafSBf99P75nC). We took the manner of Apple Music, not a copy.

- **Shelves:** a 22 px heading with a "›" arrow (`SectionHeader`) and a shelf of spines under it.
- **Row groups** as in iPhone settings: a block with 16 px corners, thin lines between rows, "›" on a row that opens a screen (`SettingsGroup`, `SettingsRow`). Above the groups in the profile are tiles with numbers (`StatTile`).
- **Bars** are thick, without a knob, and get thicker while dragged (`ThickSlider`).
- **Player sheet tabs** are pills.
- **Book menu:** the label on the left, the icon on the right.
- **Records are only in the "Voices" tab.** The "Record" view inside a book was removed (Brad, Dec 17, 2026): books are listened to with text only.

### The whole interface (Brad, Dec 3, 2026: "the whole interface like Apple Music")

- **Chapter text is like song lyrics:** the header has a small cover, the chapter and the book (a tap opens the player sheet); while the voice reads, the sounding paragraph is bright and the others are paler. At the bottom is a panel with a time bar and speed, five buttons and a row of icons "Voice · Music · Chapters · Text · Sleep" that open the sheet.
- **Mini-player:** a plate above the island at any width (cover, book, chapter, pause, next phrase); a wide window also shows the previous phrase. On pause there is a cross.
- Book covers stay 2:3, not square like albums: that is how books are drawn.

## Reading by pages, and shelves (Brad, Dec 14, 2026)

Mockup: https://claude.ai/artifact/VaqJAcPWbUpTNXdaX9TTgr

- **A reader like Berry, a panel like under the voice** (Brad, Dec 17, 2026): the screen shows only the text and a barely visible line "chapter · N of M". The edges turn pages; the middle shows and hides the same header as when listening and, instead of the player, the reader settings panel ("Chapters · Font · Theme · Margins · Timer" and a page slider). There is no player while reading. The mode switch (book / headphones) is always top right next to "⋯", and the header buttons sit in the window corners.
- **Reading timer** (Brad, Dec 29, 2026): a card above the panel, like "Font" and "Theme"; while it runs, the "Timer" label shows the time left. When the time is up, a card appears at the bottom and the text stays visible, with no window over the book.
- **Text under the voice looks like the reader** (Brad, Dec 17, 2026): listening repeats the look of the pages (font, theme, column, margins, first-line indent, chapter title); the header and the player panel are glass over the page color. The look is set in the sheet's "Text" tab.
- **Page themes** are "Paper, Dusk, Graphite, Ink" and a "darker ↔ warmer" bar. The page color is an exception to the neutral colors: it is the book's paper, like a cover.
- **Book text fonts:** Literata (default), PT Serif, Geologica.
- **Shelves** live in the library. The wood and the items are colorful, like covers; buttons and sheets stay neutral.
- **New items** unlock with reading days and are not bought. Icicles and snow are only for winter.
- **Decorations on the shelf edge** (Brad, Dec 14, 2026): garlands, icicles, snow, flags, ivy, a pot and a star hang from the front edge of the plank in the air above the books (since Dec 28, 2026 they don't cover them) rather than stand between them. Garlands glow with a soft oval in the color of the bulbs ("screen" mode, no hard edges) and twinkle; snow falls in rare flakes. In tests and with "Reduce motion" everything is still (`HangArt.animate`). Above the first row is a top plank without books; in previews it appears only if something hangs on it. The decoration itself is tappable: books under a garland stay tappable.
- **Book look** (Brad, Dec 14, 2026): one for the whole app. The cover comes from the file, from your own picture (a 2:3 frame on it, a title on top if you like) or is drawn (color, pattern "Plain · Frame · Stripes · Dots", title font). The spine is a binding ("Smooth · Cloth · Leather · Paper", the cover's color or your own, embossing "None · Two bands · Gold", thickness, height) or a strip of your picture with a title on top. The "Book look" window is a live preview of the cover and spine on a piece of shelf with "Cover · Spine" tabs; its buttons are short so that they don't wrap on a phone.
- **Series on the shelf** (Brad, Dec 28, 2026): books of one series always stand together, in the order of their numbers (those without a number go to the end of the series, by title), with a brass plaque with the series title on the plank under them, exactly centered. If a series doesn't fit on a plank, each part gets its own plaque. The plaque appears from two books on. In "Decorate" a series moves as a whole if dragged by its plaque. Since Dec 29, 2026 items may stand between the books of a series and stay there.
- **Rearranging, and books lying flat** (Brad, Dec 28, 2026): a thing is picked up by a long press right in the library (300 ms, 180 in "Decorate"); it pales on the shelf and an accent-colored line marks the place. A series moves as a whole. A book lying flat is the same spine turned lengthwise; neighbors lying flat form a stack no taller than the row, the first one on top, each with a small offset. Books of a series and others don't mix in one stack.
- **Shelf look** (Brad, Dec 28, 2026, [mockup](https://claude.ai/artifact/LGqBByn9wnYctPdYDhzar6)): the spine continues the cover, with a strip of its calm edge and its color (`SpineEdge`); a book without a cover gets muted cloth with gold rules; the color is no longer random. A color, binding or spine picture of your own from "Book look" wins. The title is shown in full: one or two lines, the size is fitted (`SpineTitle`). Books are almost the same height (.88–.96 of the row, .9 cover-out, equal within a series) and stand close together; a full row is centered on the plank, the last one is on the left. The plank shows its surface and its edge (`ShelfPlank`); the series plaque is narrow brass on the edge. There are 40 pt of air between planks, and the whole "Sag" slider fits into it (`hangDrop`): garlands and ivy don't cover the books. Items have volume and shadow, and the candle lights its neighbors.
- **Groups on the shelf** no longer exist, except for the look of the plaques.
- **Shelf size** (Brad, Dec 27, 2026: taller books): a row is 172 pt on a phone and 210 pt in a window from 700 pt (`ShelfArt.sizeFor` 1.15 and 1.4).
- **Nothing hangs under the bottom plank** (Brad, Dec 27, 2026): decorations are only above books. A decoration of a row that doesn't exist at this width is hidden and comes back with the row.
- **The wall is not chosen** (Brad, Dec 14, 2026): the shelf is always on the app background. The `Shelf.wall` field remains for sync but is not used.
- **Tapping a book on the shelf** opens the "book stage": the background blurs, the book flies off the shelf and turns its cover to you, with "Read / Listen" and the rows "Edit book · Turn cover-out · Lay flat · Book statistics" under it, and in a separate group at the very bottom "Delete from library" in red. Its place on the shelf is empty while the stage is open. The same stage opens from Home, the list and the cards (Brad, Dec 17, 2026).
- **Book height:** "Auto · Low · Medium · High", both for the spine and for a book standing cover-out.
- **Spine and cover from a picture:** a frame on the picture (for a spine its sides are the thickness and its top and bottom the height; for a cover it is always 2:3). The frame can be moved, and under it "Frame size: width × height in pixels" is set with numbers (Brad, Dec 14, 2026); "Rotate picture", "Another picture", and next to it the spine among its neighbors on a piece of shelf.
- **Your own figures** (Brad, Dec 14, 2026): the first tile in "Decorate → Items". Your picture stands on the shelf among the books; empty edges of a transparent PNG are trimmed and the figure stands right on the plank with a soft shadow, an ordinary photo stands as a card with rounded corners. The size is a slider (from a third of the row to the full row), with a hint about cutting out an object on iPhone. A photo can be cropped with a frame of any width and height and put into a picture frame (ready-made "Wood, Gold, Passe-partout, Black", or your own picture: corners don't stretch, edges stretch to fit the photo); a frame makes the figure thicker rather than shrinking the photo.
- **Your own decorations over the shelf** (Brad, Jan 2, 2027): an item without a background lies over books, planks and plaques with a soft shadow of its own outline (not an oval on the plank). In the library view it doesn't catch taps. In "Decorate" only the selected one has an accent-colored frame and a size circle. The "Background" window: transparency is a checkerboard, and during "Restore" the erased part shows faintly. A decoration goes past the edge of the shelf by no more than 0.6 of a row.
- **Decoration editor** (Brad, Jan 2, 2027): full screen. The picture is large, the settings are at the bottom (phone) or on the side (from 820 points and in landscape). Five tabs; every slider has a number and "Reset". The light of a part lies over the figure and brightens it, the light of the whole figure goes behind it. The shadow always falls to the right and down, however the decoration is tilted. "Shape" shows a piece of shelf with books of ordinary height.
