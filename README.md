# Wallpaper Workshop for macOS

An unofficial native macOS browser, downloader, library, and live-wallpaper
player for Wallpaper Engine Steam Workshop projects.

Wallpaper Workshop talks directly to Steam's public catalog, delegates owned
content downloads to the open-source SteamRE DepotDownloader, and plays
compatible projects through an integrated native runtime. The complete app and
runtime live in this repository; there is no separate private wallpaper engine.

> This project is independent and is not affiliated with or endorsed by Valve,
> Steam, Wallpaper Engine, or Workshop creators. It does not bundle Wallpaper
> Engine or any Workshop item. Users are responsible for having access to the
> content they download and for following the applicable Steam and creator
> terms.

## Features

- Live Steam Workshop catalog with trending, top-rated, newest, search, and
  composable type, genre, feature, and age filters (including Wallpaper
  Engine's `Mature` / 18+ rating)
- Transparent terminal-style macOS interface with a non-overlapping selection
  sidebar and Space-bar Quick Look for remote and downloaded projects
- Invisible infinite-scroll loading with unique-item deduplication
- Immediate catalog cards followed by background tag enrichment, plus a
  bounded, coalescing image pipeline so scrolling cannot start an unbounded
  number of network/decode jobs
- Steam Mobile QR authentication through DepotDownloader
- Searchable local download library with previews, metadata, Finder reveal,
  and recoverable move-to-Trash
- Native multi-display playback for video, GIF, images, and local web projects
- Read-only `scene.pkg` VFS, capability inspection, and first static image-layer
  playback for compatible scene projects
- Optional FFmpeg conversion for WebM, MKV, and other unsupported containers
- Pause, resume, stop, persistent playback, and `⌘N` storefront reopening

The UI is currently Russian; localization contributions are welcome.

## Project support

| Wallpaper Engine project | Status on macOS |
| --- | --- |
| Video | Plays natively |
| GIF / image | Plays natively |
| Local web | Plays through WebKit |
| `scene.pkg` scene | First compatible static image-layer; effects, particles, text composition, audio response, and SceneScript are not rendered yet |
| Windows application | Download-only; cannot run natively |

## Requirements

- Apple Silicon Mac running macOS 14 or newer
- Xcode / Swift 6 toolchain
- A Steam account that owns Wallpaper Engine
- Steam Mobile for first-time QR authorization

Install the external tools with Homebrew:

```sh
brew tap steamre/tools
brew install --cask steamre/tools/depotdownloader
brew install ffmpeg # optional, used for conversion-only containers
```

The app never asks for a Steam password. DepotDownloader manages Steam's login
flow and stores its own refresh token outside this repository.

## Build and test

```sh
swift test
./Scripts/package-app.sh
```

Inspect a locally owned package or extract the first compatible static layer:

```sh
swift run we-scene-inspect /path/to/scene.pkg
swift run we-scene-inspect --static-frame /path/to/scene.pkg /tmp/frame.png
```

The inspector reads entries through the package VFS; it does not unpack the
Workshop project into the repository.

The packaged app is written to `dist/Wallpaper Workshop.app`. The packaging
script uses the first available Apple code-signing identity, or ad-hoc signing
when no identity is installed. Override either value when needed:

```sh
WALLPAPER_WORKSHOP_SIGNING_IDENTITY="Apple Development: ..." \
WALLPAPER_WORKSHOP_BUNDLE_ID="com.example.wallpaper-workshop" \
./Scripts/package-app.sh
```

Downloaded items are stored in:

```text
~/Wallpaper Engine Workshop/<item-id>/
```

For component ownership and external boundaries, see
[`docs/architecture.md`](docs/architecture.md). The evidence, candidate-runtime
decision, and proposed macOS port are in
[`docs/scene-runtime-research.md`](docs/scene-runtime-research.md).

## License

Wallpaper Workshop is licensed under the GNU General Public License v3.0.
The desktop-window and looping-playback architecture in
`WallpaperPlayer.swift` is adapted from
[Luviosa](https://github.com/ibuhs/Luviosa), also GPL-3.0. The package parser
is adapted from
[linux-wallpaperengine](https://github.com/Almamu/linux-wallpaperengine/tree/b016d7d1fdcf4e5fd2f9c9fa420a8aaa07fee02d),
also GPL-3.0. See
[`ThirdPartyNotices.md`](Resources/ThirdPartyNotices.md) and [`LICENSE`](LICENSE).
