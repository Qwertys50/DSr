local Signal = {}
Signal.__index = Signal

local registry = {}

local function createSignal(name)
    local sig = setmetatable({
        _name = name,
        _connections = {}
    }, Signal)
    registry[name] = sig
    return sig
end

function Signal:Connect(callback)
    table.insert(self._connections, callback)
    return {
        Disconnect = function()
            for i, cb in ipairs(self._connections) do
                if cb == callback then
                    table.remove(self._connections, i)
                    break
                end
            end
        end
    }
end

function Signal:Fire(...)
    for _, callback in ipairs(self._connections) do
        task.spawn(callback, ...)
    end
end

setmetatable(Signal, {
    __index = function(_, key)
        if key == "new" then
            return createSignal
        end
        return registry[key]
    end
})
return Signal
