#include "WESceneRuntime.h"

#include <filesystem>
#include <fstream>
#include <limits>
#include <string>
#include <unordered_set>
#include <utility>
#include <vector>

// The PKGV directory layout is adapted from PackageParser and PackageAdapter
// in Almamu/linux-wallpaperengine at revision
// b016d7d1fdcf4e5fd2f9c9fa420a8aaa07fee02d, GPL-3.0.

namespace {
constexpr uint32_t kMaximumHeaderLength = 64;
constexpr uint32_t kMaximumEntryCount = 100000;
constexpr uint32_t kMaximumEntryNameLength = 4096;

thread_local std::string g_lastError;

struct Entry {
    std::string name;
    uint64_t offset;
    uint64_t length;
};

bool fail(const std::string &message) {
    g_lastError = message;
    return false;
}

bool readBytes(
    std::ifstream &stream,
    uint64_t fileSize,
    uint64_t &cursor,
    char *output,
    uint64_t count
) {
    if (cursor > fileSize || count > fileSize - cursor) {
        return fail("Package header is truncated");
    }
    if (count > static_cast<uint64_t>(std::numeric_limits<std::streamsize>::max())) {
        return fail("Package field is too large to read");
    }
    stream.read(output, static_cast<std::streamsize>(count));
    if (!stream) {
        return fail("Cannot read package data");
    }
    cursor += count;
    return true;
}

bool readUInt32(
    std::ifstream &stream,
    uint64_t fileSize,
    uint64_t &cursor,
    uint32_t &value
) {
    unsigned char bytes[4] = {};
    if (!readBytes(
            stream,
            fileSize,
            cursor,
            reinterpret_cast<char *>(bytes),
            sizeof(bytes)
        )) {
        return false;
    }
    value = static_cast<uint32_t>(bytes[0])
        | static_cast<uint32_t>(bytes[1]) << 8
        | static_cast<uint32_t>(bytes[2]) << 16
        | static_cast<uint32_t>(bytes[3]) << 24;
    return true;
}

bool readSizedString(
    std::ifstream &stream,
    uint64_t fileSize,
    uint64_t &cursor,
    uint32_t maximumLength,
    std::string &value
) {
    uint32_t length = 0;
    if (!readUInt32(stream, fileSize, cursor, length)) {
        return false;
    }
    if (length == 0 || length > maximumLength) {
        return fail("Package contains an invalid sized string");
    }
    value.assign(length, '\0');
    if (!readBytes(stream, fileSize, cursor, value.data(), length)) {
        return false;
    }
    if (value.find('\0') != std::string::npos) {
        return fail("Package string contains an embedded NUL byte");
    }
    return true;
}

bool isSafeVirtualPath(const std::string &name) {
    if (name.empty() || name.find('\\') != std::string::npos) {
        return false;
    }
    const std::filesystem::path path(name);
    if (path.is_absolute()) {
        return false;
    }
    for (const auto &component : path) {
        if (component == "..") {
            return false;
        }
    }
    return true;
}
} // namespace

struct WEScenePackage {
    std::filesystem::path path;
    std::string version;
    uint64_t baseOffset;
    std::vector<Entry> entries;
};

extern "C" WEScenePackage *we_scene_package_open(const char *path) {
    g_lastError.clear();
    if (path == nullptr || path[0] == '\0') {
        fail("Package path is empty");
        return nullptr;
    }

    try {
        const std::filesystem::path packagePath(path);
        const uint64_t fileSize = std::filesystem::file_size(packagePath);
        std::ifstream stream(packagePath, std::ios::binary);
        if (!stream) {
            fail("Cannot open package");
            return nullptr;
        }

        uint64_t cursor = 0;
        std::string version;
        if (!readSizedString(
                stream,
                fileSize,
                cursor,
                kMaximumHeaderLength,
                version
            )) {
            return nullptr;
        }
        if (!version.starts_with("PKGV")) {
            fail("Package header does not start with PKGV");
            return nullptr;
        }

        uint32_t entryCount = 0;
        if (!readUInt32(stream, fileSize, cursor, entryCount)) {
            return nullptr;
        }
        if (entryCount > kMaximumEntryCount) {
            fail("Package entry count exceeds the safety limit");
            return nullptr;
        }

        std::vector<Entry> entries;
        entries.reserve(entryCount);
        std::unordered_set<std::string> names;
        for (uint32_t index = 0; index < entryCount; ++index) {
            std::string name;
            uint32_t offset = 0;
            uint32_t length = 0;
            if (!readSizedString(
                    stream,
                    fileSize,
                    cursor,
                    kMaximumEntryNameLength,
                    name
                )
                || !readUInt32(stream, fileSize, cursor, offset)
                || !readUInt32(stream, fileSize, cursor, length)) {
                return nullptr;
            }
            if (!isSafeVirtualPath(name)) {
                fail("Package contains an unsafe virtual path");
                return nullptr;
            }
            if (!names.insert(name).second) {
                fail("Package contains duplicate entry names");
                return nullptr;
            }
            entries.push_back(Entry {
                .name = std::move(name),
                .offset = offset,
                .length = length,
            });
        }

        const uint64_t baseOffset = cursor;
        if (baseOffset > fileSize) {
            fail("Package directory extends beyond the file");
            return nullptr;
        }
        const uint64_t payloadSize = fileSize - baseOffset;
        for (const auto &entry : entries) {
            if (entry.offset > payloadSize || entry.length > payloadSize - entry.offset) {
                fail("Package entry points outside the payload");
                return nullptr;
            }
        }

        return new WEScenePackage {
            .path = packagePath,
            .version = std::move(version),
            .baseOffset = baseOffset,
            .entries = std::move(entries),
        };
    } catch (const std::exception &error) {
        fail(std::string("Cannot open package: ") + error.what());
        return nullptr;
    }
}

extern "C" void we_scene_package_close(WEScenePackage *package) {
    delete package;
}

extern "C" const char *we_scene_runtime_last_error(void) {
    return g_lastError.c_str();
}

extern "C" const char *we_scene_runtime_upstream_revision(void) {
    return "Almamu/linux-wallpaperengine@b016d7d1fdcf4e5fd2f9c9fa420a8aaa07fee02d";
}

extern "C" const char *we_scene_package_version(const WEScenePackage *package) {
    return package == nullptr ? nullptr : package->version.c_str();
}

extern "C" uint32_t we_scene_package_entry_count(const WEScenePackage *package) {
    return package == nullptr ? 0 : static_cast<uint32_t>(package->entries.size());
}

extern "C" const char *we_scene_package_entry_name(
    const WEScenePackage *package,
    uint32_t index
) {
    if (package == nullptr || index >= package->entries.size()) {
        fail("Package entry index is out of range");
        return nullptr;
    }
    return package->entries[index].name.c_str();
}

extern "C" uint64_t we_scene_package_entry_size(
    const WEScenePackage *package,
    uint32_t index
) {
    if (package == nullptr || index >= package->entries.size()) {
        fail("Package entry index is out of range");
        return 0;
    }
    return package->entries[index].length;
}

extern "C" int we_scene_package_copy_entry(
    const WEScenePackage *package,
    uint32_t index,
    uint64_t entryOffset,
    void *output,
    size_t outputSize
) {
    g_lastError.clear();
    if (package == nullptr || index >= package->entries.size()) {
        fail("Package entry index is out of range");
        return 0;
    }
    const auto &entry = package->entries[index];
    if (entryOffset > entry.length || outputSize > entry.length - entryOffset) {
        fail("Requested entry range is out of bounds");
        return 0;
    }
    if (outputSize == 0) {
        return 1;
    }
    if (output == nullptr) {
        fail("Entry output buffer is NULL");
        return 0;
    }
    if (outputSize > static_cast<size_t>(std::numeric_limits<std::streamsize>::max())) {
        fail("Requested entry range is too large");
        return 0;
    }

    std::ifstream stream(package->path, std::ios::binary);
    if (!stream) {
        fail("Cannot reopen package");
        return 0;
    }
    const uint64_t absoluteOffset = package->baseOffset + entry.offset + entryOffset;
    if (absoluteOffset > static_cast<uint64_t>(std::numeric_limits<std::streamoff>::max())) {
        fail("Entry offset is too large");
        return 0;
    }
    stream.seekg(static_cast<std::streamoff>(absoluteOffset), std::ios::beg);
    if (!stream) {
        fail("Cannot seek to package entry");
        return 0;
    }
    stream.read(static_cast<char *>(output), static_cast<std::streamsize>(outputSize));
    if (!stream) {
        fail("Cannot read package entry");
        return 0;
    }
    return 1;
}
