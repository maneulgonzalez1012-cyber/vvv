// vvv core — engine: ejecucion de scripts, logs y store.
#include "vvv/engine.h"

#include <algorithm>
#include <cstdlib>
#include <chrono>
#include <cstdio>
#include <ctime>
#include <fstream>
#include <sstream>

namespace vvv {

namespace {

const char* kB64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

std::string b64encode(const std::string& in) {
    std::string out;
    out.reserve((in.size() + 2) / 3 * 4);
    size_t i = 0;
    while (i + 2 < in.size()) {
        uint32_t v = (uint32_t(uint8_t(in[i])) << 16) | (uint32_t(uint8_t(in[i + 1])) << 8) | uint8_t(in[i + 2]);
        out.push_back(kB64[(v >> 18) & 63]);
        out.push_back(kB64[(v >> 12) & 63]);
        out.push_back(kB64[(v >> 6) & 63]);
        out.push_back(kB64[v & 63]);
        i += 3;
    }
    if (i < in.size()) {
        uint32_t v = uint32_t(uint8_t(in[i])) << 16;
        bool two = (i + 1 < in.size());
        if (two) v |= uint32_t(uint8_t(in[i + 1])) << 8;
        out.push_back(kB64[(v >> 18) & 63]);
        out.push_back(kB64[(v >> 12) & 63]);
        out.push_back(two ? kB64[(v >> 6) & 63] : '=');
        out.push_back('=');
    }
    return out;
}

std::string b64decode(const std::string& in) {
    int table[256];
    for (int& v : table) v = -1;
    for (int i = 0; i < 64; i++) table[uint8_t(kB64[i])] = i;
    std::string out;
    uint32_t buf = 0;
    int bits = 0;
    for (char c : in) {
        if (c == '=' || c == '\n' || c == '\r') continue;
        int v = table[uint8_t(c)];
        if (v < 0) continue;
        buf = (buf << 6) | uint32_t(v);
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            out.push_back(char((buf >> bits) & 0xff));
        }
    }
    return out;
}

} // namespace

std::string nowStamp() {
    using namespace std::chrono;
    auto now = system_clock::now();
    auto t = system_clock::to_time_t(now);
    auto ms = duration_cast<milliseconds>(now.time_since_epoch()) % 1000;
    std::tm tm{};
#ifdef _WIN32
    localtime_s(&tm, &t);
#else
    localtime_r(&t, &tm);
#endif
    char buf[32];
    std::strftime(buf, sizeof(buf), "%H:%M:%S", &tm);
    char out[48];
    snprintf(out, sizeof(out), "%s.%03d", buf, int(ms.count()));
    return out;
}

Engine::Engine(std::unique_ptr<IVm> vm, std::string storePath)
    : vm_(std::move(vm)), storePath_(std::move(storePath)) {
    if (!storePath_.empty()) loadStore();
}

Engine::~Engine() = default;

VmResult Engine::exec(const std::string& source, const std::string& chunkName) {
    VmResult res;
    if (!vm_) {
        res.error = "no hay VM";
        return res;
    }
    std::string bytecode, err;
    if (!vm_->compile(source, chunkName, bytecode, err)) {
        res.error = err;
        log("error", "error de compilacion: " + err);
        return res;
    }
    vm_->run(bytecode, chunkName, res);
    if (!res.output.empty()) {
        std::istringstream is(res.output);
        std::string line;
        while (std::getline(is, line)) log("out", line);
    }
    if (!res.ok) {
        std::string msg = res.error;
        // el traceback ya arranca con el mensaje: no lo repitamos
        if (!res.traceback.empty() && res.traceback.find(res.error) == std::string::npos)
            msg += "\n" + res.traceback;
        else if (!res.traceback.empty())
            msg = res.traceback;
        log("error", msg);
    } else {
        log("info", "ejecutado en " + std::to_string(int(res.ms)) + "ms");
    }
    return res;
}

void Engine::reset() {
    if (vm_) vm_->reset();
    log("info", "VM reseteada");
}

std::vector<LogEntry> Engine::logsSince(uint64_t sinceId) const {
    std::lock_guard<std::mutex> lock(mu_);
    std::vector<LogEntry> out;
    for (const LogEntry& e : logs_)
        if (e.id > sinceId) out.push_back(e);
    return out;
}

uint64_t Engine::lastLogId() const {
    std::lock_guard<std::mutex> lock(mu_);
    return logId_;
}

void Engine::log(const std::string& level, const std::string& text) {
    std::lock_guard<std::mutex> lock(mu_);
    LogEntry e;
    e.id = ++logId_;
    e.ts = nowStamp();
    e.level = level;
    e.text = text;
    logs_.push_back(e);
    if (logs_.size() > 5000) logs_.erase(logs_.begin(), logs_.begin() + 1000);
}

std::vector<ScriptEntry> Engine::scripts() const {
    std::lock_guard<std::mutex> lock(mu_);
    return scripts_;
}

bool Engine::saveScript(const ScriptEntry& entry) {
    {
        std::lock_guard<std::mutex> lock(mu_);
        bool found = false;
        for (ScriptEntry& s : scripts_) {
            if (s.id == entry.id && !entry.id.empty()) {
                s = entry;
                found = true;
                break;
            }
        }
        if (!found) scripts_.push_back(entry);
        saveStoreLocked();
    }
    log("info", "script guardado: " + entry.name);
    return true;
}

bool Engine::deleteScript(const std::string& id) {
    {
        std::lock_guard<std::mutex> lock(mu_);
        scripts_.erase(std::remove_if(scripts_.begin(), scripts_.end(),
                                      [&](const ScriptEntry& s) { return s.id == id; }),
                       scripts_.end());
        saveStoreLocked();
    }
    log("info", "script borrado: " + id);
    return true;
}

int Engine::runAutoExec(const std::string& gameId) {
    int count = 0;
    for (const ScriptEntry& s : scripts()) {
        if (!s.autoExec) continue;
        if (!s.gameId.empty() && s.gameId != "0" && s.gameId != gameId) continue;
        VmResult r = exec(s.source, "=" + s.name);
        if (r.ok) count++;
    }
    return count;
}

void Engine::loadStore() {
    std::ifstream in(storePath_);
    if (!in) return;
    std::lock_guard<std::mutex> lock(mu_);
    std::string line;
    while (std::getline(in, line)) {
        if (line.empty() || line[0] == '#') continue;
        // id|name|gameId|autoExec|b64(source)
        std::vector<std::string> parts;
        std::string cur;
        for (char c : line) {
            if (c == '|') {
                parts.push_back(cur);
                cur.clear();
            } else {
                cur.push_back(c);
            }
        }
        parts.push_back(cur);
        if (parts.size() < 5) continue;
        ScriptEntry e;
        e.id = parts[0];
        e.name = parts[1];
        e.gameId = parts[2];
        e.autoExec = parts[3] == "1";
        e.source = b64decode(parts[4]);
        scripts_.push_back(e);
    }
}

void Engine::saveStoreLocked() {
    if (storePath_.empty()) return;
    std::ofstream out(storePath_, std::ios::trunc);
    if (!out) return;
    out << "# vvv scripts v1\n";
    for (const ScriptEntry& s : scripts_) {
        out << s.id << "|" << s.name << "|" << s.gameId << "|" << (s.autoExec ? "1" : "0") << "|"
            << b64encode(s.source) << "\n";
    }
}

} // namespace vvv
