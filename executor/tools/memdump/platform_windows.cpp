// vvv memdump — Windows backend.
//
//  * finds the target process (Roblox client by default)
//  * dumps every module image (file offset == RVA, so it rebuilds as a PE)
//  * dumps every other committed readable region
//  * optionally writes a full minidump for WinDbg/IDA
#include "common.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstring>
#include <fstream>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <tlhelp32.h>
#include <dbghelp.h>
#pragma comment(lib, "dbghelp.lib")
#endif

namespace vvv {

#ifdef _WIN32

static std::string w2n(const wchar_t* w) {
    if (!w || !*w) return std::string();
    int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr);
    if (n <= 1) return std::string();
    std::string out(size_t(n), '\0');
    WideCharToMultiByte(CP_UTF8, 0, w, -1, out.data(), n, nullptr, nullptr);
    out.resize(size_t(n - 1)); // quita el null final
    return out;
}

static std::string lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) { return char(std::tolower(c)); });
    return s;
}

static std::string winError(DWORD code) {
    LPSTR buf = nullptr;
    DWORD n = FormatMessageA(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM |
                                  FORMAT_MESSAGE_IGNORE_INSERTS,
                              nullptr, code, 0, reinterpret_cast<LPSTR>(&buf), 0, nullptr);
    std::string out = n ? std::string(buf, n) : ("error " + std::to_string(code));
    if (buf) LocalFree(buf);
    while (!out.empty() && (out.back() == '\n' || out.back() == '\r')) out.pop_back();
    return out;
}

static std::vector<uint32_t> findPids(const std::string& nameFilter) {
    std::vector<uint32_t> pids;
    std::string needle = lower(nameFilter);
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return pids;
    PROCESSENTRY32W pe{};
    pe.dwSize = sizeof(pe);
    if (Process32FirstW(snap, &pe)) {
        do {
            std::string exe = lower(w2n(pe.szExeFile));
            if (needle.empty() || exe.find(needle) != std::string::npos) pids.push_back(pe.th32ProcessID);
        } while (Process32NextW(snap, &pe));
    }
    CloseHandle(snap);
    return pids;
}

bool platformListProcesses(const std::string& nameFilter, std::string& out, std::string& err) {
    (void)err;
    out.clear();
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) { err = winError(GetLastError()); return false; }
    PROCESSENTRY32W pe{};
    pe.dwSize = sizeof(pe);
    if (Process32FirstW(snap, &pe)) {
        do {
            std::string exe = w2n(pe.szExeFile);
            if (!nameFilter.empty() && lower(exe).find(lower(nameFilter)) == std::string::npos) continue;
            char path[MAX_PATH] = {0};
            HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pe.th32ProcessID);
            if (h) {
                DWORD sz = MAX_PATH;
                QueryFullProcessImageNameW(h, 0, path, &sz);
                CloseHandle(h);
            }
            out += std::to_string(pe.th32ProcessID) + "  " + exe + "  " + w2n(path) + "\n";
        } while (Process32NextW(snap, &pe));
    }
    CloseHandle(snap);
    return true;
}

static bool readMem(HANDLE h, uint64_t addr, void* buf, size_t len) {
    SIZE_T got = 0;
    if (!ReadProcessMemory(h, reinterpret_cast<LPCVOID>(addr), buf, len, &got)) return false;
    return got == len;
}

bool platformDump(const DumpOptions& opt, DumpResult& res, std::string& err) {
    DWORD pid = opt.pid;
    if (!pid) {
        std::vector<uint32_t> pids = findPids(opt.processName);
        if (pids.empty()) { err = "no encontre el proceso '" + opt.processName + "'"; return false; }
        pid = pids.back();
        std::fprintf(stderr, "[memdump] proceso seleccionado: pid %lu\n", pid);
    }

    HANDLE h = OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ, FALSE, pid);
    if (!h) { err = "OpenProcess: " + winError(GetLastError()); return false; }

    std::ofstream raw(opt.outDir + "/" + res.rawFile, std::ios::binary | std::ios::trunc);
    std::ofstream mods(opt.outDir + "/" + res.modulesFile, std::ios::binary | std::ios::trunc);
    if (!raw || !mods) { err = "no se pudieron abrir los .bin de salida"; CloseHandle(h); return false; }

    // ---------------------------------------------------------------- modules
    if (opt.dumpModules) {
        HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32, pid);
        if (snap != INVALID_HANDLE_VALUE) {
            MODULEENTRY32W me{};
            me.dwSize = sizeof(me);
            if (Module32FirstW(snap, &me)) {
                do {
                    ModuleInfo mi;
                    mi.name = w2n(me.szModule);
                    mi.path = w2n(me.szExePath);
                    mi.base = reinterpret_cast<uint64_t>(me.modBaseAddr);
                    mi.size = me.modBaseSize;
                    mi.fileOffset = res.bytesWritten;
                    mods.seekp(0, std::ios::end);
                    uint64_t off = static_cast<uint64_t>(mods.tellp());

                    Sha256 hasher;
                    std::vector<uint8_t> chunk(1 << 20);
                    uint64_t addr = mi.base;
                    uint64_t remaining = mi.size;
                    mi.fileOffset = off;
                    while (remaining > 0) {
                        size_t want = size_t(std::min<uint64_t>(chunk.size(), remaining));
                        if (!readMem(h, addr, chunk.data(), want)) std::memset(chunk.data(), 0, want);
                        mods.write(reinterpret_cast<const char*>(chunk.data()), std::streamsize(want));
                        hasher.update(chunk.data(), want);
                        addr += want;
                        remaining -= want;
                    }
                    mi.sha256 = hasher.hex();
                    mi.dumped = true;
                    res.bytesWritten += mi.size;
                    res.modules.push_back(mi);
                } while (Module32NextW(snap, &me));
            }
            CloseHandle(snap);
        }
    }

    // ---------------------------------------------------------------- regions
    if (opt.dumpRegions) {
        SYSTEM_INFO si{};
        GetSystemInfo(&si);
        uint64_t maxAddr = uint64_t(si.lpMaximumApplicationAddress);
        uint64_t addr = 0;
        uint64_t fileOff = 0;
        std::vector<uint8_t> chunk(1 << 20);
        while (addr < maxAddr) {
            MEMORY_BASIC_INFORMATION mbi{};
            if (VirtualQueryEx(h, reinterpret_cast<LPCVOID>(addr), &mbi, sizeof(mbi)) == 0) break;
            uint64_t base = reinterpret_cast<uint64_t>(mbi.BaseAddress);
            uint64_t size = uint64_t(mbi.RegionSize);

            bool readable = (mbi.Protect & (PAGE_READONLY | PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READ |
                                             PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY)) != 0;
            bool image = false;
            for (const ModuleInfo& mi : res.modules)
                if (base >= mi.base && base < mi.base + mi.size) { image = true; break; }

            Region r;
            r.start = base;
            r.end = base + size;
            r.size = size;
            r.fileOffset = fileOff;
            r.readable = readable;
            r.writable = (mbi.Protect & (PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READWRITE |
                                         PAGE_EXECUTE_WRITECOPY)) != 0;
            r.executable = (mbi.Protect & (PAGE_EXECUTE | PAGE_EXECUTE_READ | PAGE_EXECUTE_READWRITE |
                                           PAGE_EXECUTE_WRITECOPY)) != 0;
            r.image = image;
            r.perm = std::string(r.readable ? "r" : "-") + (r.writable ? "w" : "-") + (r.executable ? "x" : "-");

            if (readable && !image) {
                uint64_t cur = base;
                uint64_t left = size;
                bool any = false;
                while (left > 0) {
                    size_t want = size_t(std::min<uint64_t>(chunk.size(), left));
                    if (!readMem(h, cur, chunk.data(), want)) std::memset(chunk.data(), 0, want);
                    raw.write(reinterpret_cast<const char*>(chunk.data()), std::streamsize(want));
                    cur += want;
                    left -= want;
                    any = true;
                }
                if (any) { r.dumped = true; fileOff += size; res.bytesWritten += size; }
            } else {
                res.bytesSkipped += size;
            }
            res.regions.push_back(r);

            if (size == 0) break;
            addr = base + size;
        }
    }
    raw.close();
    mods.close();

    // ---------------------------------------------------------------- minidump
    if (opt.minidump) {
        std::string mdPath = opt.outDir + "/full.dmp";
        HANDLE file = CreateFileA(mdPath.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (file != INVALID_HANDLE_VALUE) {
            MINIDUMP_EXCEPTION_INFORMATION mei{};
            mei.ThreadId = GetCurrentThreadId();
            mei.ClientPointers = FALSE;
            BOOL ok = MiniDumpWriteDump(h, pid, file, MiniDumpWithFullMemory | MiniDumpWithHandleData, &mei, nullptr, nullptr);
            if (ok) {
                res.minidumpFile = mdPath;
            } else {
                std::fprintf(stderr, "[memdump] MiniDumpWriteDump fallo: %s\n", winError(GetLastError()).c_str());
            }
            CloseHandle(file);
        }
    }

    CloseHandle(h);
    return true;
}

#else // !_WIN32

bool platformListProcesses(const std::string&, std::string&, std::string&) { return false; }
bool platformDump(const DumpOptions&, DumpResult&, std::string&) { return false; }

#endif

} // namespace vvv
