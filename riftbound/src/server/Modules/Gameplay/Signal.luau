--[[
	Signal
	Tiny synchronous-safe signal used by gameplay services to publish events to each other
	(EnemyService.Killed, BossService.Defeated, ...). Handlers run in their own thread so a
	yielding or erroring handler never blocks the publisher.

	local s = Signal.new()
	local conn = s:Connect(function(...) end)  -- conn:Disconnect()
	s:Fire(...)
]]

local Signal = {}
Signal.__index = Signal

export type Connection = { Connected: boolean, Disconnect: (self: Connection) -> () }

function Signal.new()
	local self = setmetatable({}, Signal)
	self._handlers = {} :: { any }
	return self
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

function Signal:Fire(...: any)
	-- Copy so handlers can disconnect while iterating.
	local list = table.clone(self._handlers)
	for _, conn in ipairs(list) do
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

function Signal:DisconnectAll()
	for _, conn in ipairs(self._handlers) do
		conn.Connected = false
	end
	table.clear(self._handlers)
end

return Signal
