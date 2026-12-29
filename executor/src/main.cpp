// vvv executor — binario principal del panel/nucleo.
//
//   vvv-executor --port 8787 [--host 127.0.0.1] [--no-mock] [--store scripts.db]
//
// Levanta el panel web en http://host:port y ejecuta scripts en una VM Luau
// (mock de Roblox incluido). Es el nucleo que despues usara el runtime real
// dentro del cliente de Roblox.
#include <atomic>
#include <csignal>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <string>
#include <thread>

#include "vvv/assets.h"
#include "vvv/engine.h"
#include "vvv/http.h"
#include "vvv/panel.h"
#include "vvv/vm.h"

namespace {

std::atomic<bool> g_stop{false};

void onSignal(int) { g_stop.store(true); }

void usage() {
    std::printf(
        "vvv executor\n"
        "\n"
        "uso:\n"
        "  vvv-executor [opciones]\n"
        "\n"
        "opciones:\n"
        "  --port N        puerto del panel (default 8787)\n"
        "  --host ADDR     direccion (default 127.0.0.1)\n"
        "  --no-mock       no cargar el mock de Roblox\n"
        "  --store RUTA    archivo de scripts (default scripts.db)\n"
        "  -h, --help      ayuda\n");
}

} // namespace

int main(int argc, char** argv) {
    int port = 8787;
    std::string host = "127.0.0.1";
    bool mock = true;
    std::string store = "scripts.db";

    for (int i = 1; i < argc; i++) {
        std::string a = argv[i];
        auto next = [&](const char* what) -> std::string {
            if (i + 1 >= argc) {
                std::fprintf(stderr, "falta el valor de %s\n", what);
                std::exit(2);
            }
            return argv[++i];
        };
        if (a == "--port") port = std::atoi(next("--port").c_str());
        else if (a == "--host") host = next("--host");
        else if (a == "--no-mock") mock = false;
        else if (a == "--store") store = next("--store");
        else if (a == "-h" || a == "--help") { usage(); return 0; }
        else {
            std::fprintf(stderr, "argumento desconocido: %s\n", a.c_str());
            usage();
            return 2;
        }
    }

    std::signal(SIGINT, onSignal);
#ifdef SIGTERM
    std::signal(SIGTERM, onSignal);
#endif

    auto vm = vvv::makeLuauVm(mock);
    vvv::Engine engine(std::move(vm), store);
    engine.log("info", "core vvv arrancado (vm: luau, mock roblox: " + std::string(mock ? "si" : "no") + ")");

    vvv::HttpServer server;
    std::string err;
    if (!server.start(host, port, [&engine](const vvv::HttpRequest& req) { return vvv::panelHandler(engine, req); },
                     err)) {
        std::fprintf(stderr, "no se pudo arrancar el panel: %s\n", err.c_str());
        return 1;
    }

    std::printf("vvv executor — panel en http://%s:%d\n", host.c_str(), server.port());
    std::printf("store: %s   (ctrl+c para salir)\n", store.c_str());

    while (!g_stop.load()) {
        std::this_thread::sleep_for(std::chrono::milliseconds(200));
    }

    std::printf("\nsaliendo...\n");
    server.stop();
    return 0;
}
