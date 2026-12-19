function LoadFind(url)
    local src = game:HttpGet(url)
    loadstring(src)()   -- BUG: result not returned
end

local HttpService = game:GetService("HttpService")

local signals =  LoadFind("https://raw.githubusercontent.com/Qwertys50/DSr/refs/heads/main/signal.lua")

signals.new("ready")
signals.new("onMessage")

local last_seq = nil

local function startHeartbeat(socket, interval)
    task.spawn(function()
        task.wait(interval * 0.5)
        while socket do
            local ok = pcall(function()
                socket:Send(HttpService:JSONEncode({
                    op = 1,
                    d = last_seq or HttpService:JSONDecode("null")
                }))
            end)
            if not ok then
                break
            end
            task.wait(interval)
        end
    end)
end

local function onMessage(socket, message, token)
    local ok, data = pcall(function()
        return HttpService:JSONDecode(message)
    end)
    if not ok then
        return
    end

    if data.s then
        last_seq = data.s
    end

    local op = data.op

    if op == 10 then
        local interval = data.d.heartbeat_interval / 1000
        startHeartbeat(socket, interval)

        local payload = {
            op = 2,
            d = {
                token = TOKEN,
                capabilities = 8189,
                properties = {
                    os = "Windows",
                    browser = "Discord Client",
                    device = "",
                },
            },
        }

        local encoded = HttpService:JSONEncode(payload)
        socket:Send(encoded)

    elseif op == 0 then
        if data.t == "READY" then
            signals.ready:Fire(data.d.user)
        elseif data.t == "MESSAGE_CREATE" then
            local msg = data.d
            signals.onMessage:Fire(data.d)
        end

    elseif op == 9 then
        warn("Invalid Session (op: 9) — проверьте токен")
    end
end

return {
    start = function(token)
        local gatewayUrl = "wss://gateway.discord.gg/?v=10&encoding=json"

        local socket = WebSocket.connect(gatewayUrl)
        socket.OnMessage:Connect(function(message)
            onMessage(socket, message, token)
        end)
    end
}
