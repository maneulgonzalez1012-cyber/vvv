// vvv core — VM Luau (la misma VM que corre Roblox).
#include "vvv/vm.h"

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#include "lua.h"
#include "lualib.h"
#include "luacode.h"

#include "vvv/assets.h"

namespace vvv {

VmValue VmValue::makeNil() { return VmValue(); }
VmValue VmValue::makeBool(bool v) { VmValue x; x.kind = Kind::Bool; x.b = v; return x; }
VmValue VmValue::makeNumber(double v) { VmValue x; x.kind = Kind::Number; x.n = v; return x; }
VmValue VmValue::makeString(std::string v) { VmValue x; x.kind = Kind::String; x.s = std::move(v); return x; }

namespace {

const char* typeName(lua_State* L, int idx) {
    switch (lua_type(L, idx)) {
        case LUA_TNIL: return "nil";
        case LUA_TBOOLEAN: return "boolean";
        case LUA_TNUMBER: return "number";
        case LUA_TSTRING: return "string";
        case LUA_TTABLE: return "table";
        case LUA_TFUNCTION: return "function";
        case LUA_TUSERDATA: return "userdata";
        case LUA_TTHREAD: return "thread";
        default: return "unknown";
    }
}

} // namespace

class LuauVm final : public IVm {
public:
    explicit LuauVm(bool mockRoblox) {
        L_ = luaL_newstate();
        luaL_openlibs(L_);
        installPrint();
        if (mockRoblox) {
            std::string err;
            std::string ignored;
            if (!compile(assets::kMockRoblox, "=mock_roblox", ignored, err)) {
                fprintf(stderr, "[vvv] no se pudo cargar el mock de Roblox: %s\n", err.c_str());
            } else {
                VmResult res;
                run(ignored, "=mock_roblox", res);
            }
        }
        // API de executor (getgenv, setclipboard, hookfunction, ...)
        std::string bc, err;
        if (compile(assets::kExecutorApi, "=executor_api", bc, err)) {
            VmResult res;
            run(bc, "=executor_api", res);
            if (!res.ok) fprintf(stderr, "[vvv] executor_api: %s\n", res.error.c_str());
        } else {
            fprintf(stderr, "[vvv] executor_api no compila: %s\n", err.c_str());
        }
    }

    ~LuauVm() override {
        if (L_) {
            lua_close(L_);
            L_ = nullptr;
        }
    }

    const char* name() const override { return "luau"; }

    bool compile(const std::string& source, const std::string& chunkName, std::string& bytecode,
                 std::string& err) override {
        (void)chunkName;
        lua_CompileOptions opts{};
        opts.optimizationLevel = 1;
        opts.coverageLevel = 0;
        size_t outSize = 0;
        char* bc = luau_compile(source.c_str(), source.size(), &opts, &outSize);
        if (!bc) {
            err = "error de compilacion";
            return false;
        }
        bytecode.assign(bc, outSize);
        free(bc);
        return true;
    }

    bool run(const std::string& bytecode, const std::string& chunkName, VmResult& res) override {
        auto t0 = std::chrono::steady_clock::now();
        output_.clear();
        int base = lua_gettop(L_);

        // el handler va DEBAJO de la funcion: lua_pcall espera la funcion arriba
        // del todo y el handler en un indice absoluto.
        pushErrorHandler();
        int errFunc = lua_gettop(L_);

        int rc = luau_load(L_, chunkName.c_str(), bytecode.data(), bytecode.size(), 0);
        if (rc != 0) {
            res.error = lua_tostring(L_, -1) ? lua_tostring(L_, -1) : "no se pudo cargar el chunk";
            lua_settop(L_, base);
            return false;
        }

        rc = lua_pcall(L_, 0, LUA_MULTRET, errFunc);
        if (rc != 0) {
            const char* msg = lua_tostring(L_, -1);
            res.error = msg ? msg : "error desconocido";
            res.traceback = lastTraceback_;
            lua_settop(L_, base);
            res.output = output_;
            res.ok = false;
            res.ms = elapsedMs(t0);
            return false;
        }

        lua_settop(L_, base);
        res.ok = true;
        res.output = output_;
        res.ms = elapsedMs(t0);
        return true;
    }

    void setGlobal(const std::string& name, const VmValue& v) override {
        switch (v.kind) {
            case VmValue::Kind::Nil: lua_pushnil(L_); break;
            case VmValue::Kind::Bool: lua_pushboolean(L_, v.b); break;
            case VmValue::Kind::Number: lua_pushnumber(L_, v.n); break;
            case VmValue::Kind::String: lua_pushlstring(L_, v.s.data(), v.s.size()); break;
        }
        lua_setglobal(L_, name.c_str());
    }

    bool getGlobal(const std::string& name, VmValue& out) override {
        lua_getglobal(L_, name.c_str());
        bool present = !lua_isnil(L_, -1);
        switch (lua_type(L_, -1)) {
            case LUA_TBOOLEAN: out = VmValue::makeBool(lua_toboolean(L_, -1)); break;
            case LUA_TNUMBER: out = VmValue::makeNumber(lua_tonumber(L_, -1)); break;
            case LUA_TSTRING: {
                size_t n = 0;
                const char* s = lua_tolstring(L_, -1, &n);
                out = VmValue::makeString(std::string(s ? s : "", s ? n : 0));
                break;
            }
            default: out = VmValue::makeNil(); break;
        }
        lua_pop(L_, 1);
        return present;
    }

    void reset() override {
        lua_close(L_);
        L_ = luaL_newstate();
        luaL_openlibs(L_);
        installPrint();
        std::string bc, err;
        if (compile(assets::kMockRoblox, "=mock_roblox", bc, err)) {
            VmResult res;
            run(bc, "=mock_roblox", res);
        }
        if (compile(assets::kExecutorApi, "=executor_api", bc, err)) {
            VmResult res;
            run(bc, "=executor_api", res);
        }
    }

    bool call(const std::string& fnName, const std::vector<VmValue>& args, VmResult& res) override {
        int base = lua_gettop(L_);
        pushErrorHandler();
        int errFunc = lua_gettop(L_);
        lua_getglobal(L_, fnName.c_str());
        if (!lua_isfunction(L_, -1)) {
            lua_settop(L_, base);
            res.error = "no existe la funcion '" + fnName + "'";
            return false;
        }
        for (const VmValue& a : args) {
            switch (a.kind) {
                case VmValue::Kind::Nil: lua_pushnil(L_); break;
                case VmValue::Kind::Bool: lua_pushboolean(L_, a.b); break;
                case VmValue::Kind::Number: lua_pushnumber(L_, a.n); break;
                case VmValue::Kind::String: lua_pushlstring(L_, a.s.data(), a.s.size()); break;
            }
        }
        int rc = lua_pcall(L_, int(args.size()), 1, errFunc);
        bool ok = rc == 0;
        if (!ok) {
            const char* msg = lua_tostring(L_, -1);
            res.error = msg ? msg : "error desconocido";
            res.traceback = lastTraceback_;
        } else {
            res.ok = true;
        }
        lua_settop(L_, base);
        return ok;
    }

private:
    static double elapsedMs(std::chrono::steady_clock::time_point t0) {
        auto t1 = std::chrono::steady_clock::now();
        return std::chrono::duration<double, std::milli>(t1 - t0).count();
    }

    void pushErrorHandler() {
        lua_pushlightuserdata(L_, this);
        lua_pushcclosure(L_, &LuauVm::errorHandler, "vvv_err", 1);
    }

    void installPrint() {
        lua_pushlightuserdata(L_, this);
        lua_pushcclosure(L_, &LuauVm::printHandler, "vvv_print", 1);
        lua_setglobal(L_, "print");
    }

    static int printHandler(lua_State* L) {
        auto* self = static_cast<LuauVm*>(lua_tolightuserdata(L, lua_upvalueindex(1)));
        std::string line;
        int top = lua_gettop(L);
        for (int i = 1; i <= top; i++) {
            if (i > 1) line += "\t";
            if (lua_type(L, i) == LUA_TSTRING) {
                size_t n = 0;
                const char* s = lua_tolstring(L, i, &n);
                line.append(s ? s : "", s ? n : 0);
            } else if (lua_type(L, i) == LUA_TNUMBER) {
                char buf[40];
                snprintf(buf, sizeof(buf), "%.14g", lua_tonumber(L, i));
                line += buf;
            } else {
                line += typeName(L, i);
            }
        }
        if (self) {
            if (!self->output_.empty()) self->output_ += "\n";
            self->output_ += line;
        }
        fputs(line.c_str(), stdout);
        fputc('\n', stdout);
        return 0;
    }

    static int errorHandler(lua_State* L) {
        auto* self = static_cast<LuauVm*>(lua_tolightuserdata(L, lua_upvalueindex(1)));
        const char* msg = lua_tostring(L, -1);
        std::string text = msg ? msg : "error desconocido";
        if (self) {
            const char* tb = lua_debugtrace(L);
            self->lastTraceback_ = tb ? tb : "";
            self->lastTraceback_ = text + "\n" + self->lastTraceback_;
        }
        lua_pushstring(L, text.c_str());
        return 1;
    }

    lua_State* L_ = nullptr;
    std::string output_;
    std::string lastTraceback_;
};

std::unique_ptr<IVm> makeLuauVm(bool mockRoblox) {
    return std::unique_ptr<IVm>(new LuauVm(mockRoblox));
}

} // namespace vvv
