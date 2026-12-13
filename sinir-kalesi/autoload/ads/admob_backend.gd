extends RefCounted
## AdMob ödüllü reklam arka ucu (Poing Studios godot-admob-plugin v5.1, MIT).
## Akış: UMP onayı -> SDK başlat -> ödüllü reklamı önceden yükle -> göster -> kapanınca yenisini yükle.
## Yalnızca Android'de ve eklenti singleton'ı varsa kullanılır (ad_service.gd seçer).

signal ready_changed(ready: bool)

## Google'ın resmi TEST kimlikleri. Yayından önce AdMob panelindeki gerçek kimliklerle değiştirilecek
## (gerçek kimlikle kendi reklamına tıklamak hesabın kapatılmasına yol açabilir).
const TEST_REWARDED_UNIT := "ca-app-pub-3940256099942544/5224354917"
const TEST_INTERSTITIAL_UNIT := "ca-app-pub-3940256099942544/1033173712"
const RETRY_SECONDS := [5.0, 15.0, 30.0, 60.0]

var rewarded_unit := TEST_REWARDED_UNIT
var interstitial_unit := TEST_INTERSTITIAL_UNIT
var _inter: InterstitialAd
var _inter_loading := false
var _inter_retry := 0
var initialized := false
var _ad: RewardedAd
var _loading := false
var _retry := 0
var _host: Node  # zamanlayıcılar için


func _init(host: Node) -> void:
	_host = host


func start() -> void:
	var params := ConsentRequestParameters.new()
	UserMessagingPlatform.consent_information.update(params, _on_consent_info_ok, _on_consent_info_failed)


func _on_consent_info_ok() -> void:
	var info := UserMessagingPlatform.consent_information
	if info.get_consent_status() == ConsentInformation.ConsentStatus.REQUIRED and info.get_is_consent_form_available():
		UserMessagingPlatform.load_consent_form(
			func(form: ConsentForm): form.show(func(_err: FormError): _initialize_sdk()),
			func(_err: FormError): _initialize_sdk())
	else:
		_initialize_sdk()


func _on_consent_info_failed(_err: FormError) -> void:
	_initialize_sdk()  # onay bilgisi alınamazsa SDK sınırlı reklam moduna düşer


func _initialize_sdk() -> void:
	if initialized:
		return
	initialized = true
	var listener := OnInitializationCompleteListener.new()
	listener.on_initialization_complete = func(_status: InitializationStatus):
		Analytics.log_event("ads_initialized")
		_load()
		_load_interstitial()
	MobileAds.initialize(listener)


## GDPR: oyuncu onayını Ayarlar'dan değiştirebilmeli.
func privacy_options_required() -> bool:
	return UserMessagingPlatform.consent_information.get_privacy_options_requirement_status() \
		== ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED


func show_privacy_options() -> void:
	UserMessagingPlatform.show_privacy_options_form(func(_err: FormError): pass)


func is_ready() -> bool:
	return _ad != null


func _load() -> void:
	if _loading or _ad != null:
		return
	_loading = true
	var cb := RewardedAdLoadCallback.new()
	cb.on_ad_loaded = func(ad: RewardedAd):
		_loading = false
		_retry = 0
		_ad = ad
		ready_changed.emit(true)
	cb.on_ad_failed_to_load = func(err: LoadAdError):
		_loading = false
		Analytics.log_event("ad_load_failed", {"code": err.code, "msg": err.message})
		var wait: float = RETRY_SECONDS[mini(_retry, RETRY_SECONDS.size() - 1)]
		_retry += 1
		_host.get_tree().create_timer(wait).timeout.connect(_load)
	RewardedAdLoader.new().load(rewarded_unit, AdRequest.new(), cb)


## on_closed(rewarded: bool) reklam kapandığında bir kez çağrılır.
func show(on_closed: Callable) -> void:
	if _ad == null:
		on_closed.call_deferred(false)
		return
	var ad := _ad
	_ad = null
	ready_changed.emit(false)
	var earned := [false]
	var callbacks := FullScreenContentCallback.new()
	callbacks.on_ad_dismissed_full_screen_content = func():
		ad.destroy()
		on_closed.call_deferred(earned[0])
		_load()
	callbacks.on_ad_failed_to_show_full_screen_content = func(err: AdError):
		Analytics.log_event("ad_show_failed", {"msg": err.message})
		ad.destroy()
		on_closed.call_deferred(false)
		_load()
	ad.full_screen_content_callback = callbacks
	var reward := OnUserEarnedRewardListener.new()
	reward.on_user_earned_reward = func(_item: RewardedItem): earned[0] = true
	ad.show(reward)


# --- Bölüm sonu geçiş reklamı ------------------------------------------------------

func interstitial_ready() -> bool:
	return _inter != null


func _load_interstitial() -> void:
	if _inter_loading or _inter != null:
		return
	_inter_loading = true
	var cb := InterstitialAdLoadCallback.new()
	cb.on_ad_loaded = func(ad: InterstitialAd):
		_inter_loading = false
		_inter_retry = 0
		_inter = ad
	cb.on_ad_failed_to_load = func(err: LoadAdError):
		_inter_loading = false
		Analytics.log_event("interstitial_load_failed", {"code": err.code})
		var wait: float = RETRY_SECONDS[mini(_inter_retry, RETRY_SECONDS.size() - 1)]
		_inter_retry += 1
		_host.get_tree().create_timer(wait).timeout.connect(_load_interstitial)
	InterstitialAdLoader.new().load(interstitial_unit, AdRequest.new(), cb)


## on_closed() reklam kapandığında (ya da gösterilemezse hemen) bir kez çağrılır.
func show_interstitial(on_closed: Callable) -> void:
	if _inter == null:
		_load_interstitial()
		on_closed.call_deferred()
		return
	var ad := _inter
	_inter = null
	var callbacks := FullScreenContentCallback.new()
	callbacks.on_ad_dismissed_full_screen_content = func():
		ad.destroy()
		on_closed.call_deferred()
		_load_interstitial()
	callbacks.on_ad_failed_to_show_full_screen_content = func(_err: AdError):
		ad.destroy()
		on_closed.call_deferred()
		_load_interstitial()
	ad.full_screen_content_callback = callbacks
	ad.show()
