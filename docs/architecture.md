# Architecture

Wallpaper Workshop is one Swift Package and one native macOS process. The
storefront, Steam download orchestration, local library, project resolver, and
wallpaper runtime are all built from this repository.

## Components

- `WorkshopCatalog.swift` queries and parses Steam's public Workshop catalog.
- `WorkshopViewModel.swift` launches SteamRE DepotDownloader for authenticated
  downloads and redacts the local Steam account name from displayed logs.
- `WorkshopLibrary.swift` indexes downloaded projects without copying their
  content into the application repository.
- `WallpaperPlayer.swift` resolves supported Wallpaper Engine project files
  and renders them in desktop-level AppKit windows using AVFoundation, WebKit,
  and native image views.
- `ContentView.swift` provides the SwiftUI storefront, library, and controls.

## External boundaries

DepotDownloader and FFmpeg are separately installed command-line tools. They
are invoked as processes and are not vendored, modified, or linked into the
application. Workshop projects remain in the user's download directory and
are never part of this source repository or its releases.

## Supported projects

The integrated runtime plays video, GIF, static-image, and local web projects.
Wallpaper Engine `scene.pkg` projects and Windows application projects are
currently download-only. Scene playback is technically feasible but requires a
substantial compatible runtime; see `scene-runtime-research.md`. Any future
implementation must be independently reviewed for content rights, security,
and GPL compatibility before it is merged.

## License provenance

The desktop-window and looping-playback architecture in
`WallpaperPlayer.swift` was adapted from Luviosa. Luviosa is GPL-3.0, so this
repository is distributed as a GPL-3.0 work. See `ThirdPartyNotices.md` and the
root `LICENSE` file.
