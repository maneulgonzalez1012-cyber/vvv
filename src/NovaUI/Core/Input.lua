--[[
	NovaUI.Core.Input — gestor de entrada.

	Un solo lugar para arrastrar, redimensionar y atajos. Si cada ventana
	conectara UserInputService por su cuenta, habría N conexiones globales
	haciendo el mismo trabajo y ninguna se limpiaría bien.

	local Input = Nova.Input
	Input.Bind("RightShift", function() win:Toggle() end)   -- atajo
	local handle = Input.Drag(win.topbar, win.root, function(x, y) ... end)
	handle:Disconnect()
]]

local UserInputService = game:GetService("UserInputService")
local cam = workspace.CurrentCamera

local Input = {}

Input.Enabled = true

------------------------------------------------------------------------
-- atajos
------------------------------------------------------------------------

local bindings = {} -- [Enum.KeyCode] = { {fn=..., id=...} }

function Input.Bind(key: Enum.KeyCode, fn: () -> (), opts): any
	local entry = {
		fn = fn,
		gameProcessed = opts and opts.gameProcessed or false,
	}
	bindings[key] = bindings[key] or {}
	table.insert(bindings[key], entry)

	return {
		Disconnect = function()
			local list = bindings[key]
			if not list then
				return
			end
			local idx = table.find(list, entry)
			if idx then
				table.remove(list, idx)
			end
			if #list == 0 then
				bindings[key] = nil
			end
		end,
	}
end

-- Un listener global para todos los atajos. Se registra al requerir el módulo
-- y nunca se desconecta: el módulo es singleton y vive lo que vive el juego.
UserInputService.InputBegan:Connect(function(input, processed)
	if not Input.Enabled then
		return
	end
	if processed and not Input.OverrideGameProcessed then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local list = bindings[input.KeyCode]
	if not list then
		return
	end
	for _, entry in ipairs(list) do
		if entry.gameProcessed or not processed then
			task.spawn(entry.fn)
		end
	end
end)

------------------------------------------------------------------------
-- drag
--
-- Devuelve un objeto con Disconnect. El cálculo de posición se hace con
-- AbsolutePosition en vez de guiObject.Position para no pelear con escalas.
-- ------------------------------------------------------------------------

export type DragHandle = {
	Disconnect: () -> (),
}

function Input.Drag(
	grabArea: GuiObject,
	target: GuiObject,
	onMove: ((Vector2) -> ())?,
	clampToViewport: boolean?
): DragHandle
	local dragging = false
	local startMouse: Vector2
	local startPos: Vector2
	local conns = {}

	local function addConn(c)
		table.insert(conns, c)
		return c
	end

	local function stop()
		dragging = false
	end

	addConn(grabArea.InputBegan:Connect(function(input)
		if not Input.Enabled then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			startMouse = Vector2.new(input.Position.X, input.Position.Y)
			startPos = Vector2.new(target.AbsolutePosition.X, target.AbsolutePosition.Y)
		end
	end))

	addConn(UserInputService.InputChanged:Connect(function(input)
		if not dragging or not target.Parent then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end

		local delta = Vector2.new(input.Position.X - startMouse.X, input.Position.Y - startMouse.Y)
		local newX = startPos.X + delta.X
		local newY = startPos.Y + delta.Y

		if clampToViewport ~= false then
			local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
			newX = math.clamp(newX, 0, math.max(0, vp.X - target.AbsoluteSize.X))
			newY = math.clamp(newY, 0, math.max(0, vp.Y - target.AbsoluteSize.Y))
		end

		if onMove then
			onMove(Vector2.new(newX, newY))
		else
			target.Position = UDim2.fromOffset(newX, newY)
		end
	end))

	addConn(UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			stop()
		end
	end))

	return {
		Disconnect = function()
			stop()
			for _, c in ipairs(conns) do
				c:Disconnect()
			end
			table.clear(conns)
		end,
	}
end

------------------------------------------------------------------------
-- resize por esquina
--
-- Cuatro esquinas invisibles de 12px. Solo se activa si la ventana lo permite.
-- ------------------------------------------------------------------------

function Input.Resize(handle: GuiObject, target: GuiObject, corner: string, onResize: (Vector2) -> ()): DragHandle
	local dragging = false
	local startMouse: Vector2
	local startSize: Vector2
	local signX = (corner == "Right") and 1 or (corner == "Left") and -1 or 0
	local signY = (corner == "Bottom") and 1 or (corner == "Top") and -1 or 0
	local conns = {}

	local function add(c)
		table.insert(conns, c)
	end

	add(handle.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			startMouse = Vector2.new(input.Position.X, input.Position.Y)
			startSize = target.AbsoluteSize
		end
	end))

	add(UserInputService.InputChanged:Connect(function(input)
		if not dragging or not target.Parent then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local dx = (input.Position.X - startMouse.X) * signX
		local dy = (input.Position.Y - startMouse.Y) * signY
		local size = Vector2.new(math.max(320, startSize.X + dx), math.max(220, startSize.Y + dy))
		if onResize then
			onResize(size)
		end
	end))

	add(UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end))

	return {
		Disconnect = function()
			dragging = false
			for _, c in ipairs(conns) do
				c:Disconnect()
			end
			table.clear(conns)
		end,
	}
end

------------------------------------------------------------------------
-- bloqueo de entrada (para modales y loaders)
------------------------------------------------------------------------

function Input.Block(gui: GuiObject): TextButton
	local blocker = Instance.new("TextButton")
	blocker.Name = "InputBlocker"
	blocker.Size = UDim2.fromScale(1, 1)
	blocker.BackgroundTransparency = 1
	blocker.Text = ""
	blocker.AutoButtonColor = false
	blocker.Modal = true
	blocker.Parent = gui
	return blocker
end

return Input
