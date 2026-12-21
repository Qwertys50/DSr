local HttpService = game:GetService("HttpService")

local function LoadFind(url)
    local ok, src = pcall(game.HttpGet, game, url)
    assert(ok, "HttpGet failed: " .. tostring(src))
    local fn, err = loadstring(src)
    assert(fn, err)
    return fn()
end

local signals = LoadFind("https://raw.githubusercontent.com/Qwertys50/DSr/refs/heads/main/signals")
local readySig   = signals.new("ready")
local messageSig = signals.new("onMessage")
local presensUpdate = signals.new("presensUpdate")

local GATEWAY = "wss://gateway.discord.gg/?v=10&encoding=json"

local M = {}

function M.start(token, props)
    props = props or {os = "Windows", browser = "Discord Client", device = ""}
    local seq = nil
    local gen = 0

    local friendIds = {}
    local lastPresence = {}

    local function connect()
        gen += 1
        local my = gen

        local ok, socket = pcall(WebSocket.connect, GATEWAY)
        if not ok then
            warn("WebSocket connect failed:", socket)
            task.delay(5, connect)
            return
        end

        local function send(str) pcall(function() socket:Send(str) end) end
        local function heartbeat()
            send('{"op":1,"d":' .. (seq and tostring(seq) or "null") .. '}')
        end

        socket.OnMessage:Connect(function(raw)
            local okj, data = pcall(HttpService.JSONDecode, HttpService, raw)
            if not okj or type(data) ~= "table" then return end
            if data.s then seq = data.s end

            if data.op == 10 then
                local interval = data.d.heartbeat_interval / 1000
                task.spawn(function()
                    task.wait(interval * math.random())
                    while gen == my do
                        heartbeat()
                        task.wait(interval)
                    end
                end)
                send(HttpService:JSONEncode({
                    op = 2,
                    d = {token = token, capabilities = 8189, properties = props},
                }))
            elseif data.op == 1 then
                heartbeat()
            elseif data.op == 0 then
                if data.t == "READY" then
                    for _, rel in ipairs(data.d.relationships or {}) do
                        if rel.type == 1 then
                            friendIds[rel.id] = true
                        end
                    end
                    readySig:Fire(data.d.user)
                elseif data.t == "MESSAGE_CREATE" then
                    messageSig:Fire(data.d)
                elseif data.t == "PRESENCE_UPDATE" then
                    local d = data.d
                    local uid = d.user and d.user.id
                    if uid and friendIds[uid] then
                        local key = tostring(d.status) .. "|" .. HttpService:JSONEncode(d.activities or {})
                        if lastPresence[uid] ~= key then
                            lastPresence[uid] = key
                            presensUpdate:Fire(d)
                        end
                    end
                end
            elseif data.op == 7 then
                pcall(function() socket:Close() end)
            elseif data.op == 9 then
                warn("Invalid session (op 9). Проверьте токен")
            end
        end)

        socket.OnClose:Connect(function()
            if gen == my then
                task.delay(3, connect)
            end
        end)
    end

    connect()
end

return M
