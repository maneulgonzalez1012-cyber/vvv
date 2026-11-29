--[[
	NovaUI.Components.Tooltip — tooltip flotante independiente.

	Vive en su propio módulo porque Controls y Display se necesitan entre sí;
	un require cruzado ahí sería un ciclo. Tooltip solo depende de Util y
	Theme, así que cualquiera puede usarlo sin arrastrar la librería entera.

	local tip = Tooltip.attach(boton, "texto")
	tip:Set("otro texto")
	tip:Destroy()
]]

local Util = require(script.Parent.Parent.Core.Util)
local Theme = require(script.Parent.Parent.Core.Theme)

local Tooltip = {}

function Tooltip.attach(target: GuiObject, text: string)
	local t = Theme.All()
	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	local UserInputService = game:GetService("UserInputService")

	local gui = Util.new("ScreenGui", {
		Name = "NovaTooltip",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 300,
	}, playerGui)

	local box = Util.new("Frame", {
		Name = "Tip",
		BackgroundColor3 = t.Topbar,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		ZIndex = 10,
	}, gui)
	Util.corner(box, 6)
	local st = Util.stroke(box, t.Stroke, 1)
	st.Transparency = 1
	Util.new("UIPadding", {
		PaddingLeft = UDim.new(0, 9),
		PaddingRight = UDim.new(0, 9),
	}, box)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = text,
		TextColor3 = t.TextDim,
		TextSize = 11,
	}, box)

	local showTask = nil
	local conns = {}

	local function hide()
		if showTask then
			task.cancel(showTask)
			showTask = nil
		end
		-- Util.tween ya cancela tweens previos sobre la misma instancia
		-- (ver Util.activeTweens), así que entrar y salir rápido no se pelea
		Util.tween(box, { BackgroundTransparency = 1 }, 0.12)
		Util.tween(lbl, { TextTransparency = 1 }, 0.12)
		Util.tween(st, { Transparency = 1 }, 0.12)
		task.delay(0.13, function()
			box.Visible = false
		end)
	end

	table.insert(
		conns,
		target.MouseEnter:Connect(function()
			showTask = task.delay(0.4, function()
				box.Visible = true
				Util.tween(box, { BackgroundTransparency = 0 }, 0.14)
				Util.tween(lbl, { TextTransparency = 0 }, 0.14)
				Util.tween(st, { Transparency = 0 }, 0.14)
			end)
		end)
	)

	table.insert(conns, target.MouseLeave:Connect(hide))

	table.insert(
		conns,
		UserInputService.InputChanged:Connect(function(input)
			if not box.Visible then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				box.Position = UDim2.fromOffset(input.Position.X + 14, input.Position.Y + 16)
			end
		end)
	)

	local handle = {}
	function handle:Set(newText: string)
		lbl.Text = newText
	end
	function handle:Destroy()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		gui:Destroy()
	end

	table.insert(
		conns,
		Theme.OnChanged:Connect(function(nt)
			t = nt
			box.BackgroundColor3 = nt.Topbar
			lbl.TextColor3 = nt.TextDim
		end)
	)

	return handle
end

return Tooltip
