function LoadFind(url)
    local src = game:HttpGet(url)
    return loadstring(src)()
end
local signals = LoadFind("https://raw.githubusercontent.com/Qwertys50/DSr/refs/heads/main/signals")

local types = {
    user = LoadFind("https://raw.githubusercontent.com/Qwertys50/DSr/refs/heads/main/types/user.lua"),
}

local HttpService = game:GetService("HttpService")

local ds_  = {}

local SUPER_PROPERTIES = {
    os = "Windows",
    browser = "Discord Client",
    release_channel = "stable",
    client_version = "1.0.9188",
    os_version = "10.0.22000",
    os_arch = "x64",
    app_arch = "x64",
    system_locale = "en-US",
    has_client_mods = false,
    browser_user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) discord/1.0.9188 Chrome/130.0.6723.191 Electron/33.4.0 Safari/537.36",
    browser_version = "33.4.0",
    os_sdk_version = "22000",
    client_build_number = 387211,
    native_build_number = 61181,
    client_event_source = HttpService:JSONDecode("null"),
}

local function base64Encode(str)
    local b64chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local result = {}
    local i = 1
    while i <= #str do
        local b1 = string.byte(str, i)
        local b2 = string.byte(str, i + 1)
        local b3 = string.byte(str, i + 2)
        i = i + 3

        local c1 = math.floor(b1 / 4)
        local c2 = (b1 % 4) * 16 + (b2 and math.floor(b2 / 16) or 0)
        local c3 = b2 and ((b2 % 16) * 4 + (b3 and math.floor(b3 / 64) or 0)) or 0
        local c4 = b3 and (b3 % 64) or 0

        result[#result + 1] = string.sub(b64chars, c1 + 1, c1 + 1)
        result[#result + 1] = string.sub(b64chars, c2 + 1, c2 + 1)
        result[#result + 1] = b2 and string.sub(b64chars, c3 + 1, c3 + 1) or "="
        result[#result + 1] = b3 and string.sub(b64chars, c4 + 1, c4 + 1) or "="
    end
    return table.concat(result)
end

local X_SUPER_PROPERTIES = base64Encode(HttpService:JSONEncode(SUPER_PROPERTIES))
local last_seq = nil

local function RequestToDiscord(url, token)
    return request({
        Url = "https://discord.com/api/v10"..url,
        Method = "GET",
        Headers = {
            ["Authorization"] = token,
            ["X-Super-Properties"] = X_SUPER_PROPERTIES,
            ["User-Agent"] = SUPER_PROPERTIES.browser_user_agent,
            ["Accept-Language"] = "en-US",
        },
    })
end

function ds_.CheckAccount(token)
    local response = RequestToDiscord("/users/@me", token)
    if type(response) ~= "table" or not response.Success then return false, {} end

    return true, HttpService:JSONDecode(response.Body)
end

function ds_.Connect(token, on_websocket)
    if on_websocket == nil then on_websocket = true end

    local q, info = ds_.CheckAccount(token)
    if not q then warn("Token Invalid") return {error=401} end

    local d = {user = info}

    d.OnMessage = signals.new("onMessage")
    d.Ready = signals.new("ready")
    d.PresensUpdate = signals.new("presensUpdate")
    function d.GetChannels()

        local response = RequestToDiscord("/users/@me/channels", token)
        if type(response) ~= "table" or not response.Success then return false end
        
        local data = HttpService:JSONDecode(response.Body)
        return data
    end

    
    function d.GetMessages(user_id, messages)
        if messages == nil then messages = 50 end

        local response = RequestToDiscord("/channels/"..user_id.."/messages?limit="..tostring(messages), token)
        if type(response) ~= "table" or not response.Success then return {} end

        return HttpService:JSONDecode(response.Body)
    end

    function d.GetInfoUser(user_id)
        local response = RequestToDiscord("/users/"..user_id.."/profile", token)
        if type(response) ~= "table" or not response.Success then return {} end
    
        return HttpService:JSONDecode(response.Body)
    end

    local function generateNonce()
        local discordEpoch = 1420070400000
        local nowMs = math.floor(DateTime.now().UnixTimestampMillis)
        local diff = nowMs - discordEpoch
        
        local high = bit32.rshift(diff, 10)
        local low = bit32.lshift(bit32.band(diff, 0x3FF), 22) + math.random(0, 4194303)
        
        local result = ""
        local h, l = high, low
        while h > 0 or l > 0 do
            local remH = h % 10
            h = math.floor(h / 10)
            local tempL = remH * 4294967296 + l
            local digit = tempL % 10
            l = math.floor(tempL / 10)
            result = tostring(digit) .. result
        end
        
        return result
    end


    function d.SendMessage(user_id, text)
        local payload = {
            mobile_network_type = "unknown",
            content = tostring(text),
            nonce = generateNonce(),
            tts = false,
            flags = 0
        }

        local response = request({
            Url = "https://discord.com/api/v10/channels/" .. tostring(user_id) .. "/messages",
            Method = "POST",
            Headers = {
                ["Authorization"] = token,
                ["Content-Type"] = "application/json",
                ["X-Super-Properties"] = X_SUPER_PROPERTIES,
                ["User-Agent"] = SUPER_PROPERTIES.browser_user_agent,
                ["Accept-Language"] = "en-US",
            },
            Body = HttpService:JSONEncode(payload)
        })

        return response.Body
    end
    
    function d.GetAvatarUserUrl(user_or_id)
        if type(user_or_id) == "table" then

            local user = user_or_id.user
            if not user or not user.id or not user.avatar then return "https://github.com/Qwertys50/DSr/blob/main/images.png?raw=true" end
            return "https://cdn.discordapp.com/avatars/"..user.id.."/"..user.avatar..".png?size=1024"
        end
    
        local response = RequestToDiscord("/users/"..user_or_id.."/profile", token)
        if type(response) ~= "table" or not response.Success then return "" end
    
        local json_ = HttpService:JSONDecode(response.Body)
        local user = json_.user
        if not user or not user.id or not not user.avatar then return "https://github.com/Qwertys50/DSr/blob/main/images.png?raw=true" end
    
        return "https://cdn.discordapp.com/avatars/"..user.id.."/"..user.avatar..".png?size=1024"
    end

    if on_websocket then
        local d__ = LoadFind("https://raw.githubusercontent.com/Qwertys50/DSr/refs/heads/main/discord_webhook_m.lua")
        task.spawn(function() d__.start(token, SUPER_PROPERTIES) end)
    end
    return d
end

function ds_.GetMy(token)

    local response = RequestToDiscord("/v10/users/@me", token)
    if type(response) ~= "table" or not response.Success then return false end

    local data = HttpService:JSONDecode(response.Body)
    return data
end

return ds_
