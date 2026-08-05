# Architecture

Wallpaper Workshop is one Swift Package and one native macOS process. The
storefront, Steam download orchestration, local library, project resolver, and
wallpaper runtime are all built from this repository.

## Components

- `WorkshopCatalog.swift` queries and parses Steam's public Workshop catalog.
  `WorkshopCatalogFilters.swift` maps typed UI filters to deterministic,
  repeated `requiredtags[]` query parameters; the visible 18+ option uses
  Steam's canonical `Mature` tag.
- `WorkshopViewModel.swift` launches SteamRE DepotDownloader for authenticated
  downloads and redacts the local Steam account name from displayed logs.
- `WorkshopLibrary.swift` indexes downloaded projects without copying their
  content into the application repository.
- `WallpaperPlayer.swift` resolves supported Wallpaper Engine project files
  and renders them in desktop-level AppKit windows using AVFoundation, WebKit,
  and native image views. Static images and extracted scene frames use centered
  aspect-fill cropping so display aspect-ratio differences cannot expose the
  window's black background.
- `WESceneRuntime` is a narrow C++/C-ABI, read-only package VFS adapted from
  `linux-wallpaperengine` at the pinned revision recorded in the third-party
  notices. It validates the package directory and serves bounded entry reads.
- `WESceneKit` inspects scene capabilities and resolves the first compatible
  static image object through scene, model, material, and texture metadata.
- `we-scene-inspect` exposes package diagnostics and static-frame extraction
  without starting the desktop player.
- `ContentView.swift` provides the SwiftUI storefront, library, and controls.
  Its macOS 14 visual system uses native SwiftUI materials, system typography,
  and a separate filter popover without depending on newer glass-only APIs.

## External boundaries

DepotDownloader and FFmpeg are separately installed command-line tools. They
are invoked as processes and are not vendored, modified, or linked into the
application. Workshop projects remain in the user's download directory and
are never part of this source repository or its releases.

## Supported projects

The integrated runtime plays video, GIF, static-image, and local web projects.
For a compatible Wallpaper Engine `scene.pkg`, it can display the first static
image layer. This is an intentionally bounded MVP, not full scene playback:
layer composition, DXT texture decoding, effects/shaders, text composition,
particles, audio response, base-asset resolution, and SceneScript are not yet
executed. Windows application projects remain download-only. See
`scene-runtime-research.md` for the compatibility roadmap and security model.

## License provenance

The desktop-window and looping-playback architecture in
`WallpaperPlayer.swift` was adapted from Luviosa. Luviosa is GPL-3.0, so this
repository is distributed as a GPL-3.0 work. See `ThirdPartyNotices.md` and the
root `LICENSE` file. The package directory parser is adapted from the GPL-3.0
`linux-wallpaperengine` project at a pinned upstream revision; the precise
provenance and local modifications are recorded in `ThirdPartyNotices.md`.
