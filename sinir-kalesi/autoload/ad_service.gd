extends Node
## Ödüllü reklam katmanı. Oyun kodu yalnızca bu arayüzü kullanır:
##   AdService.can_show(placement) -> bool
##   AdService.show_rewarded(placement, on_reward: Callable)
## Arka uç: Android'de AdMob eklentisi (Poing) bulunursa gerçek reklam, aksi halde test (mock) reklamı.
## Günlük tavanlar Profile içinde tutulur ve kaydedilir.

signal ad_started(placement: String)
signal ad_closed(placement: String, rewarded: bool)

const ADMOB_SINGLETON := "PoingGodotAdMob"
const AdMobBackend := preload("res://autoload/ads/admob_backend.gd")

var mock_seconds := 3.0  # testlerde kısaltılabilir
var interstitial_mock_seconds := 2.0
var backend := "mock"
var showing := false
var _admob: AdMobBackend
var _overlay: CanvasLayer


func _ready() -> void:
	if OS.has_feature("android") and Engine.has_singleton(ADMOB_SINGLETON):
		backend = "admob"
		_admob = AdMobBackend.new(self)
		_admob.start()
	Analytics.log_event("ad_backend", {"backend": backend})


## Reklam şu an gösterilebilir mi (yüklenmiş mi)? Sınırdan bağımsız.
func is_loaded() -> bool:
	return _admob.is_ready() if _admob else true


func privacy_options_required() -> bool:
	return _admob != null and _admob.privacy_options_required()


func show_privacy_options() -> void:
	if _admob:
		_admob.show_privacy_options()


func can_show(placement: String) -> bool:
	return not showing and is_loaded() and Profile.ads_left(placement) > 0


func show_rewarded(placement: String, on_reward: Callable) -> void:
	if not can_show(placement):
		Analytics.log_event("ad_failed", {"placement": placement, "reason": "unavailable"})
		ad_closed.emit.call_deferred(placement, false)  # bekleyen await'ler takılmasın
		return
	showing = true
	Analytics.log_event("ad_started", {"placement": placement})
	ad_started.emit(placement)
	if _admob:
		_admob.show(func(rewarded: bool): _finish(placement, rewarded, on_reward))
	else:
		_show_mock(placement, on_reward)


## Bölüm sonu geçiş reklamı. Reklamsız saat açıksa ya da reklam hazır değilse
## on_done hemen çağrılır. Oyun akışını hiçbir zaman kilitlemez.
func show_interstitial(on_done: Callable) -> void:
	if showing or Profile.is_adfree():
		on_done.call_deferred()
		return
	showing = true
	Analytics.log_event("interstitial_started")
	var done := func():
		showing = false
		if _overlay:
			_overlay.queue_free()
			_overlay = null
		on_done.call()
	if _admob:
		_admob.show_interstitial(done)
	else:
		_show_mock_overlay("TEST GEÇİŞ REKLAMI", interstitial_mock_seconds, done)


func _finish(placement: String, rewarded: bool, on_reward: Callable) -> void:
	showing = false
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	if rewarded:
		Profile.record_ad(placement)
		Analytics.log_event("ad_rewarded", {"placement": placement})
		on_reward.call()
	ad_closed.emit(placement, rewarded)


# --- Test reklamı (gerçek reklam SDK'sı bağlanana kadar) ------------------------

func _show_mock(placement: String, on_reward: Callable) -> void:
	_show_mock_overlay("TEST REKLAMI", mock_seconds, func(): _finish(placement, true, on_reward))


func _show_mock_overlay(title: String, secs: float, done: Callable) -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 100
	add_child(_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.04, 0.03, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(bg)
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_color_override("font_color", Color("#e9dcc0"))
	bg.add_child(label)
	var remaining := secs
	while remaining > 0.0 and is_instance_valid(label):
		label.text = "%s\n\n%d\n\n(geliştirme sürümü: gerçek reklam yerine)" % [title, int(ceil(remaining))]
		await get_tree().create_timer(0.25, true, false, true).timeout
		remaining -= 0.25
	done.call()
