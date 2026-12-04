--[[
	ESP.Input — keybinds globales.

	Un solo dispatcher: escucha InputBegan y reparte a los binds registrados.
	También sirve para capturar la próxima tecla (rebind en el panel).

	No dispara si hay un TextBox focalizado o si el evento ya fue
	consumido por la GUI (gameProcessedEvent).
]]

local UserInputService = game:GetService("UserInputService")

local Input = {}
Input.__index = Input

function Input.new(ctx)
	local self = setmetatable({}, Input)

	self.ctx = ctx
	self.config = ctx.config
	self.binds = {}
	self.capturing = nil
	self.connection = nil

	return self
end

function Input:Bind(keyCode, callback)
	if keyCode == nil then
		return
	end
	self.binds[keyCode] = callback
end

function Input:Unbind(keyCode)
	if keyCode == nil then
		return
	end
	self.binds[keyCode] = nil
end

--[[
	Captura la próxima tecla y la pasa a callback(keyCode).
	Mientras está capturando no se disparan los binds.
]]
function Input:Capture(callback)
	self.capturing = callback
end

function Input:IsCapturing()
	return self.capturing ~= nil
end

function Input:onInputBegan(input, processed)
	if self.capturing then
		local capture = self.capturing
		self.capturing = nil
		if not processed then
			capture(input.KeyCode)
		end
		return
	end

	if processed then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end

	local callback = self.binds[input.KeyCode]
	if callback then
		callback()
	end
end

function Input:Start()
	if self.connection then
		return
	end
	self.connection = UserInputService.InputBegan:Connect(function(input, processed)
		self:onInputBegan(input, processed)
	end)
end

function Input:Stop()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
end

return Input
