local HttpService = game:GetService("HttpService")

local function LoadFind(url)
    local ok, src = pcall(game.HttpGet, game, url)
    assert(ok, "HttpGet failed: " .. tostring(src))
    local fn, err = loadstring(src)
    assert(fn, err)
    return fn()
end

local signals = LoadFind("https://raw.githubusercontent.com/Qwertys50/DSr/refs/heads/main/signals")
local readySig      = signals.new("ready")
local messageSig    = signals.new("onMessage")
local presensUpdate = signals.new("presensUpdate")

local GATEWAY = "wss://gateway.discord.gg/?v=10&encoding=json"

local M = {}

local friends = {}       -- [uid] = user_object
local onlineFriends = {} -- [uid] = { user = ..., status = ..., activities = ..., client_status = ... }
local lastPresence = {}  -- [uid] = string_key
local offlineTimers = {} -- [uid] = thread

-- Возвращает актуальную таблицу всех друзей и их текущих статусов
function M.getFriends()
    return onlineFriends
end

function M.start(token, props)
    props = props or {os = "Windows", browser = "Discord Client", device = ""}
    local seq = nil
    local gen = 0

    for _, timer in pairs(offlineTimers) do
        pcall(task.cancel, timer)
    end
    table.clear(offlineTimers)
    table.clear(friends)
    table.clear(onlineFriends)
    table.clear(lastPresence)

    local function makePresenceKey(p)
        local status = tostring(p.status or "offline")
        local act = p.activities and p.activities[1]
        if act then
            return string.format("%s|%s|%s|%s", status, tostring(act.name), tostring(act.details), tostring(act.state))
        end
        return status
    end

    local function applyPresence(uid, p)
        local userObj = p.user or friends[uid]
        local status = p.status or "offline"
        local activities = p.activities or {}
        local clientStatus = p.client_status or {}

        local formatted = {
            user = userObj,
            status = status,
            activities = activities,
            client_status = clientStatus
        }

        onlineFriends[uid] = formatted

        local key = makePresenceKey(formatted)
        if lastPresence[uid] ~= key then
            lastPresence[uid] = key
            presensUpdate:Fire(formatted)
        end
    end

    local function handlePresence(p)
        local uid = (p.user and p.user.id) or p.user_id
        if not uid or not friends[uid] then return end

        local status = p.status or "offline"

        if status == "offline" then
            if offlineTimers[uid] then return end
            -- Ждём 1.5 сек: если это ложный сброс при смене трека, прилетит онлайн-пакет и отменит таймер
            offlineTimers[uid] = task.delay(1.5, function()
                offlineTimers[uid] = nil
                applyPresence(uid, p)
            end)
        else
            if offlineTimers[uid] then
                pcall(task.cancel, offlineTimers[uid])
                offlineTimers[uid] = nil
            end
            applyPresence(uid, p)
        end
    end

    local function connect()
        gen += 1
        local my = gen

        local ok, socket = pcall(WebSocket.connect, GATEWAY)
        if not ok then
            warn("WebSocket connect failed:", socket)
            task.delay(5, connect)
            return
        end

        local function send(str)
            pcall(function() socket:Send(str) end)
        end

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
                    d = {
                        token = token,
                        capabilities = 16381,
                        properties = props
                    },
                }))

            elseif data.op == 1 then
                heartbeat()

            elseif data.op == 0 then
                if data.t == "READY" then
                    -- 1. Собираем всех друзей (type == 1)
                    for _, rel in ipairs(data.d.relationships or {}) do
                        if rel.type == 1 then
                            local u = rel.user or {id = rel.id}
                            friends[u.id] = u
                            onlineFriends[u.id] = {
                                user = u,
                                status = "offline",
                                activities = {},
                                client_status = {}
                            }
                        end
                    end

                    -- 2. Читаем начальные статусы из READY
                    for _, p in ipairs(data.d.presences or {}) do
                        handlePresence(p)
                    end
                    if data.d.merged_presences and data.d.merged_presences.friends then
                        for _, p in ipairs(data.d.merged_presences.friends) do
                            handlePresence(p)
                        end
                    end

                    -- 3. Подписываемся на общие серверы для получения остальных статусов
                    for _, guild in ipairs(data.d.guilds or {}) do
                        if guild.id then
                            send(HttpService:JSONEncode({
                                op = 14,
                                d = {
                                    guild_id = guild.id,
                                    typing = true,
                                    threads = true,
                                    activities = true,
                                    members = {}
                                }
                            }))
                        end
                    end

                    readySig:Fire(data.d.user)

                elseif data.t == "READY_SUPPLEMENTAL" then
                    -- Основной список онлайн-друзей в клиентском Gateway приходит здесь
                    if data.d.merged_presences then
                        for _, p in ipairs(data.d.merged_presences.friends or {}) do
                            handlePresence(p)
                        end
                        for _, guildPresences in ipairs(data.d.merged_presences.guilds or {}) do
                            for _, p in ipairs(guildPresences) do
                                handlePresence(p)
                            end
                        end
                    end

                elseif data.t == "GUILD_MEMBER_LIST_UPDATE" then
                    -- Статусы участников, пришедшие после отправки op: 14
                    for _, opItem in ipairs(data.d.ops or {}) do
                        if opItem.items then
                            for _, item in ipairs(opItem.items) do
                                if item.member and item.member.presence then
                                    handlePresence(item.member.presence)
                                end
                            end
                        end
                    end

                elseif data.t == "PRESENCE_UPDATE" then
                    handlePresence(data.d)

                elseif data.t == "MESSAGE_CREATE" then
                    messageSig:Fire(data.d)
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
