--[[
	tools/verify/roblox_stub.luau — enough of the Roblox client to load, build,
	interact with and tear down NOVA without a game running.

	What it is: a DataModel of names with properties, children and signals, plus
	the datatypes the framework touches. What it is not: a renderer. Layout is
	declarative here — AbsolutePosition/AbsoluteSize are computed from Size and
	Position the way Roblox resolves them for offset-only frames, and left at
	zero for anything scale-based. That is deliberate: a check that needs real
	pixels is a check that belongs in Studio.

	Signals fire for real, so a :Connect that is never disconnected is visible
	through Signal.dump() — that is how the leak test finds it.
]]

local M = {}

------------------------------------------------------------------------
-- named tag registry: keeps typeof() honest for emulated datatypes
------------------------------------------------------------------------

local tags = setmetatable({}, { __mode = "k" })
local rawTypeof = typeof

local function tag(value, name)
	tags[value] = name
	return value
end

local function newSignal(name)
	local s = { _conns = {}, _name = name or "Signal", _fired = 0 }
	function s:Connect(fn)
		assert(type(fn) == "function", "Connect expects a function")
		local conn = { fn = fn, connected = true, signal = self }
		function conn:Disconnect()
			if conn.connected then
				conn.connected = false
				self.signal._conns[self] = nil
			end
		end
		function conn:IsConnected()
			return conn.connected
		end
		self._conns[conn] = true
		return conn
	end
	function s:Once(fn)
		local conn
		conn = self:Connect(function(...)
			conn:Disconnect()
			fn(...)
		end)
		return conn
	end
	function s:Wait()
		local co = coroutine.running()
		local conn
		conn = self:Connect(function(...)
			conn:Disconnect()
			task.spawn(co, ...)
		end)
		return coroutine.yield()
	end
	function s:Fire(...)
		self._fired += 1
		local snapshot = {}
		for conn in pairs(self._conns) do
			if conn.connected then
				table.insert(snapshot, conn)
			end
		end
		for _, conn in ipairs(snapshot) do
			if conn.connected then
				local ok, err = pcall(conn.fn, ...)
				if not ok then
					M.errors[#M.errors + 1] = "signal " .. self._name .. ": " .. tostring(err)
				end
			end
		end
	end
	function s:DisconnectAll()
		for conn in pairs(self._conns) do
			conn.connected = false
		end
		self._conns = {}
	end
	function s:Count()
		local n = 0
		for _ in pairs(self._conns) do
			n += 1
		end
		return n
	end
	return s
end

M.newSignal = newSignal
M.errors = {}

------------------------------------------------------------------------
-- datatypes
------------------------------------------------------------------------

local Vector2 = {}
local VEC2_META = {}
VEC2_META.__index = VEC2_META
VEC2_META.__add = function(a, b)
	return Vector2.new(a.X + b.X, a.Y + b.Y)
end
VEC2_META.__sub = function(a, b)
	return Vector2.new(a.X - b.X, a.Y - b.Y)
end
VEC2_META.__tostring = function(v)
	return string.format("(%.1f, %.1f)", v.X, v.Y)
end
function Vector2.new(x, y)
	return tag(setmetatable({ X = x or 0, Y = y or 0 }, VEC2_META), "Vector2")
end

local Vector3 = {}
local VEC3_META = {}
VEC3_META.__index = function(t, k)
	if k == "Magnitude" then
		return math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z)
	end
	if k == "Unit" then
		return Vector3.new(0, 0, 0)
	end
	return VEC3_META[k]
end
VEC3_META.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
VEC3_META.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
VEC3_META.__mul = function(a, b)
	if type(b) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
VEC3_META.__tostring = function(v)
	return string.format("%.3f, %.3f, %.3f", v.X, v.Y, v.Z)
end
function Vector3.new(x, y, z)
	return tag(setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, VEC3_META), "Vector3")
end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.yAxis = Vector3.new(0, 1, 0)

local CFrame = {}
local CF_META = {}
-- LookVector/RightVector/UpVector son derivadas en Roblox; sin ellas no se puede
-- probar nada que apunte la cámara (aimbot, fly, tracers).
CF_META.__index = function(self, key)
	local raw = rawget(self, key)
	if raw ~= nil then
		return raw
	end
	if key == "LookVector" then
		return rawget(self, "_look") or Vector3.new(0, 0, -1)
	elseif key == "RightVector" then
		local look = rawget(self, "_look") or Vector3.new(0, 0, -1)
		return Vector3.new(-look.Z, 0, look.X)
	elseif key == "UpVector" then
		return Vector3.new(0, 1, 0)
	elseif key == "Rotation" then
		return Vector3.new(0, 0, 0)
	end
	return nil
end
CF_META.__mul = function(a, b)
	if b._isCFrame then
		return CFrame.new(a.Position.X + b.Position.X, a.Position.Y + b.Position.Y, a.Position.Z + b.Position.Z)
	end
	return Vector3.new(a.Position.X + b.X, a.Position.Y + b.Y, a.Position.Z + b.Z)
end
CF_META.__tostring = function(c)
	local p = c.Position
	return string.format("CFrame(%.2f, %.2f, %.2f)", p.X, p.Y, p.Z)
end
function CFrame.new(x, y, z)
	-- CFrame.new(x, y, z) and CFrame.new(Vector3): both land on a position-only
	-- frame, which is all the projection math needs.
	if type(x) == "table" then
		return setmetatable({ Position = x, _isCFrame = true }, CF_META)
	end
	return setmetatable({ Position = Vector3.new(x or 0, y or 0, z or 0), _isCFrame = true }, CF_META)
end
CFrame.lookAt = function(from, to)
	local dx, dy, dz = to.X - from.X, to.Y - from.Y, to.Z - from.Z
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	local look
	if length < 1e-6 then
		look = Vector3.new(0, 0, -1)
	else
		look = Vector3.new(dx / length, dy / length, dz / length)
	end
	return setmetatable({ Position = from, _isCFrame = true, _look = look }, CF_META)
end
CFrame.Angles = function()
	return CFrame.new(0, 0, 0)
end
CFrame.identity = CFrame.new(0, 0, 0)

local UDim = {}
local UDIM_META = {}
UDIM_META.__index = UDIM_META
function UDim.new(scale, offset)
	return tag(setmetatable({ Scale = scale or 0, Offset = offset or 0 }, UDIM_META), "UDim")
end

local UDim2 = {}
local UDIM2_META = {}
UDIM2_META.__index = UDIM2_META
local function udim2(xs, xo, ys, yo)
	return tag(setmetatable({
		X = UDim.new(xs, xo),
		Y = UDim.new(ys, yo),
	}, UDIM2_META), "UDim2")
end
function UDim2.new(xs, xo, ys, yo)
	return udim2(xs, xo, ys, yo)
end
function UDim2.fromScale(x, y)
	return udim2(x, 0, y, 0)
end
function UDim2.fromOffset(x, y)
	return udim2(0, x, 0, y)
end
-- Roblox resolves offset + scale against a parent size. The stub only knows
-- the parent size for frames whose parent chain is offset-only, so the scale
-- part is applied against whatever parent size the layout pass hands in.
function UDim2.resolveX(u, parentW)
	return u.X.Offset + u.X.Scale * (parentW or 0)
end
function UDim2.resolveY(u, parentH)
	return u.Y.Offset + u.Y.Scale * (parentH or 0)
end

local Color3 = {}
local COLOR3_META = {}
COLOR3_META.__index = function(self, key)
	if key == "R" or key == "G" or key == "B" then
		return rawget(self, key)
	end
	return COLOR3_META[key]
end
function Color3.new(r, g, b)
	return tag(setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, COLOR3_META), "Color3")
end
function Color3.fromRGB(r, g, b)
	return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end
function Color3.fromHex(hex)
	local v = tonumber(hex:gsub("#", ""), 16) or 0
	return Color3.fromRGB(
		math.floor(v / 65536) % 256,
		math.floor(v / 256) % 256,
		v % 256
	)
end
function Color3:Lerp(other, t)
	return Color3.new(
		self.R + (other.R - self.R) * t,
		self.G + (other.G - self.G) * t,
		self.B + (other.B - self.B) * t
	)
end
Color3.__tostring = function(c)
	return string.format("%d, %d, %d", c.R * 255, c.G * 255, c.B * 255)
end

local NumberSequence = {}
function NumberSequence.new(value, b)
	if type(value) == "table" then
		return tag({ Keypoints = value }, "NumberSequence")
	end
	return tag({
		Keypoints = {
			{ Time = 0, Value = value or 0, Envelope = 0 },
			{ Time = 1, Value = b or value or 0, Envelope = 0 },
		},
	}, "NumberSequence")
end
NumberSequence.Keypoint = {
	new = function(time, value, envelope)
		return { Time = time, Value = value, Envelope = envelope or 0 }
	end,
}

NumberSequenceKeypoint = {
	new = function(time, value, envelope)
		return { Time = time, Value = value, Envelope = envelope or 0 }
	end,
}
NumberSequence.Keypoint = NumberSequenceKeypoint

local ColorSequence = {}
ColorSequence.new = function(a, b)
	return tag({ Keypoints = { a, b } }, "ColorSequence")
end
ColorSequence.Keypoint = {
	new = function(time, value)
		return { Time = time, Value = value }
	end,
}

local TweenInfo = {}
local TWEENINFO_META = {}
TWEENINFO_META.__index = TWEENINFO_META
function TweenInfo.new(time, style, dir, repeatCount, reverses, delayTime)
	return tag(setmetatable({
		Time = time or 1,
		EasingStyle = style,
		EasingDirection = dir,
		RepeatCount = repeatCount or 0,
		Reverses = reverses or false,
		DelayTime = delayTime or 0,
	}, TWEENINFO_META), "TweenInfo")
end

local EnumItem = {}
local ENUMITEM_META = {}
ENUMITEM_META.__index = ENUMITEM_META
function EnumItem:IsA()
	return false
end
-- tostring(Enum.KeyCode.X) == "Enum.KeyCode.X" is what Config.lua serializes
-- with ("e:" .. tostring(v)) and what its parser expects back
ENUMITEM_META.__tostring = function(self)
	return string.format("Enum.%s.%s", self.EnumType.Name, self.Name)
end

local EnumType = {}
EnumType.__index = EnumType
function EnumType.new(name, items)
	local t = { Name = name }
	for _, item in ipairs(items) do
		local it = tag(setmetatable({ Name = item, EnumType = t, Value = #items }, ENUMITEM_META), "EnumItem")
		t[item] = it
	end
	return t
end

local function list(s)
	return string.split(s, ",")
end

local Enum = {
	Font = EnumType.new("Font", list("Gotham,GothamBold,GothamMedium,GothamBlack,SourceSans,SourceSansBold,SourceSansSemibold,Code,BuilderSans,BuilderSansBold,Arial,ArialBold")),
	EasingStyle = EnumType.new("EasingStyle", list("Linear,Sine,Back,Quad,Quart,Quint,Bounce,Elastic,Exponential,Circular,Cubic")),
	EasingDirection = EnumType.new("EasingDirection", list("In,Out,InOut")),
	KeyCode = EnumType.new("KeyCode", list("A,B,C,D,E,F,G,H,I,J,K,L,M,N,O,P,Q,R,S,T,U,V,W,X,Y,Z,LeftControl,RightControl,LeftShift,RightShift,LeftAlt,RightAlt,Space,Return,Escape,Tab,Backspace,Delete,Up,Down,Left,Right,F1,F2,F3,F4,F5,F6,F7,F8,F9,F10,F11,F12")),
	UserInputType = EnumType.new("UserInputType", list("Keyboard,MouseButton1,MouseButton2,MouseButton3,MouseMovement,Touch,Focus,None")),
	SortOrder = EnumType.new("SortOrder", list("LayoutOrder,Name,Index")),
	AutomaticSize = EnumType.new("AutomaticSize", list("None,X,Y,XY")),
	TextXAlignment = EnumType.new("TextXAlignment", list("Left,Center,Right")),
	TextYAlignment = EnumType.new("TextYAlignment", list("Top,Center,Bottom")),
	TextTruncate = EnumType.new("TextTruncate", list("None,AtEnd,AtStart,SplitWord")),
	ZIndexBehavior = EnumType.new("ZIndexBehavior", list("Sibling,Global")),
	ApplyStrokeMode = EnumType.new("ApplyStrokeMode", list("Border,Contextual")),
	FillDirection = EnumType.new("FillDirection", list("Horizontal,Vertical")),
	HorizontalAlignment = EnumType.new("HorizontalAlignment", list("Left,Center,Right")),
	VerticalAlignment = EnumType.new("VerticalAlignment", list("Top,Center,Bottom")),
	ScrollingDirection = EnumType.new("ScrollingDirection", list("X,Y,XY")),
	ScaleType = EnumType.new("ScaleType", list("Stretch,Crop,Fit,Tile,Slice")),
	HumanoidStateType = EnumType.new("HumanoidStateType", list("Running,Jumping,Freefall,Landed,Swimming,Climbing,Ragdoll,GettingUp")),
	ThumbnailType = EnumType.new("ThumbnailType", list("HeadShot,AvatarBust,AvatarThumbnail")),
	HighlightDepthMode = EnumType.new("HighlightDepthMode", list("AlwaysOnTop,Occluded")),
	ThumbnailSize = EnumType.new("ThumbnailSize", list("Size48x48,Size60x60,Size100x100,Size150x150,Size180x180,Size420x420")),
	RenderPriority = {
		First = { Name = "First", Value = 0 },
		Input = { Name = "Input", Value = 100 },
		Camera = { Name = "Camera", Value = 200 },
		Character = { Name = "Character", Value = 300 },
		Last = { Name = "Last", Value = 2000 },
	},
	RaycastFilterType = EnumType.new("RaycastFilterType", list("Exclude,Include,Blacklist,Whitelist")),
	UIFlexAlignment = EnumType.new("UIFlexAlignment", list("None,Fill,SpaceAround,SpaceBetween,SpaceEvenly")),
}

------------------------------------------------------------------------
-- instances
------------------------------------------------------------------------

local Instance = {}
local META = {}

-- properties that exist on every GuiObject, kept to what the framework sets.
-- A write to a property outside this set is reported by the checker instead of
-- being silently accepted, which is the whole point of having a stub.
local GUI_PROPS = {
	Name = true, Parent = true, Size = true, Position = true, AnchorPoint = true,
	BackgroundColor3 = true, BackgroundTransparency = true, BorderSizePixel = true,
	BackgroundImageTransparency = true, ClipsDescendants = true, Visible = true,
	ZIndex = true, LayoutOrder = true, AutomaticSize = true,
	Text = true, TextColor3 = true, TextSize = true, TextTransparency = true,
	TextWrapped = true, TextXAlignment = true, TextYAlignment = true, TextTruncate = true,
	Font = true, PlaceholderText = true, PlaceholderColor3 = true, ClearTextOnFocus = true,
	TextEditable = true, TextScaled = true, RichText = true, LineHeight = true,
	CanvasSize = true, AutomaticCanvasSize = true, ScrollBarThickness = true,
	ScrollBarImageColor3 = true, ScrollingDirection = true, ScrollingEnabled = true,
	AutoButtonColor = true, Modal = true, Active = true, Selectable = true,
	Image = true, ImageColor3 = true, ImageTransparency = true, ScaleType = true,
	TextStrokeColor3 = true, TextStrokeTransparency = true, FontFace = true,
	LineJoinMode = true, RichText2 = true, UIGradientColor = true,
	FillColor = true, OutlineColor = true, FillTransparency = true,
	CanCollide = true, CanTouch = true, CanQuery = true, Massless = true,
	TransparencyRoot = true, Orientation = true, CFrame = true, Color = true,
	OutlineTransparency = true, DepthMode = true, Perspective = true, Adornee = true,
	CornerRadius = true, ApplyStrokeMode = true, Color = true, Thickness = true,
	Transparency = true, Rotation = true, PaddingTop = true, PaddingBottom = true,
	PaddingLeft = true, PaddingRight = true, Padding = true, FillDirection = true,
	HorizontalAlignment = true, VerticalAlignment = true, SortOrder = true,
	IgnoreGuiInset = true, ResetOnSpawn = true, DisplayOrder = true, Enabled = true,
	ZIndexBehavior = true, Value = true, SizeConstraint = true, MinSize = true,
	MaxSize = true, AspectType = true, AspectRatio = true, Gradient = true,
	Rotation2 = true, Offset = true, Scale = true, Transparency2 = true,
}

local SIGNAL_NAMES = {
	MouseEnter = true, MouseLeave = true, MouseMoved = true,
	InputBegan = true, InputChanged = true, InputEnded = true,
	Activated = true, MouseButton1Click = true, MouseButton2Click = true,
	Focused = true, FocusLost = true, Changed = true,
	ChildAdded = true, ChildRemoved = true, DescendantAdded = true,
	CharacterAdded = true, CharacterRemoving = true, StateChanged = true, Died = true,
	HealthChanged = true, Touched = true, TouchEnded = true,
	Heartbeat = true, RenderStepped = true, Stepped = true,
	PlayerAdded = true, PlayerRemoving = true,
	Completed = true, EventReplicated = true, AncestryChanged = true,
}

local CLASSES = {
	ScreenGui = true, Frame = true, Highlight = true, BillboardGui = true, TextLabel = true, TextButton = true, TextBox = true,
	ImageLabel = true, ImageButton = true, ScrollingFrame = true, UICorner = true,
	UIStroke = true, UIPadding = true, UIListLayout = true, UIGradient = true,
	UIScale = true, UIAspectRatioConstraint = true, UISizeConstraint = true,
	Folder = true, Model = true, Part = true, Humanoid = true, Camera = true,
	LocalScript = true, Player = true, PlayerGui = true, Backpack = true,
	Tool = true, MeshPart = true, Attachment = true, Sound = true, ParticleEmitter = true,
	Accessory = true, Weld = true, Motor6D = true, BodyVelocity = true, BodyGyro = true,
	Team = true, RemoteEvent = true, BindableEvent = true, IntValue = true, StringValue = true,
	NumberValue = true, RemoteFunction = true,
	
	RaycastParams = true, Ray = true, Explosion = true, Fire = true, Smoke = true,
	Sparkles = true, Atmosphere = true, SurfaceGui = true, ViewportFrame = true,
}

local function isA(self, class)
	local c = self.ClassName
	if c == class then
		return true
	end
	if class == "GuiObject" then
		return c == "Frame" or c == "TextLabel" or c == "TextButton" or c == "TextBox"
			or c == "ImageLabel" or c == "ImageButton" or c == "ScrollingFrame"
	end
	if class == "TextButton" or class == "TextLabel" or class == "TextBox" then
		return c == class
	end
	if class == "BasePart" then
		return c == "Part" or c == "MeshPart" or c == "UnionOperation"
	end
	if class == "Instance" then
		return true
	end
	return false
end

local function newInstance(class, name)
	local inst = {
		ClassName = class,
		Name = name or class,
		_children = {},
		_signals = {},
		_attributes = {},
		_props = {},
		_destroyed = false,
	}
	-- defaults that the framework reads before writing
	inst.BackgroundTransparency = 0
	inst.BackgroundColor3 = Color3.new(0, 0, 0)
	inst.Size = UDim2.fromOffset(0, 0)
	inst.Position = UDim2.fromOffset(0, 0)
	inst.AnchorPoint = Vector2.new(0, 0)
	inst.Text = ""
	inst.TextTransparency = 0
	inst.Visible = true
	inst.ZIndex = 1
	inst.LayoutOrder = 0
	inst.Rotation = 0
	inst.AbsolutePosition = Vector2.new(0, 0)
	inst.AbsoluteSize = Vector2.new(0, 0)
	-- typeof() en Roblox devuelve "Instance" para todo Instance. Sin esto, el
	-- código que valida `typeof(x) == "Instance"` (y todo el hub lo hace) ve
	-- "table" y descarta cada objeto del mundo.
	return tag(setmetatable(inst, META), "Instance")
end

META.__index = function(self, key)
	-- Parent lives in _parent: if it were a plain field, assigning nil a second
	-- time would bypass __newindex and the instance would stay in its old
	-- parent's child list — the exact leak a stub must not invent.
	if key == "Parent" then
		return rawget(self, "_parent")
	end
	local raw = rawget(self, key)
	if raw ~= nil then
		return raw
	end
	if SIGNAL_NAMES[key] then
		local s = newSignal(self.ClassName .. "." .. key)
		rawset(self, key, s)
		return s
	end
	if key == "AbsolutePosition" or key == "AbsoluteSize" then
		return rawget(self, key)
	end
	if key == "GetMouse" and self.ClassName == "Player" then
		return M.getMouse
	end
	return Instance[key]
end

META.__newindex = function(self, key, value)
	if key == "Parent" then
		local old = rawget(self, "_parent")
		if old and old._children then
			local idx = table.find(old._children, self)
			if idx then
				table.remove(old._children, idx)
			end
		end
		rawset(self, "_parent", value)
		if value and value._children then
			table.insert(value._children, self)
			if value.ChildAdded then
				value.ChildAdded:Fire(self)
			end
		end
		if self.AncestryChanged then
			self.AncestryChanged:Fire(self, value)
		end
		return
	end
	if type(key) == "string" and isA(self, "GuiObject") and not GUI_PROPS[key] then
		M.unknownProps[#M.unknownProps + 1] = self.ClassName .. "." .. key
	end
	rawset(self, key, value)
end

META.__tostring = function(self)
	return self.Name
end

function Instance.new(class, parent)
	assert(CLASSES[class] or class == "DataModel", "Instance.new: unknown class " .. tostring(class))
	local inst = newInstance(class)
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Instance:IsA(class)
	return isA(self, class)
end
function Instance:GetChildren()
	local out = {}
	for _, c in ipairs(self._children) do
		table.insert(out, c)
	end
	return out
end
function Instance:GetDescendants()
	local out = {}
	local function walk(node)
		for _, c in ipairs(node._children) do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(self)
	return out
end
function Instance:FindFirstChild(name, recursive)
	for _, c in ipairs(self._children) do
		if c.Name == name then
			return c
		end
	end
	if recursive then
		for _, c in ipairs(self._children) do
			local hit = c:FindFirstChild(name, true)
			if hit then
				return hit
			end
		end
	end
	return nil
end
function Instance:FindFirstChildOfClass(class)
	for _, c in ipairs(self._children) do
		if c.ClassName == class then
			return c
		end
	end
	return nil
end
function Instance:FindFirstChildWhichIsA(class, recursive)
	for _, c in ipairs(self._children) do
		if c:IsA(class) then
			return c
		end
	end
	if recursive then
		for _, c in ipairs(self._children) do
			local hit = c:FindFirstChildWhichIsA(class, true)
			if hit then
				return hit
			end
		end
	end
	return nil
end
function Instance:WaitForChild(name)
	-- never yields: the gate runs at chunk scope where yielding is illegal.
	local hit = self:FindFirstChild(name, true)
	if not hit then
		M.missingWaits[#M.missingWaits + 1] = tostring(self) .. ":" .. name
	end
	return hit
end
function Instance:FindFirstAncestorOfClass(class)
	local node = rawget(self, "_parent")
	while node do
		if node.ClassName == class then
			return node
		end
		node = rawget(node, "_parent")
	end
	return nil
end
function Instance:GetFullName()
	return (self.Parent and self.Parent:GetFullName() .. "." or "") .. self.Name
end
function Instance:FindFirstChildOfClass(class)
	for _, c in ipairs(self._children) do
		if c.ClassName == class then
			return c
		end
	end
	return nil
end
function Instance:Destroy()
	self._destroyed = true
	for _, c in ipairs(self:GetChildren()) do
		c:Destroy()
	end
	self.Parent = nil
end
function Instance:Clone()
	local copy = newInstance(self.ClassName, self.Name)
	for k, v in pairs(self) do
		if type(k) == "string" and k:sub(1, 1) ~= "_" and k ~= "Parent" then
			rawset(copy, k, v)
		end
	end
	return copy
end
function Instance:GetPropertyChangedSignal(prop)
	local s = newSignal("Changed:" .. prop)
	rawset(self, "_propSignals", rawget(self, "_propSignals") or {})
	self._propSignals[prop] = self._propSignals[prop] or s
	return s
end
function Instance:SetAttribute(name, value)
	self._attributes[name] = value
end
function Instance:GetAttribute(name)
	return self._attributes[name]
end
function Instance:Activate()
	if self.Activated then
		self.Activated:Fire()
	end
end
function Instance:CaptureFocus()
	if self.Focused then
		self.Focused:Fire()
	end
end
function Instance:ReleaseFocus()
	if self.FocusLost then
		self.FocusLost:Fire(false)
	end
end
M.getMouse = function()
	return M.mouse
end

-- RemoteFunction: InvokeServer se registra igual que FireServer, y devuelve lo
-- que el test ponga en M.remoteReturn (por defecto nil, como un handler mudo).
M.newRemoteFunction = function(name)
	local remote = newInstance("RemoteFunction", name)
	rawset(remote, "InvokeServer", function(_, ...)
		local args = table.pack(...)
		M.remoteInvokes[#M.remoteInvokes + 1] = { remote = name, args = args, n = args.n }
		if M.onRemoteInvoke then
			return M.onRemoteInvoke(name, args)
		end
		return nil
	end)
	rawset(remote, "InvokeClient", function() end)
	return remote
end

-- RemoteEvent: cada FireServer queda registrado con sus argumentos y el
-- contador total, que es exactamente lo que un test necesita para probar un
-- exploit de duplicación.
M.remoteLog = {}
M.remoteInvokes = {}
M.newRemote = function(name)
	local remote = newInstance("RemoteEvent", name)
	rawset(remote, "FireServer", function(_, ...)
		local args = table.pack(...)
		M.remoteLog[#M.remoteLog + 1] = {
			remote = name,
			args = args,
			n = args.n,
		}
		if M.onRemoteFire then
			M.onRemoteFire(name, args)
		end
	end)
	rawset(remote, "FireAllClients", function() end)
	rawset(remote, "FireClient", function() end)
	return remote
end

function Instance:ChangeState(state)
	self._state = state
	if self.StateChanged then
		self.StateChanged:Fire(nil, state)
	end
end
function Instance:GetPlayers()
	local out = {}
	for _, c in ipairs(self:GetChildren()) do
		if c.ClassName == "Player" then
			table.insert(out, c)
		end
	end
	return out
end
function Instance:GetMouseLocation()
	return Vector2.new(960, 540)
end
function Instance:GetBoundingBox()
	-- A real bounding box is world-oriented. The stub measures the union of the
	-- BaseParts' positions plus a fixed 2x5x1 stud body, which is enough for the
	-- projection code to produce a nonzero, on-screen rectangle.
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	for _, d in ipairs(self:GetDescendants()) do
		if d:IsA("BasePart") and d.Position then
			local p = d.Position
			minX = math.min(minX, p.X)
			maxX = math.max(maxX, p.X)
			minY = math.min(minY, p.Y)
			maxY = math.max(maxY, p.Y)
			minZ = math.min(minZ, p.Z)
			maxZ = math.max(maxZ, p.Z)
		end
	end
	if minX == math.huge then
		return CFrame.new(0, 0, 0), Vector3.new(2, 5, 1)
	end
	local cx = (minX + maxX) / 2
	local cy = (minY + maxY) / 2 + 1
	local cz = (minZ + maxZ) / 2
	return CFrame.new(cx, cy, cz), Vector3.new(
		math.max(2, maxX - minX),
		math.max(5, maxY - minY + 4),
		math.max(1, maxZ - minZ)
	)
end
function Instance:GetPivot()
	return { Position = Vector3.new(0, 0, 0) }
end
function Instance:PivotTo() end

M.missingWaits = {}
M.unknownProps = {}
M.ClassList = CLASSES
M.GuiProps = GUI_PROPS
M.SignalNames = SIGNAL_NAMES
M.Instance = Instance
M.newSignal = newSignal

------------------------------------------------------------------------
-- services
------------------------------------------------------------------------

local function newService(name, class)
	local s = newInstance(class or ("Service_" .. name), name)
	return s
end

-- plain child attach: Player is built before the Instance methods are attached
-- to the metatable, so the helper is a local function here, not Instance:AddChild
local function rawAdd(parent, child)
	child.Parent = parent
	return child
end

local function rawFind(parent, name)
	for _, c in ipairs(parent._children) do
		if c.Name == name then
			return c
		end
	end
	return nil
end

local function newPlayer()
	local p = newInstance("Player", "StubPlayer")
	p.UserId = 1
	p.DisplayName = "StubPlayer"
	p.CharacterAdded = newSignal("Player.CharacterAdded")
	p.CharacterRemoving = newSignal("Player.CharacterRemoving")

	local char = newInstance("Model", "StubCharacter")
	local hum = newInstance("Humanoid", "Humanoid")
	hum.Health = 100
	hum.MaxHealth = 100
	hum.WalkSpeed = 16
	hum.JumpPower = 50
	hum.StateChanged = newSignal("Humanoid.StateChanged")
	rawAdd(char, hum)
	local root = newInstance("Part", "HumanoidRootPart")
	root.Position = Vector3.new(0, 0, 0)
	rawAdd(char, root)
	rawAdd(p, char)
	p.Character = char

	local gui = newInstance("PlayerGui", "PlayerGui")
	rawAdd(p, gui)
	return p
end


local Services = {}

function M.makeWorld()
	local players = newService("Players")
	players.LocalPlayer = newPlayer()
	rawAdd(players, players.LocalPlayer)

	local replicated = newService("ReplicatedStorage")
	local world = newService("Workspace")
	local cam = newInstance("Camera", "Camera")
	cam.ViewportSize = Vector2.new(1920, 1080)
	cam.CFrame = { Position = Vector3.new(0, 0, 0), LookVector = Vector3.new(0, 0, -1) }
	world.CurrentCamera = cam
	rawAdd(world, cam)

	local game_ = newService("DataModel", "DataModel")
	game_.PlaceId = 1
	game_.JobId = "stub"
	game_.GameId = 1
	game_.Workspace = world

	Services.Players = players
	Services.ReplicatedStorage = replicated
	Services.Workspace = world
	Services.Lighting = newService("Lighting")
	Services.Lighting.Ambient = Color3.fromRGB(70, 70, 70)
	Services.Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
	Services.Lighting.Brightness = 2
	Services.Lighting.FogEnd = 100000
	Services.Lighting.FogStart = 0
	Services.Lighting.ClockTime = 14
	Services.Lighting.GlobalShadows = true
	Services.RunService = newService("RunService")
	Services.RunService.Heartbeat = newSignal("RunService.Heartbeat")
	Services.RunService.RenderStepped = newSignal("RunService.RenderStepped")
	Services.RunService.Stepped = newSignal("RunService.Stepped")
	local renderBound = {}
	Services.RunService.BindToRenderStep = function(_, name, priority, fn)
		renderBound[name] = { priority = priority, fn = fn }
		M.renderSteps = renderBound
	end
	Services.RunService.UnbindFromRenderStep = function(_, name)
		renderBound[name] = nil
	end
	-- los tests disparan un frame real: RenderStepped + todo lo bindeado
	local baseRender = Services.RunService.RenderStepped
	M.fireFrame = function(dt)
		dt = dt or 1 / 60
		local copy = {}
		for name, entry in pairs(renderBound) do
			copy[#copy + 1] = entry
		end
		table.sort(copy, function(a, b) return (a.priority or 0) < (b.priority or 0) end)
		for _, entry in ipairs(copy) do
			pcall(entry.fn, dt)
		end
		baseRender:Fire(dt)
		-- el Heartbeat real llega después del render en el mismo frame; sin
		-- esto, todo lo que el hub hace en Heartbeat nunca correría en el test.
		Services.RunService.Heartbeat:Fire(dt)
	end
	Services.TweenService = newService("TweenService")
	local camRef = cam
	cam.WorldToViewportPoint = function(_, worldPoint)
		-- pinhole projection: 70deg vertical FOV, viewport 1920x1080, camera at
		-- the origin looking down -Z. Returns (Vector3, onScreen).
		local rel = Vector3.new(worldPoint.X - camRef.CFrame.Position.X,
			worldPoint.Y - camRef.CFrame.Position.Y,
			worldPoint.Z - camRef.CFrame.Position.Z)
		local depth = -rel.Z
		if depth <= 0.1 then
			return Vector3.new(0, 0, depth), false
		end
		local fov = math.rad(70)
		local focal = (camRef.ViewportSize.Y / 2) / math.tan(fov / 2)
		local sx = camRef.ViewportSize.X / 2 + (rel.X / depth) * focal
		local sy = camRef.ViewportSize.Y / 2 - (rel.Y / depth) * focal
		local onScreen = sx >= 0 and sy >= 0 and sx <= camRef.ViewportSize.X and sy <= camRef.ViewportSize.Y
		return Vector3.new(sx, sy, depth), onScreen
	end
	cam.WorldToScreenPoint = function(_, p)
		local v, _ = cam.WorldToViewportPoint(cam, p)
		return v
	end
	-- raycast determinista: el stub devuelve nil (nada en el camino) salvo que el
	-- test instale M.raycastHook, que es la única forma de probar "hay pared".
	world.Raycast = function(_, origin, direction, params)
		if M.raycastHook then
			return M.raycastHook(origin, direction, params)
		end
		return nil
	end

	players.GetPlayerFromCharacter = function(_, character)
		for _, player in ipairs(players._children) do
			if player.ClassName == "Player" and player.Character == character then
				return player
			end
		end
		return nil
	end

	Services.UserInputService = newService("UserInputService")
	Services.UserInputService.IsKeyDown = function() return false end
	Services.UserInputService.GetMouseLocation = function()
		return Vector2.new(960, 540)
	end
	Services.UserInputService.InputBegan = newSignal("UIS.InputBegan")
	Services.UserInputService.InputChanged = newSignal("UIS.InputChanged")
	Services.UserInputService.InputEnded = newSignal("UIS.InputEnded")
	Services.GuiService = newService("GuiService")
	Services.GuiService.TopbarInset = {
		Min = Vector2.new(0, 0),
		Max = Vector2.new(0, 36),
		Width = 0,
		Height = 36,
	}
	Services.GuiService.GetGuiInset = function()
		return Vector2.new(0, 36), Vector2.new(0, 0)
	end
	Services.CoreGui = newService("CoreGui")
	Services.StarterGui = newService("StarterGui")
	Services.HttpService = newService("HttpService")
	Services.ContextActionService = newService("ContextActionService")
	Services.TextService = newService("TextService")
	Services.SoundService = newService("SoundService")
	Services.ContentProvider = newService("ContentProvider")

	-- cacheado: el hub pide el mismo servicio varias veces y necesita ESTA tabla
	-- (VirtualUser con contador, por ejemplo), no una nueva por llamada.
	game_.GetService = function(_, name)
		local service = Services[name]
		if not service then
			service = newService(name)
			Services[name] = service
		end
		return service
	end
	game_.FindService = game_.GetService
	game_.HttpGet = function(_, url)
		return ""
	end
	game_.IsLoaded = function() return true end
	game_.ServiceAdded = newSignal("game.ServiceAdded")

	-- Mouse: en Roblox es userdata con metatable, y el silent aim vive de
	-- hookear ese __index. Acá se replica igual: props crudos + __index.
	M.mouseProps = {
		Hit = CFrame.new(0, 0, -100),
		Target = nil,
		X = 0,
		Y = 0,
		ViewSizeX = 1920,
		ViewSizeY = 1080,
		Icon = false,
	}
	local props = M.mouseProps
	local mouseMeta = {}
	mouseMeta.__index = function(_, key)
		if key == "Click" then
			return function() end
		end
		if key == "UnitRay" and props.UnitRay == nil then
			return { Origin = Vector3.new(0, 0, 0), Direction = Vector3.new(0, 0, -1) }
		end
		return props[key]
	end
	mouseMeta.__newindex = function(_, key, value)
		props[key] = value
	end
	M.mouseMetatable = mouseMeta
	M.mouse = tag(setmetatable({}, mouseMeta), "Mouse")

	-- contador de clics: los tests leen cuántas veces el triggerbot disparó
	M.clicks = 0
	Services.VirtualUser = newService("VirtualUser")
	Services.VirtualUser.ClickButton1 = function()
		M.clicks += 1
	end
	Services.VirtualUser.ClickButton2 = function()
		M.clicks += 1
	end
	Services.VirtualUser.CaptureController = function() end
	Services.VirtualUser.CaptureFocus = function() end

	return game_, Services
end

M.Services = Services
M.newService = newService

------------------------------------------------------------------------
-- tweens
------------------------------------------------------------------------

local Tween = {}
Tween.__index = Tween
function Tween:Play()
	-- Property tween targets are applied immediately: the stub has no clock, and
	-- a value that only exists "after 0.2s" would never be inspectable.
	for prop, value in pairs(self.target) do
		if self.instance[prop] ~= nil or M.GuiProps[prop] then
			self.instance[prop] = value
		end
	end
	local s = newSignal("Tween.Completed")
	self.Completed = s
	task.delay(self.info.Time or 0, function()
		s:Fire("Completed")
	end)
end
function Tween:Cancel() end
function Tween:Pause() end

function M.installTweenService(services)
	services.TweenService.Create = function(_, inst, info, props)
		return setmetatable({
			instance = inst,
			info = info,
			target = props,
			Completed = newSignal("Tween.Completed"),
		}, Tween)
	end
end

------------------------------------------------------------------------
-- globals the artifact expects
------------------------------------------------------------------------

function M.installGlobals(game_)
	_G.game = game_
	_G.workspace = Services.Workspace
	_G.Game = game_
	_G.Vector2 = Vector2
	_G.Vector3 = Vector3
	_G.CFrame = CFrame
	_G.UDim = UDim
	_G.UDim2 = UDim2
	_G.Color3 = Color3
	_G.NumberSequence = NumberSequence
	_G.ColorSequence = ColorSequence
	_G.TweenInfo = TweenInfo
	_G.Enum = Enum
	_G.Instance = Instance
	_G.typeof = function(v)
		local t = tags[v]
		if t then
			return t
		end
		return rawTypeof(v)
	end
	_G.EnumItem = EnumItem
	_G.RaycastParams = {
		new = function()
			return tag({
				FilterType = Enum.RaycastFilterType.Exclude,
				FilterDescendantsInstances = {},
				IgnoreWater = false,
				CollisionGroup = "Default",
			}, "RaycastParams")
		end,
	}
	_G.Ray = {
		new = function(origin, direction)
			return tag({ Origin = origin, Direction = direction, Unit = direction }, "Ray")
		end,
	}
end

M.Enum = Enum
M.Color3 = Color3
M.UDim2 = UDim2

return M
