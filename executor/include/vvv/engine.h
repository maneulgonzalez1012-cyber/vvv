// vvv core — engine: ejecuta scripts, guarda logs y scripts, y expone la API
// de executor (getgenv, setclipboard, hookfunction, ...).
#pragma once

#include <cstdint>
#include <mutex>
#include <string>
#include <vector>

#include "vvv/vm.h"

namespace vvv {

struct LogEntry {
    uint64_t id = 0;
    std::string ts;    // HH:MM:SS.mmm
    std::string level; // info | warn | error | out
    std::string text;
};

struct ScriptEntry {
    std::string id;
    std::string name;
    std::string source;
    std::string gameId; // "0" = todos los juegos
    bool autoExec = false;
};

class Engine {
public:
    explicit Engine(std::unique_ptr<IVm> vm, std::string storePath = "");
    ~Engine();

    // Compila y ejecuta. La salida de print() queda en res.output.
    VmResult exec(const std::string& source, const std::string& chunkName = "=console");

    // Limpia el estado del VM (getgenv y globales).
    void reset();

    // --- logs
    std::vector<LogEntry> logsSince(uint64_t sinceId) const;
    uint64_t lastLogId() const;
    void log(const std::string& level, const std::string& text);

    // --- store de scripts (JSON en disco)
    std::vector<ScriptEntry> scripts() const;
    bool saveScript(const ScriptEntry& entry);
    bool deleteScript(const std::string& id);

    // Ejecuta los scripts con autoExec para el juego dado.
    int runAutoExec(const std::string& gameId);

    IVm* vm() { return vm_.get(); }
    const std::string& storePath() const { return storePath_; }

private:
    void loadStore();
    void saveStoreLocked();

    std::unique_ptr<IVm> vm_;
    mutable std::mutex mu_;
    std::vector<LogEntry> logs_;
    uint64_t logId_ = 0;
    std::vector<ScriptEntry> scripts_;
    std::string storePath_;
};

// Timestamp HH:MM:SS.mmm
std::string nowStamp();

} // namespace vvv
