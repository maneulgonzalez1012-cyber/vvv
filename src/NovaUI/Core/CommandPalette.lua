--[[
	NovaUI.Core.CommandPalette — búsqueda global de acciones.

	Cada tab y cada elemento se registra aquí con su nombre. Ctrl+K (o el
	atajo configurado) abre un overlay que filtra en vivo y ejecuta al Enter.
	Es el índice de la UI, no un buscador de texto: cada entrada sabe qué
	hacer.

	Palette.Init(screenGui)
	Palette.Register({ label = "WalkSpeed", hint = "Movimiento", run = fn })
	Palette.Open()
]]

local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Util = require(script.Parent.Util)
local Theme = require(script.Parent.Theme)
local Anim = require(script.Parent.Animation)

local Palette = {}

local overlay: Frame? = nil
local listFrame: ScrollingFrame? = nil
local query = ""
local entries = {}
local filtered = {}
local selectedIndex = 1
local isOpen = false

------------------------------------------------------------------------
-- registro
------------------------------------------------------------------------

function Palette.Register(entry)
	assert(type(entry.label) == "string", "Palette.Register necesita label")
	assert(type(entry.run) == "function", "Palette.Register necesita run")
	table.insert(entries, entry)
	return {
		Unregister = function()
			local idx = table.find(entries, entry)
			if idx then
				table.remove(entries, idx)
			end
		end,
	}
end

function Palette.Count(): number
	return #entries
end

------------------------------------------------------------------------
-- filtro
--
-- Búsqueda por subcadena y por iniciales: "ws" encuentra "WalkSpeed".
-- No hay fuzzy match completo; con pocas entradas es más rápido y predecible.
------------------------------------------------------------------------

local function matches(label: string, hint: string?, q: string): boolean
	if q == "" then
		return true
	end
	local haystack = label:lower()
	local needle = q:lower()

	if haystack:find(needle, 1, true) then
		return true
	end
	if hint and hint:lower():find(needle, 1, true) then
		return true
	end

	-- iniciales
	local initials = ""
	for word in haystack:gmatch("%a+") do
		initials ..= word:sub(1, 1)
	end
	return initials:find(needle, 1, true) ~= nil
end

------------------------------------------------------------------------
-- UI
------------------------------------------------------------------------

local function buildRow(parent: Instance, entry, index: number)
	local t = Theme.All()

	local row = Util.new("TextButton", {
		Name = "Row",
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = t.Surface,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = index,
	}, parent)
	Util.corner(row, 6)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, -120, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Text = entry.label,
		TextColor3 = t.Text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	if entry.hint then
		local hint = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontBody,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(100, 16),
			Text = entry.hint,
			TextColor3 = t.TextMuted,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, row)
	end

	row.MouseEnter:Connect(function()
		selectedIndex = index
		Palette.Highlight(index)
	end)

	row.Activated:Connect(function()
		Palette.Close()
		table.clear(filtered)
		task.spawn(entry.run)
	end)

	return row
end

function Palette.Highlight(index: number)
	if not listFrame then
		return
	end
	local t = Theme.All()
	for i, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") and child.Name == "Row" then
			local on = child.LayoutOrder == index
			Util.tween(child, { BackgroundTransparency = on and 0 or 1 }, 0.1)
		end
	end
end

local function rebuildList()
	if not listFrame then
		return
	end
	local t = Theme.All()

	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	table.clear(filtered)
	for _, entry in ipairs(entries) do
		if matches(entry.label, entry.hint, query) then
			table.insert(filtered, entry)
		end
	end

	-- orden alfabético: estable y predecible
	table.sort(filtered, function(a, b)
		return a.label:lower() < b.label:lower()
	end)

	for i, entry in ipairs(filtered) do
		buildRow(listFrame, entry, i)
	end

	listFrame.CanvasSize = UDim2.fromOffset(0, #filtered * 42)
	selectedIndex = math.min(selectedIndex, math.max(1, #filtered))
	Palette.Highlight(selectedIndex)
end

local function ensureOverlay(screenGui: ScreenGui)
	if overlay and overlay.Parent then
		return
	end

	local t = Theme.All()

	overlay = Util.new("Frame", {
		Name = "NovaPalette",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = t.Shadow,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 200,
	}, screenGui)

	local blocker = Util.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 200,
	}, overlay)
	blocker.Activated:Connect(function()
		Palette.Close()
	end)

	local box = Util.new("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.2),
		Size = UDim2.fromOffset(520, 400),
		BackgroundColor3 = t.Background,
		BorderSizePixel = 0,
		ZIndex = 201,
		ClipsDescendants = true,
	}, overlay)
	Util.corner(box, t.Radius)
	Util.stroke(box, t.Stroke, 1)

	local input = Util.new("TextBox", {
		Name = "Query",
		Size = UDim2.new(1, -32, 0, 44),
		Position = UDim2.fromOffset(16, 16),
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
		Font = t.FontBody,
		PlaceholderText = "Buscar acción...",
		PlaceholderColor3 = t.TextMuted,
		Text = "",
		TextColor3 = t.Text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		ZIndex = 202,
	}, box)
	Util.corner(input, 8)
	Util.new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, input)

	listFrame = Util.new("ScrollingFrame", {
		Name = "Results",
		Size = UDim2.new(1, -32, 1, -84),
		Position = UDim2.fromOffset(16, 68),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = t.Stroke,
		ZIndex = 202,
	}, box)

	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, listFrame)

	input:GetPropertyChangedSignal("Text"):Connect(function()
		query = input.Text
		selectedIndex = 1
		rebuildList()
	end)

	input.FocusLost:Connect(function(enter)
		if enter and #filtered > 0 then
			local entry = filtered[selectedIndex]
			if entry then
				Palette.Close()
				task.spawn(entry.run)
			end
		end
	end)
end

-- Init se llama desde cada CreateWindow, pero el hotkey es global. Sin este
-- candado, abrir tres ventanas deja tres handlers de Ctrl+K, dos huérfanos.
local hotkeyConn: any = nil
local lastGui: ScreenGui? = nil

function Palette.Init(screenGui: ScreenGui)
	lastGui = screenGui
	ensureOverlay(screenGui)

	if hotkeyConn then
		return
	end

	hotkeyConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if
			input.KeyCode == Enum.KeyCode.K
			and (
				UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			)
		then
			if isOpen then
				Palette.Close()
			else
				Palette.Open()
			end
		end
	end)
end

function Palette.Open()
	-- si la gui dueña murió con su ventana, se rehace en la última gui que
	-- sí siga viva. Sin esto, Ctrl+K deja de abrir el buscador para siempre
	-- después de cerrar la ventana que lo hospedaba.
	if not (overlay and overlay.Parent) and lastGui and lastGui.Parent then
		ensureOverlay(lastGui)
	end
	if not overlay then
		return
	end
	isOpen = true
	overlay.Visible = true
	local t = Theme.All()

	Util.tween(overlay, { BackgroundTransparency = 0.5 }, 0.18)

	local input = overlay:FindFirstChild("Box"):FindFirstChild("Query")
	if input then
		input.Text = ""
		query = ""
		rebuildList()
		input:CaptureFocus()
	end
end

function Palette.Close()
	if not overlay or not isOpen then
		return
	end
	isOpen = false
	Util.tween(overlay, { BackgroundTransparency = 1 }, 0.16)
	task.delay(0.17, function()
		if overlay then
			overlay.Visible = false
		end
	end)
end

function Palette.IsOpen(): boolean
	return isOpen
end

-- la ventana que hospeda el overlay avisa cuando se va, para que el palette
-- se mude a otra en vez de morir con ella.
function Palette.Rebind(screenGui: ScreenGui?)
	lastGui = screenGui
end

function Palette.Destroy()
	if hotkeyConn then
		hotkeyConn:Disconnect()
		hotkeyConn = nil
	end
	if overlay then
		overlay:Destroy()
		overlay = nil
	end
	table.clear(entries)
	table.clear(filtered)
end

return Palette
