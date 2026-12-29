// vvv memdump — shared types for the process memory dumper.
//
// Output layout (one folder per dump, easy to zip and hand over):
//   index.json    -> manifest: modules, regions, hashes
//   modules.bin   -> module images, file offset == RVA inside the module
//   regions.bin   -> non-module readable regions, concatenated
//   full.dmp      -> optional Windows minidump (MiniDumpWithFullMemory)
#pragma once

#include <cstdint>
#include <cstddef>
#include <string>
#include <vector>

namespace vvv {

struct Region {
    uint64_t start = 0;
    uint64_t end = 0;
    uint64_t size = 0;       // end - start
    uint64_t fileOffset = 0; // offset inside regions.bin
    bool readable = false;
    bool writable = false;
    bool executable = false;
    bool image = false;      // belongs to a module image
    bool dumped = false;     // bytes actually read
    std::string perm;        // "r-x"
    std::string path;        // backing file, "" for anonymous memory
};

struct ModuleInfo {
    std::string name;
    std::string path;
    uint64_t base = 0;
    uint64_t size = 0;       // SizeOfImage
    uint64_t fileOffset = 0; // offset inside modules.bin
    bool dumped = false;
    std::string sha256;
};

struct DumpOptions {
    uint32_t pid = 0;
    std::string processName;      // case-insensitive substring of the exe name
    std::string outDir = "memdump";
    bool dumpRegions = true;
    bool dumpModules = true;
    bool minidump = false;
    bool listOnly = false;
};

struct DumpResult {
    std::vector<Region> regions;
    std::vector<ModuleInfo> modules;
    std::string rawFile = "regions.bin";
    std::string modulesFile = "modules.bin";
    std::string indexFile = "index.json";
    std::string minidumpFile;
    uint64_t bytesWritten = 0;
    uint64_t bytesSkipped = 0;
};

// Implemented once per platform (platform_linux.cpp / platform_windows.cpp).
bool platformListProcesses(const std::string& nameFilter, std::string& out, std::string& err);
bool platformDump(const DumpOptions& opt, DumpResult& res, std::string& err);

// Small helpers shared by both platforms.
std::string sha256Hex(const void* data, size_t len);
std::string jsonEscape(const std::string& s);
std::string jsonEscapePath(const std::string& s); // backslashes -> forward slashes
bool writeFileBytes(const std::string& path, const void* data, size_t len, std::string& err);

// Streaming SHA-256 (module images are hashed while being written).
class Sha256 {
public:
    Sha256();
    void update(const void* data, size_t len);
    std::string hex();

private:
    void transform(const uint8_t block[64]);
    uint32_t state_[8];
    uint64_t bitlen_ = 0;
    uint8_t buf_[64];
    size_t buflen_ = 0;
};

} // namespace vvv
