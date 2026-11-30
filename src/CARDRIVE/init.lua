--[[
	CARDRIVE/init.lua — punto de entrada del turbo.

	Una vez cargado, el turbo vive en getgenv().DE_TURBO y arranca solo.
	Desde cualquier lado:

		local T = getgenv().DE_TURBO
		T:toggle()             -- prender / apagar
		T:setSpeed(450)        -- cambiar el objetivo
		T:setMode("Suave")     -- Suave (480) o Turbo (512)
		T:setChannel("legacy") -- "auto" | "assist" | "legacy"
		T:destroy()            -- apagar todo y dejar el juego como estaba
		T:report()             -- diagnóstico en la consola

	Recargar el script NO crea un segundo turbo: install() devuelve la
	instancia viva. Si querés empezar de cero, T:destroy() y volvé a cargar.

	El arranque deja un comando en la barra: escribí ?diagnostico para ver
	qué auto detectó, por qué canal y qué está leyendo del pedal.
]]

-- el bundle inyecta cada módulo por factory: acá se pide el núcleo y listo
local Turbo = __cardrive_require("Turbo")

local instance = Turbo.install()

-- ya estaba corriendo: no se reinicia nada, solo se informa
if instance:isRunning() then
	return instance
end

instance:start()

--[[
	Comando de diagnóstico.

	En los juegos de carreras el 90% de los "no me anda" es que el auto
	no se detectó o que el pedal no se está leyendo. Tener esto a mano
	ahorra tres vueltas de preguntas.
]]
-- mismo criterio que install(): sin acceso directo al global
local env = _G
local getter = env["getgenv"]
if type(getter) == "function" then
	env = getter() or env
end
env.DE_TURBO = instance

local command = env.getcommand or getcommand
if type(command) == "function" then
	pcall(function()
		command("diagnostico"):SetCallback(function()
			instance:report()
		end)
	end)
end

return instance
