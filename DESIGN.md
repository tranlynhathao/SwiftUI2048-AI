---
name: 2048 AI
description: 2048 played on an open backgammon case, with the engine's ranked moves laid out beside the board.
colors:
  walnut-900: "#1f150f"
  walnut-800: "#2b1d14"
  walnut-700: "#3a281b"
  felt: "#2e5445"
  felt-deep: "#254537"
  felt-well: "#22402f"
  ivory: "#f3ecdd"
  ivory-2: "#e9dfc9"
  ivory-ink: "#d8d0bd"
  ink: "#2b1d14"
  oxblood: "#8e3a2f"
  oxblood-deep: "#6b241d"
  brass: "#c9a24a"
  brass-hi: "#e6c878"
  room: "#e7dfcd"
  room-dark: "#120d0a"
  ebony: "#1e1916"
typography:
  display:
    fontFamily: "Fraunces Variable, Iowan Old Style, Georgia, serif"
    fontSize: "clamp(1.9rem, 1.2rem + 2.2vw, 3rem)"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-0.02em"
  headline:
    fontFamily: "Fraunces Variable, Iowan Old Style, Georgia, serif"
    fontSize: "clamp(1.35rem, 1.1rem + 0.8vw, 1.75rem)"
    fontWeight: 700
    letterSpacing: "-0.015em"
  title:
    fontFamily: "Fraunces Variable, Iowan Old Style, Georgia, serif"
    fontSize: "1.125rem"
    fontWeight: 600
  figure:
    fontFamily: "Fraunces Variable, Iowan Old Style, Georgia, serif"
    fontSize: "clamp(1.15rem, 0.9rem + 0.9vw, 1.6rem)"
    fontWeight: 700
    lineHeight: 1.1
    fontFeature: "\"tnum\" 1, \"lnum\" 1"
  body:
    fontFamily: "Archivo Variable, Helvetica Neue, Arial, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 400
    lineHeight: 1.45
    fontFeature: "\"tnum\" 1, \"lnum\" 1"
  label:
    fontFamily: "Archivo Variable, Helvetica Neue, Arial, sans-serif"
    fontSize: "0.75rem"
    fontWeight: 600
    letterSpacing: "0.06em"
rounded:
  hinge: "3px"
  cube: "8px"
  board: "10px"
  table: "clamp(6px, 1vw, 12px)"
  case: "clamp(14px, 2vw, 26px)"
  tile: "14%"
  pill: "999px"
spacing:
  gap: "clamp(6px, 1.4vw, 12px)"
  rim: "clamp(10px, 1.6vw, 22px)"
  table: "clamp(14px, 2.2vw, 28px)"
components:
  button-primary:
    backgroundColor: "{colors.ivory}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    padding: "0 16px"
    height: "44px"
  button-primary-pressed:
    backgroundColor: "{colors.brass}"
    textColor: "{colors.walnut-900}"
  button-ghost:
    backgroundColor: "{colors.felt}"
    textColor: "{colors.ivory}"
    rounded: "{rounded.pill}"
    padding: "0 16px"
    height: "44px"
  chip:
    backgroundColor: "{colors.felt}"
    textColor: "{colors.ivory}"
    rounded: "{rounded.pill}"
    padding: "0 12px"
    height: "40px"
  chip-selected:
    backgroundColor: "{colors.ivory}"
    textColor: "{colors.ink}"
  depth-cube:
    backgroundColor: "{colors.felt}"
    textColor: "{colors.ivory}"
    typography: "{typography.title}"
    rounded: "{rounded.cube}"
    size: "40px"
  depth-cube-selected:
    backgroundColor: "{colors.ivory}"
    textColor: "{colors.ink}"
  tile:
    backgroundColor: "{colors.ivory}"
    textColor: "{colors.ink}"
    typography: "{typography.display}"
    rounded: "{rounded.tile}"
---

# Design System: 2048 AI

## Overview

**Creative North Star: "The Backgammon Table"**

The game sits on an open backgammon case. A walnut rim surrounds two tables of bottle-green felt joined by a brass-hinged bar. The left table holds the board; the right table holds the engine. Tiles are ivory doubling cubes, because both the game and the cube count in powers of two. The engine's four candidate moves are laid out as points on their side, ranked the way a backgammon bot ranks its moves. Watching the AI and playing by hand get equal weight, so the board and the engine's reasoning share the first view.

The world is made of a few flat materials: walnut, felt, ivory, brass and one ink. Depth comes from real cast shadows and recessed wells, never from painted texture. There is no wood-grain gradient, no bevel line and no engraved text-shadow. Drawn grain, hinge stripes and tile bevels were tried and removed as imitation material. Oxblood is rare: it marks the engine's chosen move and the tiles of 2048 and above.

**Key Characteristics:**
- Two felt tables in a walnut case, side by side on a landscape screen and folded top-to-bottom on a portrait one.
- Ivory doubling-cube tiles, ageing through honey and walnut to oxblood and then ebony with brass numerals.
- Ranked moves drawn as long ivory triangles, with the chosen one inked oxblood and outlined in ivory.
- Fraunces for every number and heading; Archivo for interface text; tabular lining figures throughout.
- Flat materials, real shadows, no imitation texture.

## Colors

A dark, warm palette of natural materials, with one rare saturated red.

### Primary
- **Oxblood** (#8e3a2f): the engine's chosen move on the read, and the 2048 tile. Its deeper form (#6b241d) is the 4096 tile. Nothing else is oxblood: not the logo, buttons, links or alerts.

### Secondary
- **Brass** (#c9a24a): the hinges on the bar, the pressed state of the primary button (Pause), the selection highlight, checkboxes and the hint marker.
- **Bright Brass** (#e6c878): focus rings, "AI" in the wordmark, and the numerals of the 1024 and top tiles.

### Neutral
- **Bottle-Green Felt** (#2e5445): both tables. Dark mode deepens it to #29493c.
- **Deep Felt** (#254537) and **Felt Well** (#22402f): the recessed board and its sixteen empty wells.
- **Walnut** (#3a281b, with #2b1d14 and #1f150f): the case rim, the bar and the darkest edges.
- **Ivory** (#f3ecdd): primary text on felt, tiles of value 2, the primary button, selected chips and cubes.
- **Ivory Ink** (#d8d0bd): secondary text on felt. It is at least 5.5:1 on the felt in either theme (bright brass is at least 5.2:1).
- **Ink** (#2b1d14): numerals on light tiles and text on ivory controls.
- **Room** (#e7dfcd light, #120d0a dark): the table the case rests on.
- **Ebony** (#1e1916): tiles of 8192 and above, with a brass ring and brass numerals.

### Named Rules
**The Doubling Rule.** Oxblood marks only two things: the engine's choice, and a tile that has reached 2048. If something else wants to be red, it is wrong.

**The Ageing Ivory Rule.** Tile colour follows value along one path, from ivory through honey (8 to 64) and walnut (128 to 1024) to oxblood (2048, 4096) and ebony (8192 and up). Never add a hue outside that path.

## Typography

**Display Font:** Fraunces Variable (with Iowan Old Style, Georgia)
**Body Font:** Archivo Variable (with Helvetica Neue, Arial)

**Character:** Fraunces gives the numerals the soft, heavy cut of numbers on an old gaming piece. Archivo keeps the controls plain and readable beside it. Both are self-hosted through Fontsource, and both use tabular lining figures, so scores and percentages do not shift as they change.

**Native apps:** the macOS and iOS apps use the system serif (New York) in the Fraunces roles and the system sans (SF Pro) in the Archivo roles, with the same weights and sizes (`Native/Shared/Theme/Palette.swift`, `Typeface`). Nothing is bundled.

### Hierarchy
- **Display** (800, clamp(1.9rem → 3rem), line-height 1): the "2048 AI" wordmark. Tile numerals use the same weight, sized from the cell (0.44 of the cell for 1–2 digits, 0.36 for 3, 0.29 for 4, 0.235 for 5).
- **Headline** (700, clamp(1.35rem → 1.75rem)): the name of each table, "The engine".
- **Title** (600, 1.125rem): section headings inside a table, such as "Moves, ranked", "Speed" and "Search depth". Sentence case.
- **Figure** (700, clamp(1.15rem → 1.6rem)): the tally of score, best, moves and top tile.
- **Body** (400, 0.875–0.95rem, line-height 1.45): the summary of the read, hints, notes and button text (600).
- **Label** (600, 0.75rem, 0.06em, uppercase): only the caption under a figure in the tally and on the game-over panel.

### Named Rules
**The Labels-Under-Figures Rule.** Small uppercase type appears only as the caption of a number. A section heading is a Fraunces title in sentence case, never a small uppercase kicker.

## Layout

The shape of the screen decides the layout, not a width breakpoint, on the web and in the app alike.

**Landscape, at least 560 px wide** (a desktop window, an iPad on its side, a phone on its side): the case opens and fills one screen. It is a three-column grid: the play table, the bar and the engine table. The case is as tall as the screen (at most 1000 px) and as wide as `max(1240px, 1.7 × its height)`, centred in the room. The board is the largest square the play table can hold under its masthead (a size container, `100cqmin`), so it grows with the screen: about 300 px on a phone on its side, 540 px on an iPad, 790 px on a 1080p display. The engine table scrolls inside its own half, so the page itself never scrolls.

**A phone on its side** (landscape, at most 520 px tall): every pixel of height goes to the board. The rim and bar narrow, the masthead keeps to one row with the score and the best only, and the line of play instructions is dropped.

**Portrait, or under 560 px wide** (phones, an iPad held upright, a narrow window): the case folds. The play table comes first, the bar turns horizontal with its two hinges, and the engine table follows. The board is bounded by the height as well as the width (`min(100%, 680px, 100svh − 330px)`), so the board, Play, Step, Hint and New game are all in the first screen, down to a 320 × 568 phone. On a short portrait screen the masthead keeps to one row. The primary action spans the full width, with Step, Hint and New game in three equal buttons under it; in a narrow table they stack their icon above the label.

The ranked moves fit the width of their own table (a container query on the read), not the screen, so a point keeps a usable length in a narrow engine column. The page respects the safe areas of a notched phone.

The board's geometry uses container units. With 4 cells and 3 gaps, the cell is `(100cqi − 3 × gap) / 4`, and tiles are placed with `translate` from their row and column. The rhythm is set by the rim (10–22 px), the gap (6–12 px) and the table padding (14–28 px).

## Elevation & Depth

Depth comes from physical relationships between flat materials. The case casts a long soft shadow onto the room. The felt sits recessed into the case. The board and its wells sit recessed into the felt. The ivory pieces (tiles, the primary button, selected chips) cast a short shadow onto the felt. Nothing is lit with a gradient or textured with a pattern.

### Shadow Vocabulary
- **Case on the room** (`0 2px 3px rgb(31 21 15 / 0.3), 0 24px 60px -18px rgb(31 21 15 / 0.55)`): the only large shadow on the page.
- **Felt recess** (`inset 0 2px 6px rgb(0 0 0 / 0.45), inset 0 0 0 1px rgb(0 0 0 / 0.25)`): each table inside the rim.
- **Board recess** (`inset 0 2px 8px rgb(0 0 0 / 0.5)`) and **well** (`inset 0 2px 5px rgb(0 0 0 / 0.42)`): the playing surface and each empty cell.
- **Piece** (`0 2px 3px rgb(0 0 0 / 0.32), 0 8px 16px -6px rgb(0 0 0 / 0.45)`): tiles. Buttons use a lighter form.

### Named Rules
**The Real Material Rule.** Wood, brass and ivory are flat colours that cast or receive shadow. Do not draw grain, knuckles, bevel edges or engraving to suggest them.

## Shapes

The form language comes from the objects: a softly rounded case (14–26 px), felt tables with smaller corners (6–12 px), and a board with 10 px corners. Tiles are cubes with corners at 14% of their size, so the curve scales with the board. The depth dial uses small cubes (8 px corners), and the speed chips and buttons are pills.

The read's points are long isosceles triangles lying on their side. They are drawn with a clip-path on a pseudo-element, so the chosen point can carry an ivory outline. A point's length shows the move's value on a log scale: a move within 0.01% of the best is long, and one far below is a stub.

## Components

### Buttons
- **Shape:** pills (999px), at least 44 px tall.
- **Primary (Play/Pause):** inked ivory with ink text and a piece shadow, 1.05 rem. When the engine is playing it turns brass ("Pause"), so you can see the state from across the room.
- **Ghost (Step, Hint, New game, Reset):** an uninked outline on the felt (no fill of its own, so the felt shows through), a 1.5 px ivory ring at 55% opacity, filling slightly on hover.
- **Disabled:** a faint impression, with the ring at 18% and text at 42%.
- **Pressed:** they press in to 97% (chips and cubes to 96%). Every control has a 2 px bright-brass focus ring with a 3 px offset.

### Chips and Cubes
- **Speed chips** (Slow, Normal, Fast, Turbo): pills, 40 px tall, with a 1.5 px ivory ring. The selected chip is solid ivory with ink text.
- **Depth cubes** (1, 2, 3): 40 px squares with 8 px corners and a Fraunces numeral, like a small doubling cube. The selected cube is solid ivory.
- Both report their state with `aria-pressed`.

### The Read (signature component)
The engine's analysis of the current position.
- It shows four rows, one per direction.
- Each row has the move's rank, an arrow and the direction, a point whose length is the move's value, and its distance below the best ("best", "−0.18%", "<0.01%", "blocked").
- The chosen point is oxblood with an ivory outline, so it can be found without telling red from green.
- Each row is a button that plays its move.
- After each search the points grow to their values, and the chosen point is inked just before the tiles slide.
- A summary line gives the margin ("A close call.", "A clear preference.", "A decisive choice.") with the depth, positions searched and time.

### Tiles (signature component)
- Doubling cubes on the felt, with a Fraunces numeral and the ageing ivory ramp.
- Tiles slide to their cells. A new tile is set down once the slide has landed, and a doubled tile is pressed down over the two that met (see Motion).
- A blocked move leans the whole board 5 px toward that direction.
- Each cell carries an accessible label ("Row 2, column 3: 64").

### Settings
- A disclosure under a hairline in the engine table.
- Native checkboxes in brass.
- "Reset best score" asks for a second press within five seconds before it acts.

## Motion

**Thesis: a cube is set down on the felt.** Motion shows where things went and what changed; it is never decoration. Only `transform` and `opacity` move, nothing scales from zero, nothing eases in, and every interface motion is under 300 ms. Rapid changes use transitions, which retarget mid-flight; keyframes are kept for one-off arrivals.

| Token | Value | Used for |
|---|---|---|
| `ease-out` | `cubic-bezier(0.16, 1, 0.3, 1)` | everything that arrives or settles |
| `slide` | 170 / 120 / 75 / 0 ms (Slow, Normal, Fast, Turbo) | tiles travelling |
| `press` | 140 ms | buttons, chips, cubes |
| `state` | 180 ms | a tile set down or doubled, a point's length |
| `surface` | 260 ms | hint, veil, banner coming in |
| `leave` | 160 ms | the same going out (exits are faster) |
| `stagger` | 40 ms (50 ms for the veil's lines) | a new deal, the game-over card |

On the web these are CSS custom properties in `:root` (`--ease-out`, `--slide`, `--t-press`, `--t-state`, `--t-surface`, `--t-leave`); in the app they are the same numbers in `BlockGridView` and `GameView`.

- **Slide** (`slide-*`, eased with `ease-out`): tiles travel to their cells. Its length follows the pace: the engine's speed when it plays (170 / 120 / 75 ms), Normal when you play. At Turbo nothing moves; each position is simply drawn. In the app the slide is a critically damped spring that covers 95% of the way in the same time, so a quick next move picks it up without a jolt.
- **Set down** (`state`, after the slide): a new tile arrives from 106–107% and full transparency, with a lifted shadow that fades as it lands.
- **Doubled** (`state`, at 85% of the slide): the merged tile is pressed down over the two tiles that met, which slide into the cell under it and are removed once it has landed.
- **Deal** (`stagger`): a new game's two tiles come in 40 ms apart.
- **Blocked** (220 ms): the board leans 5 px toward the move and comes back, at most about three times a second and never for a held key.
- **Hint** (`surface` in, `leave` out): the brass arrow comes in 8 px inward and travels to its edge.
- **Game over** (`surface`): the veil waits for the last move to land, then its lines come up 6 px in turn, 50 ms apart.
- **2048 banner** (`surface` in, `leave` out): it drops in from the top and leaves the same way after five seconds.
- **Press** (`press`): buttons press in; chips and cubes change colour on the same clock. Hover effects exist only for a fine pointer that can hover.

**Reduced motion is fewer and gentler, not none.** With `prefers-reduced-motion` (Reduce Motion in the app) tiles jump to their cells, and only new and doubled tiles fade in. A blocked move shows its edge once in brass instead of leaning. The hint, the veil and the banner fade without travelling, the points take their length without growing, and nothing presses in.

**Not animated, on purpose:** the score does not float "+N" or count up, the running engine has no pulse, and Play/Pause swaps its label without a morph. These change on almost every move, and motion there would only add noise.

## Do's and Don'ts

### Do:
- **Do** keep oxblood (#8e3a2f) for the engine's choice and for tiles of 2048 and 4096 only.
- **Do** set every number (score, tile, rank, depth) in Fraunces with tabular lining figures.
- **Do** keep the board and the read in the same first view on desktop, and the board with Play and Hint first on mobile.
- **Do** give every control a 44 px target (40 px for chips and cubes), a visible brass focus ring, and a state that is not shown by colour alone.
- **Do** keep reduced motion gentle rather than empty: under `prefers-reduced-motion` tiles jump, new and doubled tiles fade in, and a blocked move shows its edge in brass instead of leaning.
- **Do** let the screen's shape choose the layout: landscape opens the case on one screen, portrait folds it with the board and Play in the first view.

### Don't:
- **Don't** paint wood grain, brass knuckles, bevel edges or engraved text-shadows: the materials are flat colours with real shadows.
- **Don't** use small uppercase tracked labels as section headings. Headings are Fraunces titles in sentence case.
- **Don't** bring back the original 2048 beige-and-orange palette, or any hue outside the ageing ivory path.
- **Don't** quote a timing finer than the browser can measure. Under 1 ms is reported as "under 1 ms".
- **Don't** animate what changes on almost every move (the score, the status) or anything a held key repeats.
