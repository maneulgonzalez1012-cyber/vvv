// vvv core — panel web (rutas).
#pragma once

#include "vvv/engine.h"
#include "vvv/http.h"

namespace vvv {

HttpResponse panelHandler(Engine& engine, const HttpRequest& req);

} // namespace vvv
