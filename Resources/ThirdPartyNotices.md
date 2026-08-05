# Third-Party Notices

## Luviosa wallpaper runtime

The desktop-level window and looping playback architecture in
`WallpaperPlayer.swift` is adapted from Luviosa by Shubi:

- Source: https://github.com/ibuhs/Luviosa
- Upstream revision reviewed: `dd9484ec692a01f8df3a89ccee8686925b49cd1c`
- License: GNU General Public License version 3
- Local modifications: Wallpaper Engine project resolution, GIF and web
  playback, FFmpeg conversion, persistent single-app control, and the
  Wallpaper Workshop storefront integration.

The full GPL-3.0 license is included as `LICENSE`.

## linux-wallpaperengine package runtime

The `PKGV` package directory layout and parser logic in `WESceneRuntime` are
adapted from Almamu/linux-wallpaperengine:

- Source: https://github.com/Almamu/linux-wallpaperengine
- Upstream revision used: `b016d7d1fdcf4e5fd2f9c9fa420a8aaa07fee02d`
- License: GNU General Public License version 3
- Upstream files studied: `PackageParser.*`, `Package.*`, `TextureParser.cpp`,
  and `Texture.h`
- Local modifications: narrow C ABI, macOS/Swift Package integration,
  directory and range validation, bounded read-only VFS access, Swift
  capability inspection, Apple Compression LZ4 decoding, and static image
  layer resolution.

No Workshop item or official Wallpaper Engine asset is redistributed.
