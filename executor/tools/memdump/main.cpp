// vvv memdump — CLI.
//
//   memdump --name RobloxPlayerBeta --out dump_01
//   memdump --pid 12345 --minidump
//   memdump --list --name roblox
//
// Genera: index.json + modules.bin + regions.bin (+ full.dmp opcional).
#include "common.h"

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>

namespace fs = std::filesystem;
using vvv::DumpOptions;
using vvv::DumpResult;

static void usage() {
    std::printf(
        "vvv memdump — dumper de memoria de proceso\n"
        "\n"
        "uso:\n"
        "  memdump [--pid N] [--name SUBSTR] [--out DIR] [opciones]\n"
        "\n"
        "opciones:\n"
        "  --pid N          pid exacto a dumpear\n"
        "  --name SUBSTR    nombre del proceso (case-insensitive, default 'roblox')\n"
        "  --out DIR        carpeta de salida (default: memdump_<pid>_<fecha>)\n"
        "  --no-regions     no dumpear memoria anonima (solo modulos)\n"
        "  --no-modules     no dumpear imagenes de modulos\n"
        "  --minidump       ademas genera full.dmp (solo Windows)\n"
        "  --list           lista procesos que coinciden y sale\n"
        "  -h, --help       esta ayuda\n");
}

static std::string nowStamp() {
    std::time_t t = std::time(nullptr);
    std::tm tm{};
#if defined(_WIN32)
    localtime_s(&tm, &t);
#else
    localtime_r(&t, &tm);
#endif
    char buf[32];
    std::strftime(buf, sizeof(buf), "%Y%m%d-%H%M%S", &tm);
    return buf;
}

static std::string isoNow() {
    std::time_t t = std::time(nullptr);
    std::tm tm{};
#if defined(_WIN32)
    localtime_s(&tm, &t);
#else
    localtime_r(&t, &tm);
#endif
    char buf[64];
    std::strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%S", &tm);
    return buf;
}

int main(int argc, char** argv) {
    DumpOptions opt;
    opt.processName = "roblox";
    bool list = false;

    for (int i = 1; i < argc; i++) {
        std::string a = argv[i];
        auto next = [&](const char* what) -> std::string {
            if (i + 1 >= argc) {
                std::fprintf(stderr, "falta el valor de %s\n", what);
                std::exit(2);
            }
            return argv[++i];
        };
        if (a == "--pid") opt.pid = uint32_t(std::strtoul(next("--pid").c_str(), nullptr, 10));
        else if (a == "--name") opt.processName = next("--name");
        else if (a == "--out") opt.outDir = next("--out");
        else if (a == "--no-regions") opt.dumpRegions = false;
        else if (a == "--no-modules") opt.dumpModules = false;
        else if (a == "--minidump") opt.minidump = true;
        else if (a == "--list") list = true;
        else if (a == "-h" || a == "--help") { usage(); return 0; }
        else {
            std::fprintf(stderr, "argumento desconocido: %s\n", a.c_str());
            usage();
            return 2;
        }
    }

    if (list) {
        std::string out, err;
        if (!vvv::platformListProcesses(opt.processName, out, err)) {
            std::fprintf(stderr, "error: %s\n", err.c_str());
            return 1;
        }
        std::printf("PID  COMM  PATH\n%s", out.c_str());
        return 0;
    }

    if (opt.outDir == "memdump")
        opt.outDir = "memdump_" + std::to_string(opt.pid ? opt.pid : 0) + "_" + nowStamp();

    std::error_code ec;
    fs::create_directories(opt.outDir, ec);
    if (ec) {
        std::fprintf(stderr, "no se pudo crear %s: %s\n", opt.outDir.c_str(), ec.message().c_str());
        return 1;
    }

    DumpResult res;
    std::string err;
    std::fprintf(stderr, "[memdump] dumpeando... (esto puede tardar)\n");
    if (!vvv::platformDump(opt, res, err)) {
        std::fprintf(stderr, "error: %s\n", err.c_str());
        return 1;
    }

    // ------------------------------------------------------------------ index
    std::string idxPath = opt.outDir + "/" + res.indexFile;
    std::ofstream idx(idxPath, std::ios::trunc);
    idx << "{\n";
    idx << "  \"tool\": \"vvv-memdump\",\n";
    idx << "  \"version\": 1,\n";
    idx << "  \"pid\": " << opt.pid << ",\n";
    idx << "  \"created\": \"" << isoNow() << "\",\n";
    idx << "  \"process\": \"" << vvv::jsonEscape(opt.processName) << "\",\n";
    idx << "  \"arch\": \"" << (sizeof(void*) == 8 ? "x64" : "x86") << "\",\n";
    idx << "  \"files\": {\n";
    idx << "    \"modules\": \"" << res.modulesFile << "\",\n";
    idx << "    \"regions\": \"" << res.rawFile << "\",\n";
    if (!res.minidumpFile.empty()) idx << "    \"minidump\": \"" << vvv::jsonEscapePath(res.minidumpFile) << "\",\n";
    idx << "    \"bytesWritten\": " << res.bytesWritten << ",\n";
    idx << "    \"bytesSkipped\": " << res.bytesSkipped << "\n";
    idx << "  },\n";

    idx << "  \"modules\": [\n";
    for (size_t i = 0; i < res.modules.size(); i++) {
        const auto& m = res.modules[i];
        idx << "    {\"name\": \"" << vvv::jsonEscape(m.name) << "\", \"path\": \"" << vvv::jsonEscapePath(m.path)
            << "\", \"base\": " << m.base << ", \"size\": " << m.size << ", \"offset\": " << m.fileOffset
            << ", \"sha256\": \"" << m.sha256 << "\"}" << (i + 1 < res.modules.size() ? "," : "") << "\n";
    }
    idx << "  ],\n";

    idx << "  \"regions\": [\n";
    for (size_t i = 0; i < res.regions.size(); i++) {
        const auto& r = res.regions[i];
        idx << "    {\"start\": " << r.start << ", \"end\": " << r.end << ", \"size\": " << r.size
            << ", \"offset\": " << r.fileOffset << ", \"perm\": \"" << r.perm << "\", \"image\": "
            << (r.image ? "true" : "false") << ", \"dumped\": " << (r.dumped ? "true" : "false")
            << ", \"path\": \"" << vvv::jsonEscapePath(r.path) << "\"}" << (i + 1 < res.regions.size() ? "," : "")
            << "\n";
    }
    idx << "  ]\n";
    idx << "}\n";
    idx.close();

    std::printf("memdump listo\n");
    std::printf("  carpeta : %s\n", opt.outDir.c_str());
    std::printf("  modulos : %zu\n", res.modules.size());
    std::printf("  regiones: %zu\n", res.regions.size());
    std::printf("  bytes   : %llu escritos, %llu omitidos\n", (unsigned long long)res.bytesWritten,
                (unsigned long long)res.bytesSkipped);
    std::printf("  index   : %s\n", idxPath.c_str());
    if (!res.minidumpFile.empty()) std::printf("  minidump: %s\n", res.minidumpFile.c_str());
    return 0;
}
