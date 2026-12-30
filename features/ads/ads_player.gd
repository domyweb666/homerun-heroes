class_name AdsPlayer
extends RefCounted
## 廣告：先載好橫幅與全螢幕廣告，遊戲決定什麼時候叫它顯示。規格在 .vibe/廣告規劃.md。
## 沒網路、載入失敗、不是手機，全部當成「沒有廣告」，遊戲照常走。
## 全部用靜態變數：載好的廣告和計時整個遊戲只有一份，畫面重載也不能跟著重來。

# 多米 AdMob 帳號的正式編號（2026-12-30 換上）。會播真的廣告，自己點會被 Google 當成作弊、可能停權。
const BANNER_UNIT_ID: String = "ca-app-pub-7643759977011671/4843922970"
const FULL_SCREEN_UNIT_ID: String = "ca-app-pub-7643759977011671/8212001549"
# npa 是 Google 訂的名字，1 是只要非個人化廣告。
const NON_PERSONALIZED_EXTRAS: Dictionary[String, String] = {"npa": "1"}
const FULL_SCREEN_GAP_MS: int = 180000
const FULL_SCREEN_GAP_ROUNDS: int = 3
# 沒網路時連續幾輪很快就三振，每輪都重要一次廣告會太頻繁。
const RELOAD_GAP_MS: int = 30000
# 叫了廣告卻一直沒蓋上來，不能讓玩家卡在沒有按鈕的畫面。
const SHOW_LIMIT_SEC: float = 3.0
# 橫幅的大小是 AdMob 訂的，單位是 iOS 的點。
const BANNER_HEIGHT_PT: float = 50.0
# 電腦上的假廣告把畫面當成這麼多點寬。
const PREVIEW_WIDTH_PT: float = 360.0

static var _is_started: bool = false
static var _banner: AdView
static var _is_banner_loaded: bool = false
static var _is_banner_loading: bool = false
static var _is_banner_wanted: bool = false
static var _banner_request_ms: int = 0
static var _full_screen: InterstitialAd
static var _is_full_screen_loading: bool = false
static var _is_full_screen_on_top: bool = false
static var _full_screen_request_ms: int = 0
# 從 0 起算就是從打開 App 起算，所以剛開 App 的 3 分鐘也不會有全螢幕廣告。
static var _last_full_screen_ms: int = 0
static var _rounds_since_full_screen: int = 0
static var _on_finished: Callable = Callable()


## 每次畫面準備好都可以呼叫，只有第一次有作用。
static func start() -> void:
	if _is_started:
		return
	_is_started = true
	var configuration: RequestConfiguration = RequestConfiguration.new()
	configuration.max_ad_content_rating = RequestConfiguration.MAX_AD_CONTENT_RATING_G
	MobileAds.set_request_configuration(configuration)
	var listener: OnInitializationCompleteListener = OnInitializationCompleteListener.new()
	listener.on_initialization_complete = _on_initialized
	MobileAds.initialize(listener)


## 一輪結束時呼叫。之前沒載到的廣告也趁這時候補要。
static func count_round() -> void:
	_rounds_since_full_screen += 1
	# 外掛還沒準備好（或根本不是手機），橫幅就還沒建。
	if _banner == null:
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _banner_request_ms >= RELOAD_GAP_MS:
		_load_banner()
	if now_ms - _full_screen_request_ms >= RELOAD_GAP_MS:
		_load_full_screen()


static func is_full_screen_due() -> bool:
	if _full_screen == null or _rounds_since_full_screen < FULL_SCREEN_GAP_ROUNDS:
		return false
	return Time.get_ticks_msec() - _last_full_screen_ms >= FULL_SCREEN_GAP_MS


## 廣告關掉、播不出來、沒有廣告，都會呼叫一次 on_finished。
static func show_full_screen(on_finished: Callable) -> void:
	if _full_screen == null:
		on_finished.call()
		return
	_on_finished = on_finished
	_is_full_screen_on_top = false
	var events: FullScreenContentCallback = _full_screen.full_screen_content_callback
	events.on_ad_showed_full_screen_content = _on_full_screen_showed
	events.on_ad_dismissed_full_screen_content = _finish_full_screen
	events.on_ad_failed_to_show_full_screen_content = _on_full_screen_show_failed
	_full_screen.show()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.create_timer(SHOW_LIMIT_SEC).timeout.connect(_on_show_limit_reached)


static func show_banner() -> void:
	_is_banner_wanted = true
	if _is_banner_loaded:
		_banner.show()


static func hide_banner() -> void:
	_is_banner_wanted = false
	if _banner != null:
		_banner.hide()


## 橫幅的底邊離畫面上緣多遠，換成畫布的像素。瀏海和動態島也算進去。
static func calc_banner_bottom_px(view_width_px: float) -> float:
	if not OS.has_feature("mobile"):
		return BANNER_HEIGHT_PT * view_width_px / PREVIEW_WIDTH_PT
	var px_per_screen_px := view_width_px / DisplayServer.window_get_size().x
	var banner_height_px := BANNER_HEIGHT_PT * DisplayServer.screen_get_scale() * px_per_screen_px
	return calc_safe_top_px(view_width_px) + banner_height_px


## 瀏海和動態島佔掉畫面上緣多高，換成畫布的像素。電腦上沒有瀏海，是 0。
static func calc_safe_top_px(view_width_px: float) -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var px_per_screen_px := view_width_px / DisplayServer.window_get_size().x
	return DisplayServer.get_display_safe_area().position.y * px_per_screen_px


static func _on_initialized(_status: InitializationStatus) -> void:
	_banner = AdView.new(BANNER_UNIT_ID, AdSize.BANNER, AdPosition.TOP)
	_banner.ad_listener.on_ad_loaded = _on_banner_loaded
	_banner.ad_listener.on_ad_failed_to_load = _on_banner_load_failed
	_banner.hide()
	_load_banner()
	_load_full_screen()


# 只要非個人化廣告：遊戲不跳追蹤詢問，隱私權政策和 App Store 的隱私問卷都照這個寫。
static func _create_request() -> AdRequest:
	var request: AdRequest = AdRequest.new()
	request.extras = NON_PERSONALIZED_EXTRAS
	return request


static func _load_banner() -> void:
	if _is_banner_loaded or _is_banner_loading:
		return
	_is_banner_loading = true
	_banner_request_ms = Time.get_ticks_msec()
	_banner.load_ad(_create_request())


static func _on_banner_loaded() -> void:
	_is_banner_loading = false
	_is_banner_loaded = true
	# 外掛載好橫幅會自己顯示出來；玩家可能正在打擊，不是結算頁就要馬上收起來。
	if _is_banner_wanted:
		_banner.show()
	else:
		_banner.hide()


static func _on_banner_load_failed(error: LoadAdError) -> void:
	_is_banner_loading = false
	push_warning("ads_player：橫幅沒載到，之後再試：%s" % _read_reason(error))


static func _load_full_screen() -> void:
	if _full_screen != null or _is_full_screen_loading:
		return
	_is_full_screen_loading = true
	_full_screen_request_ms = Time.get_ticks_msec()
	var events: InterstitialAdLoadCallback = InterstitialAdLoadCallback.new()
	events.on_ad_loaded = _on_full_screen_loaded
	events.on_ad_failed_to_load = _on_full_screen_load_failed
	InterstitialAdLoader.new().load(FULL_SCREEN_UNIT_ID, _create_request(), events)


static func _on_full_screen_loaded(loaded_ad: InterstitialAd) -> void:
	_is_full_screen_loading = false
	_full_screen = loaded_ad


static func _on_full_screen_load_failed(error: LoadAdError) -> void:
	_is_full_screen_loading = false
	push_warning("ads_player：全螢幕廣告沒載到，之後再試：%s" % _read_reason(error))


static func _on_full_screen_showed() -> void:
	_is_full_screen_on_top = true


static func _on_full_screen_show_failed(error: AdError) -> void:
	push_warning("ads_player：全螢幕廣告播不出來，跳過：%s" % _read_reason(error))
	_finish_full_screen()


# 外掛拿不到錯誤內容時會傳空值過來。
static func _read_reason(error: AdError) -> String:
	return "沒有說明" if error == null else error.message


static func _on_show_limit_reached() -> void:
	if _on_finished.is_valid() and not _is_full_screen_on_top:
		push_warning("ads_player：全螢幕廣告 %.0f 秒都沒出現，跳過" % SHOW_LIMIT_SEC)
		_finish_full_screen()


# 播不出來也重新計時：不然接下來每一輪都會多等、再失敗一次。
static func _finish_full_screen() -> void:
	if not _on_finished.is_valid():
		return
	var on_finished: Callable = _on_finished
	_on_finished = Callable()
	_last_full_screen_ms = Time.get_ticks_msec()
	_rounds_since_full_screen = 0
	_full_screen.destroy()
	_full_screen = null
	_load_full_screen()
	on_finished.call()
