// vvv memdump — Linux backend.
//
// Reads /proc/<pid>/maps, then copies every readable region out of the
// process. Used to validate the dumper locally and to dump Linux targets.
#include "common.h"

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <dirent.h>
#include <fcntl.h>
#include <fstream>
#include <sstream>
#include <sys/syscall.h>
#include <sys/uio.h>
#include <unistd.h>

namespace vvv {

static std::string lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) { return char(std::tolower(c)); });
    return s;
}

static bool readFileText(const std::string& path, std::string& out) {
    std::ifstream f(path);
    if (!f) return false;
    std::ostringstream ss;
    ss << f.rdbuf();
    out = ss.str();
    return true;
}

// Reads memory out of another process. process_vm_readv is the fast path;
// /proc/<pid>/mem is the fallback (needs ptrace-ish permissions).
static size_t readProcessMemory(pid_t pid, uint64_t addr, void* buf, size_t len) {
    static bool haveVmReadv = true;
    if (haveVmReadv) {
        iovec local{buf, len};
        iovec remote{reinterpret_cast<void*>(addr), len};
        ssize_t n = syscall(SYS_process_vm_readv, pid, &local, 1UL, &remote, 1UL, 0UL);
        if (n >= 0) return size_t(n);
        if (errno != ENOSYS && errno != EPERM) return 0;
        if (errno == EPERM) haveVmReadv = false; // fall through to /proc/pid/mem
    }
    int fd = open(("/proc/" + std::to_string(pid) + "/mem").c_str(), O_RDONLY);
    if (fd < 0) return 0;
    ssize_t n = pread(fd, buf, len, off_t(addr));
    close(fd);
    return n > 0 ? size_t(n) : 0;
}

static std::vector<uint32_t> findPids(const std::string& nameFilter) {
    std::vector<uint32_t> pids;
    DIR* d = opendir("/proc");
    if (!d) return pids;
    struct dirent* e;
    std::string needle = lower(nameFilter);
    while ((e = readdir(d))) {
        if (e->d_name[0] < '0' || e->d_name[0] > '9') continue;
        uint32_t pid = uint32_t(std::strtoul(e->d_name, nullptr, 10));
        std::string comm;
        if (!readFileText("/proc/" + std::to_string(pid) + "/comm", comm)) continue;
        comm = lower(comm);
        if (needle.empty() || comm.find(needle) != std::string::npos) pids.push_back(pid);
    }
    closedir(d);
    std::sort(pids.begin(), pids.end());
    return pids;
}

bool platformListProcesses(const std::string& nameFilter, std::string& out, std::string& err) {
    (void)err;
    out.clear();
    for (uint32_t pid : findPids(nameFilter)) {
        std::string comm, cmdline;
        readFileText("/proc/" + std::to_string(pid) + "/comm", comm);
        readFileText("/proc/" + std::to_string(pid) + "/cmdline", cmdline);
        for (char& c : cmdline) if (c == '\0') c = ' ';
        std::string exe = cmdline.empty() ? comm : cmdline.substr(0, cmdline.find(' '));
        out += std::to_string(pid) + "  " + comm + "  " + exe + "\n";
    }
    return true;
}

bool platformDump(const DumpOptions& opt, DumpResult& res, std::string& err) {
    pid_t pid = pid_t(opt.pid);
    if (!pid) {
        std::vector<uint32_t> pids = findPids(opt.processName);
        if (pids.empty()) { err = "no encontre el proceso '" + opt.processName + "'"; return false; }
        pid = pid_t(pids.back());
        std::fprintf(stderr, "[memdump] proceso seleccionado: pid %d\n", pid);
    }

    std::string maps;
    if (!readFileText("/proc/" + std::to_string(pid) + "/maps", maps)) {
        err = "no pude leer /proc/" + std::to_string(pid) + "/maps (permisos?)";
        return false;
    }

    std::ofstream raw(opt.outDir + "/" + res.rawFile, std::ios::binary | std::ios::trunc);
    if (!raw) { err = "no se pudo abrir regions.bin"; return false; }

    std::istringstream in(maps);
    std::string line;
    uint64_t offset = 0;
    std::vector<char> buf;
    while (std::getline(in, line)) {
        // addr_start-addr_end perms offset dev inode [path]
        unsigned long long s = 0, e = 0;
        char perms[8] = {0};
        unsigned long long fileOff = 0;
        char dev[16] = {0};
        unsigned long inode = 0;
        int consumed = 0;
        if (std::sscanf(line.c_str(), "%llx-%llx %7s %llx %15s %lu %n", &s, &e, perms, &fileOff, dev, &inode,
                        &consumed) < 6)
            continue;
        std::string path = consumed > 0 ? line.substr(size_t(consumed)) : "";
        while (!path.empty() && (path.front() == ' ' || path.front() == '\t')) path.erase(path.begin());

        Region r;
        r.start = s;
        r.end = e;
        r.size = e - s;
        r.readable = perms[0] == 'r';
        r.writable = perms[1] == 'w';
        r.executable = perms[2] == 'x';
        r.perm = perms;
        r.path = path;
        r.fileOffset = offset;

        if (!r.readable || !opt.dumpRegions) {
            res.regions.push_back(r);
            continue;
        }

        buf.resize(1 << 20);
        uint64_t cur = r.start;
        uint64_t left = r.size;
        bool any = false;
        while (left > 0) {
            size_t want = size_t(std::min<uint64_t>(buf.size(), left));
            size_t got = readProcessMemory(pid, cur, buf.data(), want);
            if (got == 0) { res.bytesSkipped += want; break; }
            if (got < want) std::memset(buf.data() + got, 0, want - got);
            raw.write(buf.data(), std::streamsize(want));
            res.bytesWritten += want;
            cur += want;
            left -= want;
            any = true;
        }
        if (any) {
            r.dumped = true;
        } else {
            r.size = 0;
            r.end = r.start;
        }
        offset += r.size;
        res.regions.push_back(r);
    }
    raw.close();

    std::ofstream mods(opt.outDir + "/" + res.modulesFile, std::ios::binary | std::ios::trunc);
    (void)mods;
    return true;
}

} // namespace vvv
