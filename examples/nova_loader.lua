--[[
	nova_loader.lua — carga segura de NOVA UI + demo + parche de layout.

	Copia y pega este script completo en tu executor.
]]

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/abfb90f8d4e640e82bf3e12f9c8537e4d02d5c91"

local function loadFrom(url)
	local ok, src = pcall(game.HttpGet, game, url)
	if not ok then
		error("[NOVA] HttpGet falló: " .. tostring(src) .. "\nURL: " .. url, 0)
	end
	local fn, err = loadstring(src)
	if not fn then
		error("[NOVA] loadstring falló: " .. tostring(err) .. "\nURL: " .. url, 0)
	end
	local ok2, result = pcall(fn)
	if not ok2 then
		error("[NOVA] error al ejecutar: " .. tostring(result) .. "\nURL: " .. url, 0)
	end
	return result
end

-- 1) Framework
local NOVA = loadFrom(REPO .. "/roblox/nova.lua")

local env = (type(getgenv) == "function" and getgenv()) or _G
env.NOVA = NOVA

-- 2) PARCHE CRÍTICO de layout (sidebar altura 1px + transparencia + móvil)
--    Se aplica al metatable de Window antes de CreateWindow.
do
	local ok, WindowMod = pcall(function()
		-- el artefacto expone CreateWindow en NOVA; el constructor real está en el módulo Window
		return NOVA
	end)

	local oldCreate = NOVA.CreateWindow
	function NOVA:CreateWindow(opts)
		local win = oldCreate(self, opts)
		if not win or not win.sidebar then
			return win
		end

		-- altura real de la sidebar
		local function fixSidebar()
			local compact = win._compact
			local sidebarW = compact and 62 or 168
			win.sidebar.Size = UDim2.new(0, sidebarW, 1, 0)
			win.sidebar.BackgroundTransparency = 0
			if win.content then
				win.content.Position = UDim2.fromOffset(sidebarW + 1, 0)
				win.content.Size = UDim2.new(1, -(sidebarW + 1), 1, 0)
			end
		end

		fixSidebar()

		-- envolver ApplyResponsive para que no vuelva a poner height=1
		if type(win.ApplyResponsive) == "function" then
			local oldAR = win.ApplyResponsive
			function win:ApplyResponsive(...)
				oldAR(self, ...)
				fixSidebar()
			end
		end

		-- envolver Repaint para forzar opacidad del rail
		if type(win.Repaint) == "function" then
			local oldRP = win.Repaint
			function win:Repaint(...)
				oldRP(self, ...)
				if self.sidebar then
					self.sidebar.BackgroundTransparency = 0
				end
			end
		end

		-- tamaño más usable en móvil si quedó enorme/pequeño
		local cam = workspace.CurrentCamera
		if cam then
			local vp = cam.ViewportSize
			if vp.X < 700 then
				local w = math.min(vp.X - 24, 420)
				local h = math.min(math.floor(vp.Y * 0.72), 560)
				if win.SetSize then
					win:SetSize(Vector2.new(w, h))
				elseif win.root then
					win.root.Size = UDim2.fromOffset(w, h)
				end
				fixSidebar()
			end
		end

		return win
	end
end

-- 3) Demo
loadFrom(REPO .. "/examples/nova_demo.lua")

print("[NOVA] listo (layout parcheado) — Ctrl+K · RightShift")
