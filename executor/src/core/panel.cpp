// vvv core — rutas del panel (HTML + API JSON).
#include <chrono>
#include <cstdlib>
#include <string>

#include "vvv/assets.h"
#include "vvv/engine.h"
#include "vvv/http.h"
#include "vvv/json.h"
#include "vvv/panel.h"

namespace vvv {

namespace {

std::string g_startTime = "0";

double uptimeSeconds() {
    static const std::chrono::steady_clock::time_point t0 = std::chrono::steady_clock::now();
    return std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
}

std::string scriptToJson(const ScriptEntry& s) {
    Json j = Json::object();
    j.set("id", Json::str(s.id));
    j.set("name", Json::str(s.name));
    j.set("source", Json::str(s.source));
    j.set("gameId", Json::str(s.gameId));
    j.set("autoExec", Json::boolean(s.autoExec));
    return j.dump();
}

} // namespace

HttpResponse panelHandler(Engine& engine, const HttpRequest& req) {
    const std::string& p = req.path;

    // ------------------------------------------------------------- estaticos
    if (req.method == "GET") {
        if (p == "/" || p == "/index.html")
            return HttpResponse::text(assets::kPanelIndex, "text/html; charset=utf-8");
        if (p == "/app.js")
            return HttpResponse::text(assets::kPanelApp, "application/javascript; charset=utf-8");
        if (p == "/style.css")
            return HttpResponse::text(assets::kPanelStyle, "text/css; charset=utf-8");
    }

    // ------------------------------------------------------------- API
    if (p == "/api/status") {
        Json j = Json::object();
        j.set("vm", Json::str(engine.vm() ? engine.vm()->name() : "none"));
        j.set("uptime", Json::num(uptimeSeconds()));
        j.set("placeId", Json::num(0));
        j.set("scripts", Json::num(double(engine.scripts().size())));
        return HttpResponse::json(j.dump());
    }

    if (p == "/api/logs") {
        uint64_t since = 0;
        std::string s = req.param("since");
        if (!s.empty()) since = std::strtoull(s.c_str(), nullptr, 10);
        Json j = Json::object();
        j.set("id", Json::num(double(engine.lastLogId())));
        Json arr = Json::array();
        for (const LogEntry& e : engine.logsSince(since)) {
            Json le = Json::object();
            le.set("id", Json::num(double(e.id)));
            le.set("ts", Json::str(e.ts));
            le.set("level", Json::str(e.level));
            le.set("text", Json::str(e.text));
            arr.push(le);
        }
        j.set("entries", arr);
        return HttpResponse::json(j.dump());
    }

    if (p == "/api/scripts") {
        std::string body = "{\"scripts\":[";
        bool first = true;
        for (const ScriptEntry& s : engine.scripts()) {
            if (!first) body += ",";
            first = false;
            body += scriptToJson(s);
        }
        body += "]}";
        return HttpResponse::json(body);
    }

    if (req.method == "POST") {
        Json body;
        std::string err;
        if (!Json::parse(req.body, body, err)) {
            Json j = Json::object();
            j.set("error", Json::str("json invalido: " + err));
            return HttpResponse::json(j.dump());
        }

        if (p == "/api/exec") {
            std::string src = body.at("source").asString();
            VmResult r = engine.exec(src, "=console");
            Json j = Json::object();
            j.set("ok", Json::boolean(r.ok));
            j.set("error", Json::str(r.error));
            j.set("traceback", Json::str(r.traceback));
            j.set("output", Json::str(r.output));
            j.set("ms", Json::num(r.ms));
            return HttpResponse::json(j.dump());
        }

        if (p == "/api/reset") {
            engine.reset();
            Json j = Json::object();
            j.set("ok", Json::boolean(true));
            return HttpResponse::json(j.dump());
        }

        if (p == "/api/save") {
            ScriptEntry s;
            s.id = body.at("id").asString();
            s.name = body.at("name").asString("script");
            s.source = body.at("source").asString();
            s.gameId = body.at("gameId").asString("0");
            s.autoExec = body.at("autoExec").asBool(false);
            if (s.id.empty()) {
                s.id = "s" + std::to_string(engine.lastLogId()) + "-" + std::to_string(engine.scripts().size());
            }
            engine.saveScript(s);
            Json j = Json::object();
            j.set("ok", Json::boolean(true));
            j.set("id", Json::str(s.id));
            return HttpResponse::json(j.dump());
        }

        if (p == "/api/delete") {
            engine.deleteScript(body.at("id").asString());
            Json j = Json::object();
            j.set("ok", Json::boolean(true));
            return HttpResponse::json(j.dump());
        }
    }

    return HttpResponse::notFound();
}

} // namespace vvv
