#!/bin/zsh

set -euo pipefail

project_root="${0:A:h:h}"
product_name="Wallpaper Workshop"
executable_name="WallpaperWorkshopDownloader"
app_path="${project_root}/dist/${product_name}.app"
contents_path="${app_path}/Contents"
iconset_path="${project_root}/.build/AppIcon.iconset"
source_icon="${project_root}/Resources/AppIcon.png"
signing_identity="${WALLPAPER_WORKSHOP_SIGNING_IDENTITY:-}"
bundle_identifier="${WALLPAPER_WORKSHOP_BUNDLE_ID:-local.velizard.wallpaper-workshop}"

cd "$project_root"
swift build -c release --arch arm64

if [[ "$app_path" != "${project_root}/dist/${product_name}.app" ]]; then
  print -u2 "Refusing to clean unexpected app path: $app_path"
  exit 1
fi
rm -rf "$app_path"
mkdir -p "${contents_path}/MacOS" "${contents_path}/Resources"
cp "${project_root}/.build/arm64-apple-macosx/release/${executable_name}" \
  "${contents_path}/MacOS/${executable_name}"
cp "${project_root}/Resources/Info.plist" "${contents_path}/Info.plist"
cp "${project_root}/Resources/ThirdPartyNotices.md" \
  "${contents_path}/Resources/ThirdPartyNotices.md"
cp "${project_root}/LICENSE" "${contents_path}/Resources/LICENSE"
/usr/libexec/PlistBuddy -c \
  "Set :CFBundleIdentifier ${bundle_identifier}" \
  "${contents_path}/Info.plist"

mkdir -p "$iconset_path"
for spec in \
  "16 icon_16x16.png" \
  "32 icon_16x16@2x.png" \
  "32 icon_32x32.png" \
  "64 icon_32x32@2x.png" \
  "128 icon_128x128.png" \
  "256 icon_128x128@2x.png" \
  "256 icon_256x256.png" \
  "512 icon_256x256@2x.png" \
  "512 icon_512x512.png" \
  "1024 icon_512x512@2x.png"
do
  size="${spec%% *}"
  name="${spec#* }"
  sips -z "$size" "$size" "$source_icon" --out "${iconset_path}/${name}" >/dev/null
done

iconutil -c icns "$iconset_path" -o "${contents_path}/Resources/AppIcon.icns"
if [[ -z "$signing_identity" ]]; then
  signing_identity="$(
    security find-identity -v -p codesigning \
      | sed -n 's/.*"\(Apple Development:.*\)".*/\1/p' \
      | head -n 1
  )"
fi
signing_identity="${signing_identity:--}"

codesign --force --deep --sign "$signing_identity" \
  --identifier "$bundle_identifier" \
  "$app_path"
codesign --verify --strict --deep --verbose=4 "$app_path"

print "Packaged: $app_path"
print "Bundle ID: $bundle_identifier"
print "Signing identity: $signing_identity"
