local ds_ = loadstring(game:HttpGet("https://raw.githubusercontent.com/Qwertys50/DSr/refs/heads/main/lib.lua"))()

local TOKEN = ""
local ds = ds_.Connect(TOKEN)
if ds.error then return end 

local online_friends = {}
local function PhotoTo(url, user)
    local localName = user..".png"
    writefile(localName, game:HttpGet(url))
    return getcustomasset(localName)
end

local a = loadstring(game:HttpGet("https://raw.githubusercontent.com/Qwertys50/DSr/refs/heads/main/ds_gui"))()

local messages_ = {}
local current_messages = {}

local function parseDMChannels(data)
    local result = {}

    for _, ch in ipairs(data) do
        if ch.type == 1 then
            local recips = ch.recipients or {}
            if #recips == 1 then
                table.insert(result, {
                    channel_id = ch.id,
                    user = recips[1],
                    last_message_id = ch.last_message_id,
                    recipients = ch.recipients
                })
            end
        end
    end

    table.sort(result, function(a, b)
        return (a.last_message_id or "") > (b.last_message_id or "")
    end)

    return result
end


local all_contacts = {}
local currentIDUserCh = nil
local currentIDUser = nil
local prev_author_id = nil

local prev_author_id = nil

ds.Ready:Connect(function(user)

    local list = parseDMChannels(ds.GetChannels())

    local contacts = {}
    local remaining = #list

    for idx, i in ipairs(list) do
        task.spawn(function()

            local info_avatar = {}
            if i.user.avatar then
                info_avatar = {id = i.user.id, avatar = i.user.avatar}
            end

            contacts[idx] = {
                Username = i.user.global_name,
                Avatar = PhotoTo(ds.GetAvatarUserUrl({user = info_avatar}), i.user.id),
                IdCh = i.channel_id,
                Id = i.user.id
            }
            remaining -= 1
        end)
    end

    while remaining > 0 do
        task.wait()
    end

    for idx = 1, #list do

        local _s = a.createContact(contacts[idx])
        all_contacts[contacts[idx].IdCh] = _s

        _s.Frame.Button.MouseButton1Click:Connect(function()
            a.showPanel(a.ScreenGui.Window.Chat)

            if currentIDUserCh == contacts[idx].IdCh then return end

            currentIDUserCh = contacts[idx].IdCh
            currentIDUser = contacts[idx].Id

            local msgs = messages_[currentIDUserCh]

            for _, i in (current_messages) do
                i:Destroy()
            end
            current_messages = {}

            if not msgs then
                msgs = ds.GetMessages(currentIDUserCh)
                messages_[currentIDUserCh] = msgs
            end

            local n = #msgs
            for i = 1, math.floor(n / 2) do
                msgs[i], msgs[n - i + 1] = msgs[n - i + 1], msgs[i]
            end

            prev_author_id = nil

            for _, i in msgs do
                local info_avatar = {}
                if i.author.avatar then
                    info_avatar = {id = i.author.id, avatar = i.author.avatar}
                end

                if i.content and #i.content > 0 then
                    local msg__ = a.createMessage({
                        Username = i.author.global_name,
                        Text = i.content,
                        Time = i.timestamp,
                        Avatar = PhotoTo(
                            ds.GetAvatarUserUrl({user = info_avatar}),
                            i.author.id
                        )
                    })

                    table.insert(current_messages, msg__)

                    if prev_author_id == i.author.id then
                        msg__.Header:Destroy()
                        msg__.Avatar:Destroy()

                        task.spawn(function()
                            while task.wait() and msg__.Text.Position.Y.Offset ~= 0 do
                                msg__.Text.Position = UDim2.new(0, 45, 0, 0)
                            end
                        end)
                    end

                    prev_author_id = i.author.id
                end
            end

        end)

    end
end)


ds.PresensUpdate:Connect(function(s)
    if s.status ~= "offline" then

        if online_friends[s.user.id] then return end
        online_friends[s.user.id] = "waiting"
        local status_text = "Do not disturb"

        if s.status == "Online" then status_text = "Online" end

        for _, i in s.activities do
            if i.type == 4 then
                status_text = i.state
            end
        end
        local user_info = ds.GetInfoUser(s.user.id)
        if not user_info.user then

            while task.wait(1) and not user_info.user do
                user_info = ds.GetInfoUser(s.user.id)
            end
        end

        online_friends[s.user.id] = a.createWelcomeMessage({
            Username = user_info.user.global_name, 
            Text = status_text, 
            Avatar=PhotoTo(ds.GetAvatarUserUrl(user_info), s.user.id)
        })

        local a__ = 0
        for _, _ in online_friends do
            a__ += 1
        end a.setOnlineCount(a__)
    else

        if online_friends[s.user.id] then
            online_friends[s.user.id]:Destroy()
            online_friends[s.user.id] = nil
        end
    end 
end)

ds.OnMessage:Connect(function(msg)

    if msg.channel_id == currentIDUserCh then

        local info_avatar = {}
        if msg.author.avatar then
            info_avatar = {id = msg.author.id, avatar = msg.author.avatar}
        end

        if msg.content and #msg.content > 0 then

            local msg__ = a.createMessage({
                Username = msg.author.global_name,
                Text = msg.content,
                Time = msg.timestamp,
                Avatar = PhotoTo(
                    ds.GetAvatarUserUrl({user = info_avatar}),
                    msg.author.id
                )
            })

            if prev_author_id == msg.author.id then
                msg__.Header:Destroy()
                msg__.Avatar:Destroy()

                task.spawn(function()
                    while task.wait() and msg__.Text.Position.Y.Offset ~= 0 do
                        msg__.Text.Position = UDim2.new(0, 45, 0, 0)
                    end
                end)
            end

            prev_author_id = msg.author.id
        end

    end
end)

a.Sender.btn.MouseButton1Click:Connect(function()
    ds.SendMessage(currentIDUserCh, a.Sender.input.Text)
end)
