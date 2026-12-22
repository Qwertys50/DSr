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
    local current = nil

    -- закрываем сокет прошлого запуска, чтобы события не двоились
    local env = getgenv()
    if env.__DSR_STOP then env.__DSR_STOP() end
    env.__DSR_STOP = function()
        gen = -1
        if current then pcall(function() current:Close() end) end
    end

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
        local userObj = friends[uid] or p.user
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

    local BATCH = 50
    local stamp = 0      -- номер живого обновления
    local liveStamp = {} -- [uid] = номер последнего PRESENCE_UPDATE

    -- Разбирает список в своём потоке и порциями отдаёт кадр игре.
    -- Живые обновления, пришедшие позже, старыми данными не затираются.
    local function processSnapshot(list, my)
        local started = stamp
        task.spawn(function()
            for i, p in ipairs(list) do
                if gen ~= my then return end
                local uid = (p.user and p.user.id) or p.user_id
                if uid and (liveStamp[uid] or 0) <= started then
                    handlePresence(p)
                end
                if i % BATCH == 0 then task.wait() end
            end
        end)
    end

    -- Подписки на серверы идут с паузой: у шлюза есть лимит на отправку
    local function subscribeGuilds(guilds, send, my)
        task.spawn(function()
            for _, guild in ipairs(guilds) do
                if gen ~= my then return end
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
                    task.wait(0.6)
                end
            end
        end)
    end

    local function connect()
        if gen < 0 then return end
        gen += 1
        local my = gen

        local ok, socket = pcall(WebSocket.connect, GATEWAY)
        if not ok then
            warn("WebSocket connect failed:", socket)
            task.delay(5, connect)
            return
        end

        current = socket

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
                    -- Discord может прислать пользователей отдельным списком
                    local users = {}
                    for _, u in ipairs(data.d.users or {}) do
                        users[u.id] = u
                    end

                    -- 1. Собираем всех друзей (type == 1)
                    for _, rel in ipairs(data.d.relationships or {}) do
                        if rel.type == 1 then
                            local uid = rel.user_id or rel.id
                            local u = rel.user or users[uid] or {id = uid}
                            friends[u.id] = u
                            onlineFriends[u.id] = {
                                user = u,
                                status = "offline",
                                activities = {},
                                client_status = {}
                            }
                        end
                    end

                    -- 2. Сразу сообщаем о готовности, контакты грузятся параллельно
                    readySig:Fire(data.d.user)

                    -- 3. Начальные статусы
                    processSnapshot(data.d.presences or {}, my)
                    if data.d.merged_presences then
                        processSnapshot(data.d.merged_presences.friends or {}, my)
                    end

                    -- 4. Подписки на общие серверы
                    subscribeGuilds(data.d.guilds or {}, send, my)

                elseif data.t == "READY_SUPPLEMENTAL" then
                    -- Основной список онлайн-друзей в клиентском Gateway приходит здесь
                    local merged = data.d.merged_presences
                    if merged then
                        local all = {}
                        for _, p in ipairs(merged.friends or {}) do
                            table.insert(all, p)
                        end
                        for _, guildPresences in ipairs(merged.guilds or {}) do
                            for _, p in ipairs(guildPresences) do
                                table.insert(all, p)
                            end
                        end
                        processSnapshot(all, my)
                    end

                elseif data.t == "GUILD_MEMBER_LIST_UPDATE" then
                    -- Статусы участников, пришедшие после отправки op: 14
                    local all = {}
                    for _, opItem in ipairs(data.d.ops or {}) do
                        for _, item in ipairs(opItem.items or {}) do
                            if item.member and item.member.presence then
                                table.insert(all, item.member.presence)
                            end
                        end
                    end
                    processSnapshot(all, my)

                elseif data.t == "PRESENCE_UPDATE" then
                    local uid = (data.d.user and data.d.user.id) or data.d.user_id
                    if uid then
                        stamp += 1
                        liveStamp[uid] = stamp
                    end
                    handlePresence(data.d)

                elseif data.t == "MESSAGE_CREATE" then
                    messageSig:Fire(data.d)
                end

            elseif data.op == 7 then
                pcall(function() socket:Close() end)

            elseif data.op == 9 then
                warn("Invalid session (op 9), переподключаюсь")
                seq = nil
                pcall(function() socket:Close() end)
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
