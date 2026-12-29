# vvv executor — build local (Linux/macOS) del nucleo + panel.
#
#   make            -> build/vvv-executor
#   make run        -> lo levanta en http://127.0.0.1:8787
#   make assets     -> regenera build/assets_gen.cpp
#   make clean
#
# Luau: baja y compilalo con tools/fetch_luau.sh (queda en third_party/).

CXX      ?= g++
CXXFLAGS ?= -std=c++17 -O2 -Wall -Wextra -pthread
INCLUDES  = -Iinclude -Ithird_party/luau-0.640/VM/include -Ithird_party/luau-0.640/Compiler/include \
            -Ithird_party/luau-0.640/Ast/include
LUAU_DIR  = third_party/luau-0.640
LUAU_LIBS = $(LUAU_DIR)/build/libLuau.VM.a $(LUAU_DIR)/build/libLuau.Compiler.a $(LUAU_DIR)/build/libLuau.Ast.a

BUILD = build
SRC   = src/main.cpp src/core/engine.cpp src/core/http.cpp src/core/json.cpp src/core/panel.cpp \
        src/vm/luau_vm.cpp
GEN   = $(BUILD)/assets_gen.cpp

ifeq ($(wildcard $(LUAU_LIBS)),)
LUAU_LIBS_MSG = (falta Luau: corré tools/fetch_luau.sh)
endif

all: $(BUILD)/vvv-executor

$(GEN): assets/executor_api.lua assets/mock_roblox.lua assets/panel/index.html assets/panel/app.js \
        assets/panel/style.css tools/embed_assets.py
	@mkdir -p $(BUILD)
	python3 tools/embed_assets.py assets $(GEN)

$(BUILD)/vvv-executor: $(SRC) $(GEN) $(LUAU_LIBS)
	@mkdir -p $(BUILD)
	$(CXX) $(CXXFLAGS) $(INCLUDES) $(SRC) $(GEN) $(LUAU_LIBS) -o $@

TEST_SRC = tests/test_core.cpp
TEST_BIN = $(BUILD)/vvv-tests

$(TEST_BIN): $(TEST_SRC) $(GEN) $(LUAU_LIBS)
	@mkdir -p $(BUILD)
	$(CXX) $(CXXFLAGS) $(INCLUDES) $(TEST_SRC) src/core/engine.cpp src/core/http.cpp src/core/json.cpp \
		src/core/panel.cpp src/vm/luau_vm.cpp $(GEN) $(LUAU_LIBS) -o $@

test: $(TEST_BIN)
	$(TEST_BIN)

test-tools:
	python3 tests/test_tools.py

run: $(BUILD)/vvv-executor
	$(BUILD)/vvv-executor --port 8787

assets:
	python3 tools/embed_assets.py assets $(GEN)

clean:
	rm -rf $(BUILD)

.PHONY: all run test test-tools assets clean
