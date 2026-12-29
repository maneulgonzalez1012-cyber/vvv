// vvv core — interfaz de maquina virtual.
//
// El runtime real del executor no usa esta clase: el codigo del usuario
// corre dentro de la VM Luau del cliente de Roblox. Esta interfaz existe
// para que el nucleo (engine, panel, store) sea igual en los dos casos y se
// pueda testear en local sin Roblox.
#pragma once

#include <memory>
#include <string>
#include <vector>

namespace vvv {

struct VmValue {
    enum class Kind { Nil, Bool, Number, String };
    Kind kind = Kind::Nil;
    bool b = false;
    double n = 0;
    std::string s;

    static VmValue makeNil();
    static VmValue makeBool(bool v);
    static VmValue makeNumber(double v);
    static VmValue makeString(std::string v);
};

struct VmResult {
    bool ok = false;
    std::string error;     // mensaje del error
    std::string traceback; // stack
    std::string output;    // stdout capturado durante la ejecucion
    double ms = 0;
};

class IVm {
public:
    virtual ~IVm() = default;

    virtual const char* name() const = 0;

    // Compila fuente Luau a bytecode. Devuelve false y llena err.
    virtual bool compile(const std::string& source, const std::string& chunkName, std::string& bytecode,
                         std::string& err) = 0;

    // Ejecuta bytecode ya compilado en el estado global.
    virtual bool run(const std::string& bytecode, const std::string& chunkName, VmResult& res) = 0;

    virtual void setGlobal(const std::string& name, const VmValue& v) = 0;
    virtual bool getGlobal(const std::string& name, VmValue& out) = 0;

    // Limpia el estado (getgenv, globales, etc).
    virtual void reset() = 0;

    // Ejecuta una funcion ya cargada (usado por el panel: "call").
    virtual bool call(const std::string& fnName, const std::vector<VmValue>& args, VmResult& res) = 0;
};

// Luau real (la misma VM que usa Roblox), con mock opcional de la API de Roblox
// para poder correr scripts sin el juego.
std::unique_ptr<IVm> makeLuauVm(bool mockRoblox);

} // namespace vvv
