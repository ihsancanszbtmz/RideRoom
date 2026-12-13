extends Node
## Monthly subscriptions through Google Play.
## On Android the SKBilling bridge (addons/sk_billing, source in tools/android-billing)
## talks to Play Billing; elsewhere a test backend fakes the purchase sheet.
## The active tier is stored in Profile (Profile.sub(), Profile.no_ads(), ...).
##
## Play Console: create three subscriptions with these product ids, one monthly
## auto-renewing base plan each (prices are set there: 50 / 100 / 150 TL).

signal changed                       # prices or the active tier changed
signal purchase_done(tier: int)
signal purchase_failed(message: String)

const SINGLETON := "SKBilling"
const PRODUCTS := ["sk_reklamsiz", "sk_komutan", "sk_sinir_beyi"]   # tier 1, 2, 3
const NAMES := ["Reklamsız", "Yıldızlı Komutan", "Sınır Beyi"]
const FALLBACK_PRICES := ["50 TL / ay", "100 TL / ay", "150 TL / ay"]
const RESULT_CANCELED := 1

var backend := "mock"
var connected := false
var prices := {}        # tier -> price text from Google Play
var mock_seconds := 1.2
var _plugin: Object
var _tokens := {}       # product id -> purchase token of an active subscription
var _queries := 0       # queryPurchases calls still unanswered
var _overlay: CanvasLayer


func _ready() -> void:
	if OS.has_feature("android") and Engine.has_singleton(SINGLETON):
		backend = "play"
		_plugin = Engine.get_singleton(SINGLETON)
		_plugin.connect("connected", _on_connected)
		_plugin.connect("connect_error", _on_connect_error)
		_plugin.connect("products", _on_products)
		_plugin.connect("purchases", _on_purchases)
		_plugin.connect("purchase_error", _on_purchase_error)
		_plugin.connect("acknowledged", _on_acknowledged)
		_plugin.start()
	Analytics.log_event("billing_backend", {"backend": backend})


func tier_of(product: String) -> int:
	return PRODUCTS.find(product) + 1


func price(tier: int) -> String:
	return String(prices.get(tier, FALLBACK_PRICES[tier - 1]))


## Re-reads the active subscriptions (e.g. "Satın alımları geri yükle").
func refresh() -> void:
	if _plugin:
		if connected:
			_query()
		else:
			_plugin.start()


## Opens Google Play's purchase sheet for a tier. A current subscription is
## replaced (upgrade or downgrade) instead of stacking a second one.
func subscribe(tier: int) -> void:
	Analytics.log_event("subscribe_started", {"tier": tier})
	if _plugin:
		if not connected:
			purchase_failed.emit("Google Play'e bağlanılamadı. İnternet bağlantını kontrol et.")
			_plugin.start()
			return
		var old := ""
		for p in _tokens:
			old = _tokens[p]
		var code: int = _plugin.purchase(PRODUCTS[tier - 1], old)
		if code != 0:
			purchase_failed.emit("Satın alma başlatılamadı (kod %d). Biraz sonra tekrar dene." % code)
	else:
		_show_mock(tier)


## Google Play's own page, where the subscription is changed or cancelled.
func manage() -> void:
	if _plugin:
		var cur := Profile.sub()
		_plugin.openSubscriptions(PRODUCTS[cur - 1] if cur > 0 else "")
	else:
		Profile.set_sub(0)   # test backend: "cancel"
		changed.emit()


# ------------------------------------------------------------------ Play

func _on_connected() -> void:
	connected = true
	_plugin.queryProducts(",".join(PRODUCTS))
	_query()


func _query() -> void:
	_queries += 1
	_plugin.queryPurchases()


func _on_connect_error(code: int, msg: String) -> void:
	connected = false
	Analytics.log_event("billing_error", {"code": code, "msg": msg})


func _on_products(json: String) -> void:
	var arr: Variant = JSON.parse_string(json)
	if arr is Array:
		for o in arr:
			var t := tier_of(String(o.get("id", "")))
			if t > 0 and String(o.get("price", "")) != "":
				prices[t] = "%s / ay" % o["price"]
	changed.emit()


## Every report of the subscriptions the account holds: the answer to
## queryPurchases (the whole list, which decides the tier) or a finished
## purchase (only the new one: acknowledged, then the whole list is read back).
func _on_purchases(json: String) -> void:
	var arr: Variant = JSON.parse_string(json)
	if not arr is Array:
		return
	var is_query := _queries > 0
	_queries = maxi(0, _queries - 1)
	var best := 0
	var fresh := {}
	for o in arr:
		if int(o.get("state", 0)) != 1:   # 2 = pending payment: no perks yet
			continue
		for p in o.get("products", []):
			var t := tier_of(String(p))
			if t <= 0:
				continue
			best = maxi(best, t)
			fresh[String(p)] = String(o.get("token", ""))
			# Play refunds a purchase that is not acknowledged within three days
			if not bool(o.get("ack", false)):
				_plugin.acknowledge(String(o.get("token", "")))
	if not is_query:
		_query()
		return
	var was := Profile.sub()
	_tokens = fresh
	Profile.set_sub(best)
	if best > was:
		purchase_done.emit(best)
	changed.emit()


func _on_purchase_error(code: int, msg: String) -> void:
	if code == RESULT_CANCELED:
		return
	Analytics.log_event("billing_error", {"code": code, "msg": msg})
	purchase_failed.emit("Satın alma tamamlanamadı (kod %d)." % code)


func _on_acknowledged(_token: String, code: int) -> void:
	if code != 0:
		Analytics.log_event("billing_ack_failed", {"code": code})


# ------------------------------------------------------------------ test backend

func _show_mock(tier: int) -> void:
	if _overlay:
		return
	_overlay = CanvasLayer.new()
	_overlay.layer = 120
	_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(bg)
	var l := Label.new()
	l.text = "TEST SATIN ALMA\n%s · %s\n(Google Play'de gerçek ödeme ekranı açılır)" % [NAMES[tier - 1], price(tier)]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.add_theme_font_size_override("font_size", 30)
	_overlay.add_child(l)
	get_tree().root.add_child(_overlay)
	await get_tree().create_timer(mock_seconds, true, false, true).timeout
	_overlay.queue_free()
	_overlay = null
	var was := Profile.sub()
	Profile.set_sub(tier)
	if tier > was:
		purchase_done.emit(tier)
	changed.emit()
