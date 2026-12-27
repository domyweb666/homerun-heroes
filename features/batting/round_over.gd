class_name RoundOver
extends CanvasLayer
## 結算頁：沒過關或通關之後蓋住整個畫面。分數從 0 跳上來，通關就慶祝，按「再來一次」回去打。
## 廣告只在這一頁出現：分數跳上來之前偶爾一次全螢幕，按鈕開放時最上面放橫幅。什麼時候輪到由 AdsPlayer 決定。
## 這一輪的帳由 GameFlow 給，最高分、最遠第幾位、拿過的成就問 SaveStore，成就要做到什麼程度問 RoundGoals，獎牌由 MedalWall 畫。

signal retry_pressed
# 通關之後想繼續打。
signal endless_pressed

const MEDAL_COUNT_FORMAT: String = "成就 %d / %d"
const NEW_MEDAL_SIZE_PX: int = 46
# 分數位數多就整排縮小，六位數也放得下。
const SCORE_SIZE_PX: int = 172
# 場景裡 StagePlayer 的兩段動畫：進場（打者衝進來、標題落下、統計彈出）和通關（換成慶祝版、打者跳起來）。
const ENTER_ANIMATION: StringName = &"enter"
const CHEER_ANIMATION: StringName = &"cheer"
const FADE_IN_SEC: float = 0.2
const COUNT_UP_SEC: float = 0.7
const POP_START_SCALE: float = 1.5
const POP_SEC: float = 0.25
const MEDAL_SCROLL_SEC: float = 0.3
# 按鈕晚一點才按得動：剛打完時手指常常還在連點，不會一出來就被按掉。關掉製作名單時也一樣，「關閉」底下就是「再來一次」。
const RETRY_GUARD_SEC: float = 0.5
# 最後一球的字停完再等這麼久才放全螢幕廣告，手指還在連點時不會點到廣告。
const FULL_SCREEN_AD_DELAY_SEC: float = 0.5
# 場景裡的內容照 1080x1920 擺，打者頭盔的上緣和最底下那行存檔提示的下緣在這裡。球棒會再高一點，被橫幅壓到沒關係。
const CONTENT_HEIGHT_PX: float = 1920.0
const BATTER_TOP_PX: float = 90.0
const NOTICE_BOTTOM_PX: float = 1890.0
const BANNER_GAP_PX: float = 20.0
const NO_ROOM_FOR_BANNER: float = -1.0

var _store: SaveStore = null
var _tween: Tween = null
var _scroll_tween: Tween = null
var _has_banner_room: bool = false

@onready var _stage_player: AnimationPlayer = %StagePlayer
@onready var _background: TextureRect = %Background
@onready var _content: Control = %Content
@onready var _title_label: Label = %TitleLabel
@onready var _score_title: Label = %ScoreTitle
@onready var _final_score_label: Label = %FinalScoreLabel
@onready var _best_label: Label = %BestLabel
@onready var _new_best_ribbon: TextureRect = %NewBestRibbon
@onready var _hit_value: Label = %HitValue
@onready var _home_run_value: Label = %HomeRunValue
@onready var _pitch_value: Label = %PitchValue
@onready var _medal_count_label: Label = %MedalCountLabel
@onready var _new_medal_label: Label = %NewMedalLabel
@onready var _medal_scroll: ScrollContainer = %MedalScroll
@onready var _medals: MedalWall = %Medals
@onready var _retry_button: Button = %RetryButton
@onready var _endless_button: Button = %EndlessButton
@onready var _credits_button: Button = %CreditsButton
@onready var _credits_page: CreditsPage = %CreditsPage
@onready var _save_notice: Label = %SaveNotice
@onready var _confetti: CPUParticles2D = %Confetti
@onready var _sound: BattingSound = %Sound


func _ready() -> void:
	if not is_scene_complete():
		return
	_store = SaveStore.new()
	for button: Button in [_retry_button, _endless_button, _credits_button]:
		button.pressed.connect(_sound.play.bind(BattingSound.Cue.UI_TAP))
	_retry_button.pressed.connect(retry_pressed.emit)
	_endless_button.pressed.connect(endless_pressed.emit)
	_credits_button.pressed.connect(_open_credits)
	_credits_page.closed.connect(_on_credits_closed)
	AdsPlayer.start()


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_background, _content, _title_label, _stage_player]
	required_nodes.append_array([_final_score_label, _score_title, _best_label, _hit_value])
	required_nodes.append_array([_home_run_value, _pitch_value, _medal_count_label, _medals])
	required_nodes.append_array([_new_medal_label, _medal_scroll, _retry_button, _save_notice])
	required_nodes.append_array([_confetti, _sound, _endless_button, _new_best_ribbon])
	required_nodes.append_array([_credits_button, _credits_page])
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("結算頁：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return _medals.is_scene_complete() and _credits_page.is_scene_complete()


# 標題要往下讓多少，橫幅才不會壓到。短螢幕往下讓會把最底下擠出畫面，就回 NO_ROOM_FOR_BANNER。
static func calc_banner_push_px(view_height_px: float, banner_bottom_px: float) -> float:
	var content_top_px := (view_height_px - CONTENT_HEIGHT_PX) / 2.0
	var push_px := maxf(banner_bottom_px + BANNER_GAP_PX - content_top_px - BATTER_TOP_PX, 0.0)
	if content_top_px + NOTICE_BOTTOM_PX + push_px > view_height_px:
		return NO_ROOM_FOR_BANNER
	return push_px


func _make_room_for_banner() -> void:
	var view_size := _background.get_viewport_rect().size
	var push_px := calc_banner_push_px(view_size.y, AdsPlayer.calc_banner_bottom_px(view_size.x))
	_has_banner_room = push_px != NO_ROOM_FOR_BANNER
	push_px = maxf(push_px, 0.0)
	_content.offset_top = push_px - CONTENT_HEIGHT_PX / 2.0
	_content.offset_bottom = push_px + CONTENT_HEIGHT_PX / 2.0


# 一輪呼叫一次，通關後又打無盡的會有第二次。
func open(game_flow: GameFlow) -> void:
	var is_endless := PitcherTargets.is_endless(game_flow.pitcher_order)
	var round_counts := RoundGoals.count_round(game_flow)
	var career := _store.get_career().calc_after_round(round_counts, is_endless)
	var reached_goals := RoundGoals.find_reached_goals(game_flow, career)
	var report := _store.submit_round(
		game_flow.score, game_flow.pitcher_order + 1, reached_goals, career
	)
	_hit_value.text = str(game_flow.hit_count)
	_home_run_value.text = str(game_flow.home_run_count)
	_pitch_value.text = str(game_flow.pitch_count)
	_save_notice.text = report.problem
	_best_label.text = RoundGoals.get_best_text(report)
	_new_best_ribbon.visible = report.is_new_best
	BattingHud.fit_text(_final_score_label, RoundGoals.SCORE_TEXT % game_flow.score, SCORE_SIZE_PX)
	# 這一輪才拿到的還沒亮，先不算進去。
	_show_medal_count(report.new_achievements.size())
	BattingHud.fit_text(_new_medal_label, RoundGoals.get_new_medal_text(report), NEW_MEDAL_SIZE_PX)
	_medals.show_round(game_flow, _store, report.new_achievements)
	_make_room_for_banner()
	_reset_stage(game_flow)
	visible = true
	# 這一頁的底不透明、蓋滿畫面，自己也沒有 3D 的東西，後面的球場就不用畫，手機比較不燙。
	get_viewport().disable_3d = true
	if not is_endless:
		AdsPlayer.count_round()  # 無盡是同一輪接著打，通關那次算過了。
	# 通關和破紀錄是最開心的一刻，不拿廣告打斷，順延到下一輪。
	if _is_cleared(game_flow) or report.is_new_best or not AdsPlayer.is_full_screen_due():
		_play(game_flow, report)
		return
	_tween = _create_physics_tween()
	var play_result := _play.bind(game_flow, report)
	_tween.tween_callback(AdsPlayer.show_full_screen.bind(play_result)).set_delay(
		FULL_SCREEN_AD_DELAY_SEC
	)


func get_store() -> SaveStore:
	return _store


func close() -> void:
	# 先開回來再收，回到球場的第一格才不會是黑的。
	get_viewport().disable_3d = false
	AdsPlayer.hide_banner()
	for tween: Tween in [_tween, _scroll_tween]:
		if tween != null:
			tween.kill()
	_stage_player.stop()
	_confetti.emitting = false
	_sound.stop_round_result()
	visible = false


func _is_cleared(game_flow: GameFlow) -> bool:
	return game_flow.round_step == GameFlow.RoundStep.CLEARED


func _show_medal_count(unlit_count: int) -> void:
	var lit_count := RoundGoals.count_earned_goals(_store.has_achievement) - unlit_count
	_medal_count_label.text = MEDAL_COUNT_FORMAT % [lit_count, GoalTable.GOAL_TARGETS.size()]


# 通關的慶祝等分數跳完才開始，所以一開始都長一樣。
func _reset_stage(game_flow: GameFlow) -> void:
	_title_label.text = Arena.get_ending_text(game_flow)
	_score_title.text = Arena.get_reached_text(game_flow)
	# 先擺到進場動畫的第一格：上一輪的慶祝收掉，要彈出來的東西都還沒出現。
	_stage_player.play(ENTER_ANIMATION)
	_stage_player.advance(0.0)
	_stage_player.pause()
	_new_medal_label.visible = false
	_medal_scroll.scroll_vertical = 0
	_content.modulate.a = 0.0
	_show_counted_score(0)
	_lock_buttons(true)
	_endless_button.visible = _is_cleared(game_flow)


func _play(game_flow: GameFlow, report: SaveStore.RoundReport) -> void:
	_stage_player.play(ENTER_ANIMATION)
	_tween = _create_physics_tween().set_parallel()
	_tween.tween_property(_content, "modulate:a", 1.0, FADE_IN_SEC)
	_tween.tween_callback(_unlock_buttons).set_delay(RETRY_GUARD_SEC)
	_tween.tween_method(_show_counted_score, 0, game_flow.score, COUNT_UP_SEC)
	_tween.tween_callback(_sound.play_round_result.bind(_is_cleared(game_flow))).set_delay(
		COUNT_UP_SEC
	)
	if _is_cleared(game_flow):
		_tween.tween_callback(_stage_player.play.bind(CHEER_ANIMATION)).set_delay(COUNT_UP_SEC)
	_pop(_final_score_label, COUNT_UP_SEC)
	if _is_cleared(game_flow) or report.is_new_best:
		_tween.tween_callback(_confetti.restart).set_delay(COUNT_UP_SEC)
	var medal_delay_sec := COUNT_UP_SEC + POP_SEC
	_scroll_tween = _create_physics_tween().set_parallel()
	# 手指一碰就停。不等 scroll_started：補間每寫一次捲動位置都會取消拖曳，它永遠不會來。
	_medal_scroll.gui_input.connect(_scroll_tween.kill.unbind(1))
	var new_goals := report.new_achievements
	var first_goal := _medals.find_nearest_goal()
	if not new_goals.is_empty():
		first_goal = new_goals[0]
		_tween.tween_callback(_new_medal_label.show).set_delay(medal_delay_sec)
		_tween.tween_callback(_show_medal_count.bind(0)).set_delay(medal_delay_sec)
	var scroll_px := _medals.get_medal(first_goal).position.y
	_scroll_medals(scroll_px, medal_delay_sec)
	_scroll_medals(scroll_px, medal_delay_sec + RoundGoals.SCROLL_BACK_SEC)
	for achievement in new_goals:
		var medal := _medals.get_medal(achievement)
		# 後面的獎牌在更下面的列，亮到才跟著捲，不然只聽到聲音看不到。
		var row_end_px := medal.position.y + medal.size.y - _medal_scroll.size.y
		if row_end_px > scroll_px:
			scroll_px = row_end_px
			_scroll_medals(scroll_px, medal_delay_sec)
		_tween.tween_callback(_medals.light_new.bind(achievement)).set_delay(medal_delay_sec)
		_tween.tween_callback(_sound.play.bind(BattingSound.Cue.MEDAL)).set_delay(medal_delay_sec)
		_pop(medal, medal_delay_sec)
		medal_delay_sec += RoundGoals.calc_light_interval_sec(new_goals.size())


# 剛好在 arrive_sec 捲到，獎牌亮的時候已經停在眼前。
func _scroll_medals(scroll_px: float, arrive_sec: float) -> void:
	var scrolling := _scroll_tween.tween_property(
		_medal_scroll, "scroll_vertical", int(scroll_px), MEDAL_SCROLL_SEC
	)
	scrolling.set_delay(arrive_sec - MEDAL_SCROLL_SEC).set_trans(Tween.TRANS_SINE)


func _unlock_buttons() -> void:
	_lock_buttons(false)
	if _has_banner_room:
		AdsPlayer.show_banner()


func _lock_buttons(is_locked: bool) -> void:
	for button: Button in [_retry_button, _endless_button, _credits_button]:
		button.disabled = is_locked


# 廣告橫幅蓋在最上層，名單要從它下面開始。
func _open_credits() -> void:
	var view_width_px := _background.get_viewport_rect().size.x
	_credits_page.open(
		(
			AdsPlayer.calc_banner_bottom_px(view_width_px)
			if _has_banner_room
			else AdsPlayer.calc_safe_top_px(view_width_px)
		)
	)


func _on_credits_closed() -> void:
	_sound.play(BattingSound.Cue.UI_TAP)
	_lock_buttons(true)
	_create_physics_tween().tween_callback(_lock_buttons.bind(false)).set_delay(RETRY_GUARD_SEC)


func _show_counted_score(counted_score: int) -> void:
	_final_score_label.text = RoundGoals.SCORE_TEXT % counted_score


# 從很大摔回原本的大小，跟打擊畫面的結果大字同一種出場。
func _pop(control: Control, delay_sec: float) -> void:
	var pop_tween := _tween.tween_property(control, "scale", Vector2.ONE, POP_SEC)
	pop_tween.from(Vector2.ONE * POP_START_SCALE).set_delay(delay_sec)
	pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# 打擊畫面的補間都跟著 physics 走，這裡也一樣。
func _create_physics_tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
