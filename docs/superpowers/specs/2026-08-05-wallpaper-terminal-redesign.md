# Wallpaper Terminal redesign

Status: approved by the user on 2026-08-05.

## Goal

Replace the current split-view storefront with a fast, legible, transparent
macOS wallpaper browser inspired by a focused terminal window. The application
must feel calm at first glance, preserve the artwork as the visual subject, and
never place a detail surface over the collection.

This pass addresses layout, preview interaction, and catalog/image loading as
one system. Applying another material treatment to the current fixed inspector
would not solve the reported overlap, slow initial paint, or weak preview.

## Chosen direction

Three directions were considered:

1. **Wallpaper Terminal — chosen.** One translucent canvas, a command-style
   toolbar, an adaptive artwork grid, a contextual trailing inspector that
   reflows the grid, and a centered Quick Look surface shown only on demand.
2. **Finder with Quick Look.** A permanent navigation sidebar and conventional
   file browser would be familiar but would make discovery feel administrative.
3. **Immersive artwork wall.** A near-fullscreen masonry gallery would be
   dramatic but less predictable, more expensive to render, and less suitable
   for filtering and download management.

Wallpaper Terminal is closest to the supplied Ghostty reference: hierarchy is
created by alignment, type, translucency, and restrained utility color rather
than by stacked floating cards.

## Problems being replaced

- The current fixed-width inspector shares an `HStack` with the grid while its
  large preview, ambient duplicate, and material occupy a visually dominant
  region. At wide sizes it appears to overlay the collection; at narrow sizes
  it compresses the grid.
- A reset load clears `items` and waits for both the Workshop HTML request and
  a second published-file-details request before showing the first card.
- Every visible card owns an independent image task without a shared
  concurrency budget. High-density layouts can begin many decodes together.
- The selected inspector loads a larger preview immediately and an animated
  `NSImage` when available, even during rapid selection changes.
- The large permanent inspector is not a real project preview: before an item
  is downloaded, Steam only supplies catalog artwork. Its size implies live
  playback that the data source cannot provide.
- Top-bar controls have fixed widths and compete for space instead of
  collapsing deliberately.

## Product model

The app has three visible layers with explicit layout ownership:

1. **Command bar** — app mode, query, sort/filter commands, refresh, and current
   playback status.
2. **Collection canvas** — adaptive artwork grid and inline loading/error
   feedback.
3. **Contextual detail** — selecting a card inserts a fixed-width trailing
   inspector into the `HStack`, reflowing the collection. A centered Quick Look
   overlay appears only on explicit preview and is dismissed with Escape,
   Space, or an explicit close control.

There is no surface positioned over the gallery during ordinary selection.

## Visual system

### Window material

- Configure the application window as non-opaque with a clear AppKit
  background.
- Place one `NSVisualEffectView` using an under-window/sidebar-class material
  behind the complete SwiftUI hierarchy.
- Add a single neutral graphite tint above the material for reliable contrast.
- Do not blur duplicates of the selected artwork behind application chrome.
- Keep the material active when the app is not key so the window does not flash
  to an unrelated solid color.

### Tokens

- `graphite`: `#111318` at 72% over native material
- `graphiteRaised`: `#1A1D24` at 82% for Quick Look and the selection inspector
- `ink`: `#F2F3F5`
- `inkSecondary`: `#A6A9B0`
- `inkQuiet`: `#737780`
- `terminalAccent`: `#B8A5D9`, derived from the lavender utility accent in the
  supplied terminal reference
- `success`: `#87C9A5`
- `mature`: `#E89A68`
- `hairline`: white at 9%

### Type

- SF Pro Text for titles, buttons, and metadata.
- SF Mono for the command prompt, result counts, item IDs, keyboard hints, and
  loading status.
- No global rounded type treatment and no all-caps ornamental headings.
- Card titles use 13 pt semibold; metadata 11 pt regular; command text 13 pt;
  Quick Look title 20 pt semibold.

### Shape and motion

- Window content uses no decorative outer card.
- Artwork corners are 10 pt; controls 8 pt; Quick Look 16 pt.
- Selection is a one-pixel lavender stroke and a small terminal-style cursor
  marker, not a glow or scale effect.
- A card may lift by one point on hover. Reduce Motion removes the lift and all
  crossfades.
- Quick Look uses one 140 ms opacity/scale transition. No ambient looping
  animation is added to the interface.

### Signature element

The command field starts with a real visual prompt:

```text
workshop › _
```

The prompt is not decorative. Typing searches; `⌘K` focuses it; commands such
as `type:scene`, `genre:anime`, and `rating:18+` become removable filter tokens.
The existing filter popover remains available from the prompt's trailing
control for users who do not want command syntax.

## Layout

```text
┌──────────────────────────────────────────────────────────────────┐
│ workshop › search…           [trend] [filters 2]   ↻   downloads │
├──────────────────────────────────────────────────────────────────┤
│  30 results · loading tags…                                     │
│                                                                  │
│  ┌───────────┐ ┌───────────┐ ┌───────────┐ │ selection          │
│  │ artwork   │ │ artwork   │ │ artwork   │ │ ┌───────────────┐  │
│  └───────────┘ └───────────┘ └───────────┘ │ │ preview       │  │
│  title         title         title         │ └───────────────┘  │
│  author · type author · type author · type │ title · tags       │
│  ┌───────────┐ ┌───────────┐ ┌───────────┐ │ [download/install] │
│  │ artwork   │ │ artwork   │ │ artwork   │ │                   │
└──────────────────────────────────────────────────────────────────┘
```

### Command bar

- Height: 54 pt with 14 pt horizontal insets.
- Identity collapses to the prompt; the separate icon/title block is removed.
- The search field receives remaining width and has a 260 pt minimum.
- Sort is one compact menu, not a permanent segmented control.
- Filters show as one button with a count. Applied filters render as tokens
  inside or directly below the command field only when space permits.
- Refresh is icon-only. Playback status and Downloads are compact controls;
  at constrained widths, playback moves into an overflow menu before the
  search field is compressed.

### Collection

- Use an adaptive grid with 210 pt minimum and 310 pt maximum card width.
- Artwork uses a 16:10 frame so wallpaper composition is readable. Portrait
  catalog images are aspect-filled and visibly cropped rather than creating
  uneven card heights.
- Title and author/type metadata sit below the image on the canvas, not inside
  a dark gradient covering the artwork.
- At 980 pt window width the unselected collection keeps at least three
  columns. At large desktop widths it grows to six or seven columns; opening
  the inspector reflows the adaptive grid into the remaining width.
- An initial page uses quiet aspect-ratio placeholders only until HTML arrives.
  Later page loads add a single progress row at the bottom.

### Selection inspector

- Single-click selects and inserts a 388 pt trailing inspector as a sibling of
  the collection, never as an overlay.
- The inspector contains the selected preview, title, author, item ID, tags,
  download/install controls, authentication progress, and player status.
- Its close control removes the inspector and returns the full width to the
  collection.

### Quick Look

- Open with Space, double-click, or the inspector's Preview control.
- Use a centered surface capped at 920×680 pt and inset at least 32 pt from the
  window edges.
- The left/top region contains a correctly fitted preview; metadata and actions
  occupy a compact footer rather than a permanent right column.
- A remote catalog item shows a progressively loaded Steam poster and labels it
  `Steam preview`. The UI does not imply it is live.
- A downloaded compatible video, GIF, image, or web project uses a local preview
  component. Video playback is muted and loops; web preview is sandboxed by the
  existing local-project boundary. A scene package displays the currently
  supported resolved frame and identifies it as a static scene preview.
- Quick Look never installs or activates a wallpaper merely by opening.
- The close control, Escape, and Space all return focus to the selected card.

## Loading architecture

### Catalog phases

Split the current catalog fetch into independently observable phases:

1. `fetchPage` downloads and parses Workshop HTML, returning core card data.
2. The view model publishes those cards immediately.
3. `fetchTags` requests published-file details in the background and merges
   tags by immutable item ID.

Sort, filter, search, and refresh use a generation token. Results from an older
generation are ignored after a newer request begins.

During a reset request, keep the previous collection visible with a thin
command-bar progress indicator. Replace it atomically only when the next HTML
page succeeds. A failure leaves the old collection usable and presents an
inline retry notice.

### Image pipeline

Introduce one shared image repository:

- Maximum six concurrent network/decode jobs.
- Coalesce requests for the same URL.
- Cancel a consumer when its card leaves the active lazy-grid task; cancel the
  underlying job when no consumers remain.
- Use `URLCache` for response data and an `NSCache` with a 96 MB total-cost
  limit for decoded images.
- Card requests use the Workshop thumbnail URL and target display scale; they
  never request the 768 pt variant.
- Quick Look debounces selection for 120 ms before requesting the larger URL.
- Decode and downsample off the main actor, then publish only the final image on
  the main actor.
- Never animate grid thumbnails. Animation is allowed only in an open Quick
  Look surface.

## Modes and filters

- Storefront and Downloads use the same command-bar shell and collection
  geometry.
- Switching modes preserves each mode's query and selection independently.
- The typed Workshop filter model and exact Steam tags remain unchanged.
- The filter popover is visually simplified to match the terminal shell but
  retains Type, Age, Genre, Features, Reset, and Apply.
- `18+` continues to map to `Mature` and uses the muted mature token rather than
  bright warning chrome.

## Errors and empty states

- HTML/catalog failure: retain prior results and show
  `catalog unavailable · retry` beneath the command bar.
- Tag enrichment failure: cards remain usable; result status reads
  `tags unavailable` without treating the catalog as failed.
- Thumbnail failure: show a quiet checker/placeholder and a retry action on
  hover; do not show a spinner indefinitely.
- Quick Look remote preview failure: retain metadata and actions, show
  `Steam preview unavailable` in the preview frame.
- No results: show the active query and offer `clear filters`; do not replace
  the screen with a generic error illustration.

## Accessibility and keyboard behavior

- `⌘K` focuses the command field.
- Arrow keys move selection through the grid when it has focus.
- Space opens/closes Quick Look; Escape closes Quick Look and leaves the
  inspector selection intact.
- Every artwork image has a title/author accessibility label.
- The selection inspector and Quick Look announce changes without moving VoiceOver
  focus unexpectedly.
- All text and essential strokes meet contrast requirements against the tinted
  material in active and inactive window states.

## Component boundaries

- `WallpaperTerminalWindow.swift`: transparent window integration and reliable
  Space, Escape, and Command-K handling outside text editing.
- `ContentView.swift`: command bar, adaptive collections, contextual inspector,
  Quick Look orchestration, filter/status surfaces, and existing actions.
- `WorkshopLocalProjectPreview.swift`: local preview routing for video, image,
  web, and compatible static scene projects.
- `WorkshopImageRepository.swift`: bounded requests, coalescing, cancellation,
  caching, and downsampling.
- `WorkshopCatalog.swift`: HTML-first page fetch, separate tag enrichment, and
  generation-safe view-model updates.

## Verification

### Unit and state tests

- HTML cards publish before a delayed tag response completes.
- Failed tag enrichment does not fail or clear the catalog.
- Stale generation results cannot replace a newer search/filter result.
- A reset load preserves the current collection until replacement HTML arrives.
- Image repository concurrency never exceeds six jobs.
- Identical URL requests coalesce and an unreferenced task cancels.
- Cache cost limit and card/full-preview URL choice are enforced.
- Existing filtering, pagination, download intent, scene resolution, and
  aspect-fill tests remain green.

### Runtime and visual checks

- Build and sign the release application.
- Measure time from launch to first card paint separately from tag completion.
- Scroll multiple pages while observing memory and ensuring no blank card reuse.
- Rapidly change selection and confirm only the settled Quick Look image loads.
- Verify remote poster, local video, GIF/image, web, and static-scene Quick Look
  paths without activating a wallpaper.
- Verify the default 1240×790 size, 980×680 minimum, and a wide desktop window.
- Confirm ordinary selection reflows rather than covers the grid, and Quick
  Look is the only explicitly modal preview surface.
- Verify keyboard navigation and Reduce Motion.

## Scope boundaries

- Do not expand scene rendering, shader support, or package compatibility in
  this redesign.
- Do not stream protected Workshop project files before download.
- Do not change Steam authentication, download ownership checks, wallpaper
  activation, or current file locations.
- Do not use private macOS visual-effect APIs or require a version newer than
  macOS 14.
- Do not persist remote Workshop artwork inside the repository or app bundle.
