# Wallpaper Engine scene.pkg runtime research

Status: first implementation slice complete; full scene rendering remains a
roadmap item.

## Implemented macOS slice

The repository now contains a directly linked, GPL-3.0-compatible runtime
slice rather than a separate private engine:

- a hardened read-only `PKGV` package VFS behind a narrow C ABI;
- bounded Swift entry reads and a JSON capability report;
- `TEXV0005` / `TEXI0001` parsing for `TEXB0001` through `TEXB0004`;
- embedded PNG/JPEG/GIF payloads, including raw-LZ4 decompression;
- resolution of the first visible image object through its model, material,
  and texture reference;
- a standalone `we-scene-inspect` diagnostic CLI and synthetic test fixtures;
- application integration that caches and displays the resolved static frame.

The implementation does not yet composite multiple layers or render raw DXT
textures, effects, shaders, text, particles, audio response, SceneScript, or
missing user-owned base assets. A static-layer success must therefore not be
reported as visually equivalent scene playback.

## Evidence from a local package

A user-owned `scene.pkg` sample was inspected read-only. No Workshop content,
extracted assets, or identifying metadata is included in this repository.

The sample is a readable `PKGV0024` container with 74 entries. It includes 13
textures (12 using `TEXB0004`, including DXT5 data), 24 scene objects, 20
effects, text layers, SceneScript fields, and particle systems with child
systems. It also refers to base Wallpaper Engine assets that are not contained
in the Workshop package.

This proves that scene playback is technically possible without treating the
package as an opaque DRM blob. It also proves that extracting a preview image
is not enough: compatible playback needs a package VFS, texture decoder, scene
graph, materials and shaders, text, scripts, particles, and user-owned base
assets.

## Candidate runtimes

### Recommended foundation: linux-wallpaperengine

[`Almamu/linux-wallpaperengine`](https://github.com/Almamu/linux-wallpaperengine/tree/b016d7d1fdcf4e5fd2f9c9fa420a8aaa07fee02d)
is GPL-3.0 and already implements the relevant package and texture parsing,
effects, shaders, text, particles, SceneScript/QuickJS, and audio response.
Its core is the best current starting point, but its Linux platform layer is
tightly coupled to OpenGL, PulseAudio, X11/Wayland, and DBus.

### Useful references

- [`RePKG`](https://github.com/notscuffed/repkg/tree/8005eb271f4cb5b9e375bafa912029a0d67b5eb8)
  is an MIT-licensed reference for package and texture parsing, not a renderer.
- [`LumaWall`](https://github.com/jk2005-alt/LumaWall/tree/80c40364d79e2394006cbeffb901c4c522a692fb)
  is an MIT-licensed Swift/Metal experiment, but it does not currently cover
  the TEXB0004/DXT5, effect, script, and particle features needed by the sample.
- [`open-wallpaper-engine`](https://github.com/waywallen/open-wallpaper-engine/tree/8bdec2e5f5552beb43beaf2b367cfe4f22c0856b)
  is a capable Vulkan implementation under GPL-2.0-only. It must not be copied
  into this GPL-3.0-only program without a compatible relicensing grant.

## Proposed single-repository architecture

1. Keep the current SwiftUI/AppKit application as the catalog, downloader,
   library, controls, and desktop-window host.
2. Extend the in-repository GPL-3.0 C++ target, `WESceneRuntime`, from its
   current isolated and attributed package core.
3. Preserve the narrow C ABI exposed to Swift as the native core grows.
4. Replace Linux platform services with AVFoundation, Accelerate/vDSP,
   CoreText, and AppKit adapters.
5. Read packages through a read-only VFS. Add a separate layered VFS for base
   assets obtained locally by a user who owns Wallpaper Engine.
6. Sandbox QuickJS: no filesystem, network, process launch, or arbitrary shell
   execution.
7. Run scene rendering in a helper process or XPC service so malformed packages
   and shaders cannot crash the storefront.

An OpenGL 3.3 proof is the shortest path because it matches the candidate
runtime, although OpenGL is deprecated on macOS. A durable Metal renderer will
need a shader translation path, likely through SPIR-V and SPIRV-Cross or a
dedicated Wallpaper Engine shader adapter.

## Delivery estimate

For one experienced developer:

- 2-4 days: safe parser, capability report, and synthetic fixtures
- 1-2 weeks: static layers, TEXB0004/DXT textures, and a preview window
- 6-10 weeks: the inspected sample, including effects, text, particles,
  scripts, and base-asset resolution
- 3-6 months: useful compatibility across a broad Workshop corpus

The main risks are visual equivalence for complex shaders, availability and
versioning of required user-owned base assets, rare particle operators, and
SceneScript compatibility.

## Content boundary

Do not commit downloaded Workshop packages, extracted textures, fonts,
shaders, or official Wallpaper Engine assets. Tests must use independently
created synthetic fixtures. User-owned content and base assets stay local and
are resolved only at runtime.
