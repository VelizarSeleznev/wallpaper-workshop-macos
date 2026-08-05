# Apple glass storefront and Workshop filters

Status: approved by delegated user choice on 2026-08-05.

## Goal

Make Wallpaper Workshop feel like a focused first-party macOS media browser:
quiet, spatial, translucent, and immediately understandable. Add real Steam
Workshop filtering for Wallpaper Engine's type, age-rating, genre, and feature
tags, including an explicit `18+` choice backed by Steam's `Mature` tag.

The wallpaper artwork is the visual subject. Chrome should frame it, not
compete with it.

## Chosen direction

Three directions were considered:

1. **Apple media browser — chosen.** A restrained split-view storefront with a
   floating glass toolbar, Photos-like artwork grid, and inspector whose ambient
   tint comes from the selected preview. This is the clearest fit for browsing
   visual media on macOS.
2. **System Settings utility.** More literal native lists and forms. It would be
   familiar but too administrative for artwork discovery.
3. **Vision Pro glass gallery.** Deeper blur, larger cards, and more motion. It
   would look dramatic but would reduce information density and feel imitative
   on a Mac.

The chosen direction keeps the current dark environment but removes the
game-launcher styling: fewer outlined pills, less heavy rounded typography, no
cyan glow around every selected element, and no ornamental labels that do not
carry information.

## Visual system

### Color tokens

- `canvas`: `#0D0F12` — neutral dark window background
- `surface`: `#171A1F` — elevated fallback beneath native material
- `surfaceRaised`: `#20242A` — pressed and selected secondary surfaces
- `ink`: `#F5F7FA` — primary labels and titles
- `inkSecondary`: `#A7ADB7` — metadata and secondary controls
- `accent`: `#0A84FF` — macOS system-blue actions and selection
- `mature`: `#FF9F0A` — age-sensitive filter state, used sparingly

Native `NSVisualEffectView` materials provide the actual translucency. Flat
colors are fallbacks and contrast anchors, not fake glass gradients.

### Typography

- SF Pro Display through `.system` for page title and selected wallpaper title
- SF Pro Text through `.system` for controls, metadata, and body labels
- SF Mono only for item IDs and compact counts

Use default system design rather than `.rounded` everywhere. Hierarchy comes
from size, weight, and spacing: 22/semibold title, 15/semibold section labels,
13/regular controls, 11/medium metadata.

### Shape and motion

- 14–18 pt continuous corners on major surfaces
- 9–11 pt corners on controls
- one-pixel inner highlight and soft shadow only on floating surfaces
- 120–180 ms hover/selection transitions
- card hover uses a subtle lift and highlight, not a visible zoom
- respect Reduce Motion by removing lift and crossfade animation

### Signature element

The inspector takes a restrained ambient color wash from its selected preview:
a large blurred duplicate behind a native material panel. It makes every
wallpaper detail view distinct while the toolbar and grid remain calm.

## Layout

```text
┌──────────────────────────────────────────────────────────────────────┐
│  icon  Wallpaper Workshop   [ search........................ ]  ◉  ▣ │
├──────────────────────────────────────────────────────────────────────┤
│  [Trending | Top | New]  [Filters 3]  active filter chips     count │
│                                                                      │
│  ┌────────┐ ┌────────┐ ┌────────┐ ┌────────┐ │  large preview       │
│  │ artwork│ │ artwork│ │ artwork│ │ artwork│ │  title / author      │
│  │ title  │ │ title  │ │ title  │ │ title  │ │  tags                │
│  └────────┘ └────────┘ └────────┘ └────────┘ │  primary action      │
│  ┌────────┐ ┌────────┐ ┌────────┐ ┌────────┐ │  status              │
└──────────────────────────────────────────────────────────────────────┘
```

The top bar becomes a single floating visual hierarchy: compact identity,
wide search, refresh, playback state, and a storefront/library segmented
switch. Sorting and filtering live directly above the grid because they modify
the collection, not the application.

## Filter model

The live Wallpaper Engine Workshop exposes `Special Filters`, `Type`, `Age
Rating`, and `Genre`. The design implements the high-value subsets while using
Steam's exact English tag names in requests and Russian labels in the UI.

### Type — single choice

- Any
- Scene → `Scene`
- Video → `Video`
- Web → `Web`
- Application → `Application`

### Age rating — single choice

- Any
- For everyone → `Everyone`
- Questionable → `Questionable`
- 18+ → `Mature`

The `18+` control uses the orange mature token and an `18.circle.fill` symbol.
It is an explicit filter, not a hidden mode or an inferred keyword.

### Genre — single choice

Expose the official Workshop list in a searchable menu: Abstract, Animal,
Anime, Cartoon, CGI, Cyberpunk, Fantasy, Game, Girls, Guys, Landscape,
Medieval, Memes, MMD, Music, Nature, Pixel art, Relaxing, Retro, Sci-Fi,
Sports, Technology, Television, Vehicle, and Unspecified.

### Features — multiple choice

Start with the useful official feature tags: Audio responsive, 3D,
Customizable, Puppet Warp, HDR, Media Integration, and Video Texture.

All active tag values are emitted as repeated `requiredtags[]` query items.
Steam applies them together. Sort and text search remain independent.

## Filter interaction

The `Filters` toolbar button opens a native-material popover rather than a
dense permanent sidebar. It contains four clear sections with radio rows for
Type/Age/Genre and check rows for Features. A footer offers `Reset` and `Show
results`; changes apply together to avoid reloading the catalog after every
click.

After applying, compact removable chips appear beside the filter button.
Clicking a tag on an item maps it into the same filter state when known; an
unknown creator tag becomes a custom required tag. Removing a chip immediately
reloads the collection.

If Steam returns no Mature results because of Community/account visibility,
the empty state explains that Steam did not return items for the selected age
filter rather than claiming no such wallpapers exist.

## Component boundaries

- `WorkshopCatalogFilters.swift`: filter value types, localized labels,
  canonical Steam tag values, active-tag composition, and equality.
- `WorkshopCatalog.swift`: request accepts `[String]`, emits repeated
  `requiredtags[]`, and the view model owns committed/applied filter state.
- `WorkshopGlassStyle.swift`: native visual-effect bridge, glass surface
  modifier, tokens, button styles, and reduced-motion-aware hover treatment.
- `ContentView.swift`: collection layout, filter popover presentation, active
  chips, and inspector composition.

No wallpaper runtime or download orchestration behavior changes in this pass.

## Error and state behavior

- Preserve the existing catalog during filter reload and show a small progress
  indicator in the toolbar instead of replacing the grid with a blank screen.
- A failed filter request keeps the active filter chips visible and offers a
  retry.
- Reset clears Type, Age, Genre, Features, and custom tags but does not reset
  sort or search text.
- Storefront and local-library modes retain their current independent search
  values.

## Verification

- Unit-test exact repeated `requiredtags[]` URL encoding and stable tag order.
- Unit-test age label ↔ Steam value mapping, especially `18+` → `Mature`.
- Unit-test apply/reset and unknown creator-tag behavior.
- Preserve catalog pagination, search, auto-apply intent, scene runtime, and
  wallpaper layout tests.
- Build and sign the release application.
- Visually verify at the default 1240×790 size and the 980×680 minimum:
  toolbar fit, popover scrolling, grid density, selected card, inspector,
  loading/error states, Mature filter, and Reduce Motion behavior.

## Non-goals

- Do not implement Steam account preference management or bypass Steam content
  visibility rules.
- Do not add creator-defined arbitrary tag discovery beyond tags already
  returned with items.
- Do not change scene rendering, downloading, authentication, or wallpaper
  activation behavior.

## Source of truth

The tag names above were checked against the live Wallpaper Engine Workshop
browse metadata on 2026-08-05:
<https://steamcommunity.com/workshop/browse/?appid=431960&section=readytouseitems>
