#ifndef WE_SCENE_RUNTIME_H
#define WE_SCENE_RUNTIME_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct WEScenePackage WEScenePackage;

/**
 * Opens a Wallpaper Engine PKGV package as a validated, read-only archive.
 * Returns NULL on failure; call we_scene_runtime_last_error for details.
 */
WEScenePackage *we_scene_package_open(const char *path);

void we_scene_package_close(WEScenePackage *package);

const char *we_scene_runtime_last_error(void);
const char *we_scene_runtime_upstream_revision(void);

const char *we_scene_package_version(const WEScenePackage *package);
uint32_t we_scene_package_entry_count(const WEScenePackage *package);
const char *we_scene_package_entry_name(
    const WEScenePackage *package,
    uint32_t index
);
uint64_t we_scene_package_entry_size(
    const WEScenePackage *package,
    uint32_t index
);

/**
 * Copies a byte range from an archive entry into caller-owned memory.
 * Returns 1 on success and 0 on validation or I/O failure.
 */
int we_scene_package_copy_entry(
    const WEScenePackage *package,
    uint32_t index,
    uint64_t entry_offset,
    void *output,
    size_t output_size
);

#ifdef __cplusplus
}
#endif

#endif
