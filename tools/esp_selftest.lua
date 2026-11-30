--[[
	esp_selftest.lua — banco de pruebas del motor ESP.

	No hay runtime de Luau en CI, así que el motor se ejercita contra un
	mock de Roblox (tools/esp_mock.lua): Players, Workspace, RunService,
	Instance, Drawing, Vector3, CFrame, Enum, UDim2.

	Corre en cualquier Lua 5.4+ (o Luau):

		lua tools/esp_selftest.lua roblox/esp_hitbox.lua

	Salida: una línea por check y un resumen. Sale con código 1 si algo
	falla.
]]

--[[
	El mock puede estar al lado de este archivo o en tools/. Se prueban
	las dos rutas porque el test se puede correr desde la raíz del repo
	o desde tools/.
]]
local candidates = {
	"tools/esp_mock.lua",
	"esp_mock.lua",
	"./tools/esp_mock.lua",
	"./esp_mock.lua",
}

local Mock = nil
local lastError = nil
for _, candidate in ipairs(candidates) do
	local ok, result = pcall(dofile, candidate)
	if ok then
		Mock = result
		break
	end
	lastError = result
end

if not Mock then
	error("no se encontró esp_mock.lua: " .. tostring(lastError), 0)
end

local ctx = Mock.install()

local ARTIFACT = (ARTIFACT_PATH or "roblox/esp_hitbox.lua")

local Players = ctx.Players
local Workspace = ctx.Workspace
local camera = ctx.camera
local RenderStepped = ctx.RunService.RenderStepped
local countVisible = ctx.countVisible
local Vector3 = ctx.Vector3
local CFrame = ctx.CFrame

local localPlayer = ctx.localPlayer
local enemy = ctx.enemy
local mate = ctx.mate
local localChar = ctx.localChar
local enemyChar = ctx.enemyChar
local mateChar = ctx.mateChar
local localRoot = ctx.localRoot
local enemyRoot = ctx.enemyRoot
local enemyHead = ctx.enemyHead
local enemyTorso = ctx.enemyTorso

----------------------------------------------------------------------
-- checks
----------------------------------------------------------------------

local failures = 0
local function check(label, condition, detail)
	if condition then
		print("ok   - " .. label)
	else
		failures = failures + 1
		print("FAIL - " .. label .. (detail and ("  [" .. tostring(detail) .. "]") or ""))
	end
end

local chunk = assert(loadfile(ARTIFACT))
local ESP = chunk()

check("el artefacto devuelve la tabla ESP", type(ESP) == "table")
check("config viva accesible", ESP:Get("esp.enabled") == true)
check("defaults de hitbox", ESP:Get("hitbox.scope") == "Enemies" and ESP:Get("hitbox.scale") == 4)

-- ESP dibuja caja, texto y vida (dos jugadores visibles: enemigo y compañero)
RenderStepped:Fire()
check("dibuja una caja por objetivo", countVisible("Line") == 8, countVisible("Line"))
check("dibuja nombre y distancia", countVisible("Text") == 4, countVisible("Text"))
check("dibuja la barra de vida", countVisible("Square") == 4, countVisible("Square"))

-- teamCheck
ESP:Set("esp.teamCheck", true)
RenderStepped:Fire()
check("teamCheck deja solo al enemigo", countVisible("Line") == 4, countVisible("Line"))
check("teamCheck apaga el texto del compañero", countVisible("Text") == 2, countVisible("Text"))

-- maxDistance
ESP:Set("esp.teamCheck", false)
ESP:Set("esp.maxDistance", 5)
RenderStepped:Fire()
check("maxDistance descarta lejanos", countVisible("Line") == 0, countVisible("Line"))
ESP:Set("esp.maxDistance", 400)

-- tracer
ESP:Set("esp.showTracer", true)
RenderStepped:Fire()
check("el tracer agrega una línea por objetivo", countVisible("Line") == 10, countVisible("Line"))
ESP:Set("esp.showTracer", false)

-- estilo de caja "Corners": 8 líneas por objetivo en vez de 4
ESP:Set("esp.boxStyle", "Corners")
RenderStepped:Fire()
check("el estilo Corners dibuja 8 líneas por objetivo", countVisible("Line") == 16,
	countVisible("Line"))
ESP:Set("esp.boxStyle", "Full")

-- hitbox scope Enemies
ESP:Set("hitbox.enabled", true)
ESP:Set("hitbox.scope", "Enemies")
ESP:Set("hitbox.scale", 4)
RenderStepped:Fire()
check("hitbox escala el root enemigo", enemyRoot.Size.X == 8 and enemyRoot.Size.Y == 8,
	enemyRoot.Size.X)
check("hitbox no toca el personaje local", localRoot.Size.X == 2, localRoot.Size.X)

-- hitbox scope Local
ESP:Set("hitbox.scope", "Local")
RenderStepped:Fire()
check("hitbox escala el root local", localRoot.Size.X == 8, localRoot.Size.X)

-- restaurar
ESP:RestoreHitbox()
check("RestoreHitbox devuelve los tamaños", localRoot.Size.X == 2 and enemyRoot.Size.X == 2,
	localRoot.Size.X .. "/" .. enemyRoot.Size.X)

-- partMode Body + hideBody
ESP:Set("hitbox.scope", "Enemies")
ESP:Set("hitbox.partMode", "Body")
ESP:Set("hitbox.hideBody", true)
RenderStepped:Fire()
check("partMode Body escala la cabeza", enemyHead.Size.Y == 4, enemyHead.Size.Y)
check("partMode Body oculta la cabeza", enemyHead.Transparency == 1, enemyHead.Transparency)
ESP:RestoreHitbox()
check("restore devuelve la cabeza", enemyHead.Size.Y == 1 and enemyHead.Transparency == 0,
	enemyHead.Size.Y)

-- hitbox de cámara
ESP:Set("hitbox.cameraHitbox", true)
RenderStepped:Fire()
local cameraHitbox = Workspace:FindFirstChild("VVV_CameraHitbox")
check("hitbox de cámara creado", cameraHitbox ~= nil)
check("la hitbox de cámara no colisiona", cameraHitbox ~= nil and cameraHitbox.CanCollide == false)

-- el motor no trae GUI: la interfaz es Rayfield Gen2
check("el motor no trae GUI propia", ESP.GetPanel == nil)

-- esqueleto
ESP:Set("esp.bones", true)
RenderStepped:Fire()
check("el esqueleto dibuja los huesos", countVisible("Line") == 10, countVisible("Line"))
ESP:Set("esp.bones", false)
RenderStepped:Fire()

-- chams
ESP:Set("esp.chams", true)
RenderStepped:Fire()
local highlights = {}
for _, child in ipairs(localPlayer.PlayerGui.Children) do
	if child.__class == "Highlight" then
		table.insert(highlights, child)
	end
end
check("los chams crean un Highlight", #highlights > 0, #highlights)

local highlight = nil
for _, entry in ipairs(highlights) do
	if entry.Adornee == enemyChar then
		highlight = entry
	end
end
check("el Highlight apunta al personaje", highlight ~= nil)
check("el Highlight se ve a través de las paredes",
	highlight ~= nil and highlight.DepthMode == Enum.HighlightDepthMode.AlwaysOnTop)
ESP:Set("esp.chams", false)
RenderStepped:Fire()

-- indicador fuera de pantalla
ESP:Set("esp.offscreen", true)
local mateRootPart = mateChar:FindFirstChild("HumanoidRootPart")
local mateHeadPart = mateChar:FindFirstChild("Head")
local mateTorsoPart = mateChar:FindFirstChild("Torso")
mateRootPart.CFrame = CFrame.new(200, 0, 0)
mateHeadPart.CFrame = CFrame.new(200, 3, 0)
mateTorsoPart.CFrame = CFrame.new(200, 1.5, 0)
RenderStepped:Fire()
check("el indicador fuera de pantalla dibuja la flecha", countVisible("Line") == 7, countVisible("Line"))
mateRootPart.CFrame = CFrame.new(-6, 0, 0)
mateHeadPart.CFrame = CFrame.new(-6, 3, 0)
mateTorsoPart.CFrame = CFrame.new(-6, 1.5, 0)
ESP:Set("esp.offscreen", false)
RenderStepped:Fire()

-- ESP de objetos sueltos
local tool = Instance.new("Tool")
tool.Name = "AK47"
local handle = Instance.new("BasePart")
handle.Name = "Handle"
handle.Size = Vector3.new(1, 1, 1)
handle.CFrame = CFrame.new(6, 2, 0)
handle.Parent = tool
tool.Parent = Workspace
ESP:Set("esp.items", true)
RenderStepped:Fire()
check("el ESP de objetos marca los tools sueltos", countVisible("Square") == 6, countVisible("Square"))
ESP:Set("esp.items", false)
RenderStepped:Fire()

-- configuración
ESP:Set("esp.boxStyle", "Corners")
check("boxStyle acepta Corners", ESP:Get("esp.boxStyle") == "Corners")
ESP:Set("esp.maxDistance", 99999)
check("la validación clampa maxDistance", ESP:Get("esp.maxDistance") == 5000,
	ESP:Get("esp.maxDistance"))

ESP:ResetConfig()
check("ResetConfig vuelve a los defaults",
	ESP:Get("esp.boxStyle") == "Full" and ESP:Get("esp.maxDistance") == 400)

-- hitbox de mira
ESP:Set("hitbox.enabled", true)
ESP:Set("hitbox.lookHitbox", true)
RenderStepped:Fire()
check("la hitbox de mira se crea", Workspace:FindFirstChild("VVV_LookHitbox") ~= nil)
ESP:Set("hitbox.lookHitbox", false)
RenderStepped:Fire()

-- modo Custom: solo los grupos marcados, con boosts
ESP:Set("hitbox.enabled", true)
ESP:Set("hitbox.scope", "Enemies")
ESP:Set("hitbox.partMode", "Custom")
ESP:Set("hitbox.useRoot", true)
ESP:Set("hitbox.useHead", true)
ESP:Set("hitbox.useTorso", false)
ESP:Set("hitbox.useLimb", false)
ESP:Set("hitbox.scale", 2)
ESP:Set("hitbox.headBoost", 3)
RenderStepped:Fire()
check("el modo Custom escala solo los grupos marcados",
	enemyHead.Size.Y == 6 and enemyTorso.Size.Y == 2 and enemyRoot.Size.X == 4,
	tostring(enemyHead.Size.Y) .. "/" .. tostring(enemyTorso.Size.Y) .. "/" .. tostring(enemyRoot.Size.X))

-- suavizado: el cambio de escala interpola en vez de saltar
ESP:Set("hitbox.partMode", "Body")
ESP:Set("hitbox.scale", 4)
ESP:Set("hitbox.smooth", 0.5)
RenderStepped:Fire()
check("el suavizado deja la escala en el valor anterior",
	math.abs(enemyRoot.Size.X - 8) < 0.01, enemyRoot.Size.X)
ESP:Set("hitbox.scale", 8)
RenderStepped:Fire()
check("el suavizado interpola la escala", math.abs(enemyRoot.Size.X - 12) < 0.01, enemyRoot.Size.X)
ESP:Set("hitbox.smooth", 0)
ESP:RestoreHitbox()

-- persistencia
local encoded = ESP.Store.encode(ESP:GetConfig())
local decoded = ESP.Store.decode(encoded)
check("el store serializa los números", decoded["esp.maxDistance"] ~= nil)
check("el store serializa los strings", decoded["esp.boxStyle"] == "Full", tostring(decoded["esp.boxStyle"]))
check("el store serializa los colores", decoded["esp.boxColor"] ~= nil)
check("el store serializa las teclas", decoded["keys.esp"] ~= nil, tostring(decoded["keys.esp"]))

-- un jugador que se va deja sus hitboxes restauradas
ESP:Set("hitbox.enabled", true)
ESP:Set("hitbox.scope", "Enemies")
ESP:Set("hitbox.partMode", "Root")
ESP:Set("hitbox.scale", 4)
RenderStepped:Fire()
local scaledEnemy = enemyRoot.Size.X
Players.PlayerRemoving:Fire(enemy)
check("un jugador que se va restaura sus hitboxes",
	enemyRoot.Size.X == 2 and scaledEnemy == 8, scaledEnemy)

-- Stop restaura
ESP:Set("hitbox.enabled", true)
ESP:Set("hitbox.scope", "Local")
ESP:Set("hitbox.partMode", "Root")
ESP:Set("hitbox.scale", 4)
RenderStepped:Fire()
local scaled = localRoot.Size.X
ESP:Stop()
check("Stop restaura las hitboxes", localRoot.Size.X == 2 and scaled == 8, scaled)

-- el esqueleto de un rig R15
local r15Char = ctx.makeCharacter(4, -6)
local upperTorso = ctx.Instance.new("BasePart")
upperTorso.Name = "UpperTorso"
upperTorso.Size = ctx.Vector3.new(2, 1, 1)
upperTorso.CFrame = ctx.CFrame.new(4, 2.5, -6)
upperTorso.Parent = r15Char
local lowerTorso = ctx.Instance.new("BasePart")
lowerTorso.Name = "LowerTorso"
lowerTorso.Size = ctx.Vector3.new(2, 1, 1)
lowerTorso.CFrame = ctx.CFrame.new(4, 1.5, -6)
lowerTorso.Parent = r15Char
local r15Player = ctx.makePlayer("R15")
r15Player.Character = r15Char
ESP:Set("esp.bones", true)
RenderStepped:Fire()
-- backend GUI: el overlay se dibuja con instancias de Roblox
ESP:Set("esp.renderMode", "Gui")
RenderStepped:Fire()
local overlay = nil
for _, child in ipairs(ctx.localPlayer.PlayerGui.Children) do
	if child.Name == "VVV_ESP_Overlay" then
		overlay = child
	end
end
check("el backend GUI crea el ScreenGui", overlay ~= nil)
check("el backend GUI no usa Drawing", countVisible("Line") == 0, countVisible("Line"))
ESP:Set("esp.renderMode", "Auto")
RenderStepped:Fire()
check("el backend Auto vuelve a Drawing", countVisible("Line") > 0, countVisible("Line"))

check("el rig R15 dibuja más huesos que el R6", countVisible("Line") > 10, countVisible("Line"))
ESP:Set("esp.bones", false)
RenderStepped:Fire()

-- atajo de teclado: F prende y apaga el ESP
local InputBegan = ctx.UserInputService.InputBegan
InputBegan:Fire({ KeyCode = ctx.Enum.KeyCode.F }, false)
check("el atajo F prende el ESP", ESP:Get("esp.enabled") == false)
InputBegan:Fire({ KeyCode = ctx.Enum.KeyCode.F }, false)
check("el atajo F vuelve a prender el ESP", ESP:Get("esp.enabled") == true)

-- el atajo no dispara con un TextBox focalizado
ESP:Set("hitbox.enabled", false)
InputBegan:Fire({ KeyCode = ctx.Enum.KeyCode.G }, true)
check("el atajo no dispara con el evento procesado", ESP:Get("hitbox.enabled") == false)

-- lectura de rutas
-- la tecla por defecto es el EnumItem real (identidad, no copia)
check("la tecla por defecto conserva su identidad",
	ESP:Get("keys.esp") == ctx.Enum.KeyCode.F, tostring(ESP:Get("keys.esp")))

check("una ruta inexistente devuelve nil", ESP:Get("esp.noExiste") == nil)
check("una ruta inválida no se escribe", ESP:Set("esp.noExiste", 1) == false)

-- el store aplica sobre la configuración viva
local saved = ESP.Store.decode(ESP.Store.encode(ESP:GetConfig()))
saved["esp.maxDistance"] = 123
saved["hitbox.scope"] = "Local"
local appliedCount = ESP.Store.apply(saved, function(path, value)
	return ESP:Set(path, value)
end)
check("el store aplica los valores leídos",
	ESP:Get("esp.maxDistance") == 123 and ESP:Get("hitbox.scope") == "Local",
	tostring(ESP:Get("esp.maxDistance")) .. "/" .. tostring(ESP:Get("hitbox.scope")))
check("el store cuenta las claves aplicadas", appliedCount >= 2, appliedCount)

-- un valor que no es número (un archivo de config editado a mano) se
-- repara con el valor por defecto
ESP:Set("esp.maxDistance", "no soy un numero")
check("un valor inválido se repara con el default",
	ESP:Get("esp.maxDistance") == 400, ESP:Get("esp.maxDistance"))
ESP:Set("esp.maxDistance", 12345)
check("un valor fuera de rango se clampa",
	ESP:Get("esp.maxDistance") == 5000, ESP:Get("esp.maxDistance"))
ESP:Set("esp.maxDistance", 400)

-- el FOV máximo descarta lo que está muy lejos
ESP:Set("esp.maxFOV", 5)
RenderStepped:Fire()
check("maxFOV descarta lo que está fuera de foco", countVisible("Line") == 0, countVisible("Line"))
ESP:Set("esp.maxFOV", 0)

-- el círculo de FOV: se dibuja cuando está prendido y se oculta cuando
-- se apaga (radio 0 = apagado, no un punto en el centro de la pantalla)
ESP:Set("esp.fovCircle", true)
ESP:Set("esp.maxFOV", 120)
RenderStepped:Fire()
check("el círculo de FOV se dibuja cuando está prendido", countVisible("Circle") == 1, countVisible("Circle"))
ESP:Set("esp.fovCircle", false)
RenderStepped:Fire()
check("el círculo de FOV se oculta cuando está apagado", countVisible("Circle") == 0, countVisible("Circle"))
ESP:Set("esp.maxFOV", 0)

-- después de Stop, el motor se puede volver a arrancar
ESP:Start()
RenderStepped:Fire()
check("el motor vuelve a dibujar después de Stop", countVisible("Line") > 0, countVisible("Line"))
ESP:Stop()

print("---")
print("fallos: " .. failures)
if failures > 0 then
	os.exit(1)
end
os.exit(0)
