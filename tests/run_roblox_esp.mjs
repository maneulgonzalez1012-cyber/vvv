import { readFile } from "node:fs/promises";
import { LuauState } from "luau-web";

const source = await readFile(new URL("../examples/roblox_esp.lua", import.meta.url), "utf8");
const loader = await readFile(new URL("../examples/roblox_esp_loader.lua", import.meta.url), "utf8");
const harness = await readFile(new URL("./roblox_esp.test.lua", import.meta.url), "utf8");
const coreMarker = "-- RUN_ESP_HERE";
const loaderMarker = "-- RUN_LOADER_HERE";
if (harness.split(coreMarker).length !== 2 || harness.split(loaderMarker).length !== 2) {
    throw new Error("Missing ESP test marker");
}
const combined = harness
    .replace(coreMarker, `local function runESP()\n${source}\nend`)
    .replace(loaderMarker, `local function runLoader()\n${loader}\nend`);

const state = await LuauState.createAsync();
try {
    const run = state.loadstring(combined, "roblox_esp.test.lua", true);
    await run();
    console.log("Roblox ESP + Rayfield Gen 2: 41 Luau mock checks passed");
} finally {
    state.destroy();
}
