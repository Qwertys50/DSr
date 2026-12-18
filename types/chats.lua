type ChannelRecipient = {
    channel_id: string,
    user_id: string,
    username: string?,
    global_name: string?,
    avatar: string?,
    discriminator: string?,
    public_flags: number?,
    is_bot: boolean?,
    is_system: boolean?,
    guild_tag: string?,
    guild_badge: string?,
}

type Channel = {
    id: string,
    type: number?,
    last_message_id: string?,
    flags: number?,
    recipient_flags: number?,
    last_pin_timestamp: string?,
    name: string?,
    icon: string?,
    owner_id: string?,
    blocked_user_warning_dismissed: boolean?,
    recipients: { ChannelRecipient }?,
}

return Channel,
