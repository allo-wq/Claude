--[[
	UI/Signal — tiny client-side signal (same API as the server Modules/Gameplay/Signal).

	Signal.new() -> signal
	signal:Connect(fn) -> connection {Connected: boolean, Disconnect(self)}
	signal:Once(fn) -> connection
	signal:Fire(...)            handlers run in their own thread (task.spawn); errors are caught
	signal:Wait() -> ...        yields until the next Fire
	signal:DisconnectAll()
	signal:Destroy()            alias of DisconnectAll
]]

local Signal = {}
Signal.__index = Signal

export type Connection = {
	Connected: boolean,
	Disconnect: (Connection) -> (),
}

function Signal.new()
	return setmetatable({ _handlers = {} :: { any } }, Signal)
end

function Signal:Connect(fn: (...any) -> ())
	local handlers = self._handlers
	local conn = { Connected = true, _fn = fn }
	function conn.Disconnect(c)
		if not c.Connected then
			return
		end
		c.Connected = false
		local i = table.find(handlers, c)
		if i then
			table.remove(handlers, i)
		end
	end
	table.insert(handlers, conn)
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
	for _, conn in ipairs(table.clone(self._handlers)) do
		if conn.Connected then
			task.spawn(function(...)
				local ok, err = pcall(conn._fn, ...)
				if not ok then
					warn("[Signal] handler error: " .. tostring(err))
				end
			end, ...)
		end
	end
end

function Signal:Wait()
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal:DisconnectAll()
	for _, conn in ipairs(self._handlers) do
		conn.Connected = false
	end
	table.clear(self._handlers)
end

function Signal:Destroy()
	self:DisconnectAll()
end

return Signal
