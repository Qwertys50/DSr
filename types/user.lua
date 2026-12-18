type AvatarDecorationData = {
	asset: string,
	sku_id: string,
	expires_at: string?,
}

type Nameplate = {
	sku_id: string,
	asset: string,
	label: string,
	palette: string,
}

type Collectibles = {
	nameplate: Nameplate?,
}

type GuildIdentity = {
	identity_guild_id: string?,
	identity_enabled: boolean?,
	tag: string?,
	badge: string?,
}

type StoreCountry = {
	country: string,
	set_at: number?,
	is_locked: boolean,
}

type TypingEmoji = {
	custom_emoji_id: string,
	animated: boolean,
}

type TypingIndicatorStyle = {
	emojis: { TypingEmoji },
	animation: number,
	typing_suggestion: number,
}

type User = {
	id: string,
	username: string,
	discriminator: string,
	avatar: string?,
	global_name: string?,
	bot: boolean?,
	system: boolean?,
	mfa_enabled: boolean?,
	banner: string?,
	accent_color: number?,
	locale: string?,
	verified: boolean?,
	email: string?,
	flags: number?,
	premium_type: number?,
	public_flags: number?,
	avatar_decoration_data: AvatarDecorationData?,
	collectibles: Collectibles?,
	primary_guild: GuildIdentity?,
	clan: GuildIdentity?,
	display_name_styles: any?,
	banner_color: string?,
	phone: string?,
	nsfw_allowed: boolean?,
	premium_usage_flags: number?,
	linked_users: { any }?,
	purchased_flags: number?,
	bio: string?,
	authenticator_types: { any }?,
	age_verification_status: number?,
	store_country: StoreCountry?,
	typing_indicator_style: TypingIndicatorStyle?,
}

return User
