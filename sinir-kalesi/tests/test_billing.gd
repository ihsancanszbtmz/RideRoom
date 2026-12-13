extends RefCounted
## Subscriptions: tiers, perks and the offline grace period.

var t


func test_subscription_perks() -> void:
	var keep_tier := Profile.sub_tier
	var keep_seen := Profile.sub_seen
	Profile.sub_tier = 0
	t.check(not Profile.no_ads() or Profile.is_adfree(), "no subscription: level-end ads stay")
	t.check(not Profile.star_heroes() and not Profile.free_boost() and not Profile.free_speed(), "no perks without a subscription")
	Profile.sub_tier = 1
	Profile.sub_seen = Time.get_unix_time_from_system()
	t.check(Profile.no_ads() and Profile.free_speed(), "tier 1: no ads, free 2x")
	t.check(not Profile.star_heroes() and not Profile.free_boost(), "tier 1: no starred commanders, boost needs an ad")
	Profile.sub_tier = 2
	t.check(Profile.star_heroes() and not Profile.free_boost(), "tier 2: starred commanders")
	Profile.sub_tier = 3
	t.check(Profile.star_heroes() and Profile.free_boost() and Profile.no_ads(), "tier 3: everything")
	Profile.sub_seen = Time.get_unix_time_from_system() - Profile.SUB_GRACE - 10.0
	t.eq(Profile.sub(), 0, "not confirmed by Google Play for days: perks pause")
	Profile.sub_tier = keep_tier
	Profile.sub_seen = keep_seen


func test_billing_products() -> void:
	t.eq(Billing.PRODUCTS.size(), 3, "three subscription products")
	t.eq(Billing.tier_of("sk_sinir_beyi"), 3, "product -> tier")
	t.eq(Billing.tier_of("unknown"), 0, "unknown product is no tier")
	t.check(Billing.price(1).contains("50"), "fallback prices shown off Google Play")
