--[[
	NovaUI.Core.Signal — emisor de eventos propio.

	Por qué no BindableEvent: BindableEvent no se puede desconectar de forma
	agrupada, no expone cuántos listeners tiene y filtra los argumentos por
	valor. Un signal Lua puro cuesta menos y se integra al ciclo de vida.

	local s = Signal.new()
	local conn = s:Connect(function(x) print(x) end)
	s:Fire(1)
	conn:Disconnect()

	s:DisconnectAll()   -- se llama en Destroy
	s:Wait()            -- bloquea hasta el próximo Fire
]]

local Signal = {}
Signal.__index = Signal

local Connection = {}
Connection.__index = Connection

function Connection:Disconnect()
	if self.connected then
		self.connected = false
		self.signal._listeners[self] = nil
		self.signal._count -= 1
	end
end

function Connection:IsConnected(): boolean
	return self.connected
end

function Signal.new()
	return setmetatable({
		_listeners = {},
		_count = 0,
	}, Signal)
end

-- Connect acepta (fn) o (fn, owner) donde owner es cualquier objeto con
-- :TrackConnection() — así un componente limpia sus propias conexiones.
function Signal:Connect(fn: (...any) -> ())
	assert(type(fn) == "function", "Signal:Connect espera una función")

	local conn = setmetatable({
		signal = self,
		fn = fn,
		connected = true,
	}, Connection)

	self._listeners[conn] = true
	self._count += 1

	return conn
end

function Signal:Once(fn: (...any) -> ())
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal:Fire(...)
	-- copia: un listener que se desconecte durante el Fire no debe romper
	-- la iteración, y uno que se conecte no debe ejecutarse en el mismo Fire
	local snapshot = {}
	for conn in pairs(self._listeners) do
		if conn.connected then
			table.insert(snapshot, conn)
		end
	end

	for _, conn in ipairs(snapshot) do
		if conn.connected then
			-- pcall por listener: uno roto no puede matar el resto
			local ok, err = pcall(conn.fn, ...)
			if not ok then
				warn("[NOVA] error en listener:", err)
			end
		end
	end
end

function Signal:Wait(): ...any
	local thread = coroutine.running()
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal:ListenerCount(): number
	return self._count
end

function Signal:DisconnectAll()
	for conn in pairs(self._listeners) do
		conn.connected = false
	end
	self._listeners = {}
	self._count = 0
end

function Signal:Destroy()
	self:DisconnectAll()
end

return Signal
