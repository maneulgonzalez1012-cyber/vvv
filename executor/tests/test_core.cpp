// vvv executor — tests del core (sin framework: asserts y contadores).
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#include "vvv/engine.h"
#include "vvv/http.h"
#include "vvv/json.h"
#include "vvv/panel.h"
#include "vvv/vm.h"

static int g_fail = 0;
static int g_pass = 0;

#define CHECK(cond, what)                                                            \
    do {                                                                             \
        if (cond) {                                                                  \
            g_pass++;                                                                \
        } else {                                                                     \
            g_fail++;                                                                \
            std::printf("  FAIL  %s  (%s:%d)\n", (what), __FILE__, __LINE__);        \
        }                                                                            \
    } while (0)

static bool contains(const std::string& hay, const std::string& needle) {
    return hay.find(needle) != std::string::npos;
}

static void testJson() {
    std::printf("[json]\n");
    vvv::Json j;
    std::string err;
    CHECK(vvv::Json::parse("{\"a\":1,\"b\":\"x\\ny\",\"c\":[1,2,{\"d\":true}],\"e\":null}", j, err), "parse");
    CHECK(j.at("a").asNumber() == 1, "num");
    CHECK(j.at("b").asString() == "x\ny", "escape");
    CHECK(j.at("c").items().size() == 3, "array");
    CHECK(j.at("c").items()[2].at("d").asBool(), "nested");
    CHECK(j.at("e").type() == vvv::Json::Type::Null, "null");

    vvv::Json o = vvv::Json::object();
    o.set("hola", vvv::Json::str("mundo\"1"));
    CHECK(contains(o.dump(), "\\\""), "quote al escribir");
    CHECK(o.dump().find("hola") != std::string::npos, "key");
}

static void testEngine() {
    std::printf("[engine]\n");
    auto vm = vvv::makeLuauVm(true);
    vvv::Engine engine(std::move(vm), "");

    vvv::VmResult r = engine.exec("print('hola')");
    CHECK(r.ok, "exec ok");
    CHECK(contains(r.output, "hola"), "captura stdout");

    r = engine.exec("error('boom')");
    CHECK(!r.ok, "error detectada");
    CHECK(contains(r.error, "boom"), "mensaje de error");

    r = engine.exec("getgenv().x = 42");
    CHECK(r.ok, "getgenv write");
    r = engine.exec("print(getgenv().x)");
    CHECK(contains(r.output, "42"), "getgenv persiste entre ejecuciones");

    r = engine.exec("local t = nil; print(t.campo)");
    CHECK(!r.ok, "error de runtime");
    CHECK(contains(r.error, "campo") || contains(r.error, "nil"), "detalle del error");

    CHECK(engine.logsSince(0).size() > 0, "logs acumulados");
    uint64_t last = engine.lastLogId();
    engine.log("info", "manual");
    CHECK(engine.logsSince(last).size() == 1, "logsSince incremental");
}

static void testStore() {
    std::printf("[store]\n");
    const char* path = "/tmp/vvv_test_store.db";
    std::remove(path);

    {
        auto vm = vvv::makeLuauVm(false);
        vvv::Engine engine(std::move(vm), path);
        vvv::ScriptEntry s;
        s.id = "abc";
        s.name = "prueba";
        s.source = "print('guardado')";
        s.gameId = "123";
        s.autoExec = true;
        engine.saveScript(s);
    }
    {
        auto vm = vvv::makeLuauVm(false);
        vvv::Engine engine(std::move(vm), path);
        auto all = engine.scripts();
        CHECK(all.size() == 1, "recargado del store");
        if (!all.empty()) {
            CHECK(all[0].name == "prueba", "nombre");
            CHECK(all[0].source == "print('guardado')", "fuente intacta");
            CHECK(all[0].autoExec, "autoExec");
        }
    }
    std::remove(path);
}

static void testPanel() {
    std::printf("[panel]\n");
    auto vm = vvv::makeLuauVm(true);
    vvv::Engine engine(std::move(vm), "");

    vvv::HttpRequest req;
    req.method = "GET";
    req.path = "/api/status";
    vvv::HttpResponse res = vvv::panelHandler(engine, req);
    CHECK(res.status == 200, "status 200");
    CHECK(contains(res.body, "\"vm\""), "json de status");

    req.method = "POST";
    req.path = "/api/exec";
    req.body = "{\"source\":\"print('api')\"}";
    res = vvv::panelHandler(engine, req);
    CHECK(contains(res.body, "api"), "ejecucion por API");

    req.path = "/api/save";
    req.body = "{\"id\":\"x1\",\"name\":\"n\",\"source\":\"print(1)\",\"gameId\":\"0\",\"autoExec\":false}";
    res = vvv::panelHandler(engine, req);
    CHECK(contains(res.body, "\"ok\":true"), "save por API");

    req.method = "GET";
    req.path = "/api/scripts";
    res = vvv::panelHandler(engine, req);
    CHECK(contains(res.body, "x1"), "listado de scripts");

    req.method = "GET";
    req.path = "/";
    res = vvv::panelHandler(engine, req);
    CHECK(res.status == 200 && contains(res.body, "<html"), "panel html");
}

static void testHttpServer() {
    std::printf("[http]\n");
    vvv::HttpServer server;
    std::string err;
    CHECK(server.start("127.0.0.1", 0,
                       [](const vvv::HttpRequest& req) {
                           vvv::HttpResponse r;
                           r.body = "path=" + req.path;
                           return r;
                       },
                       err),
          "arranque del server");
    CHECK(server.port() > 0, "puerto asignado");
    server.stop();
}

int main() {
    std::printf("=== vvv core tests ===\n");
    testJson();
    testEngine();
    testStore();
    testPanel();
    testHttpServer();
    std::printf("\n%d ok, %d fail\n", g_pass, g_fail);
    return g_fail == 0 ? 0 : 1;
}
