class_name RoundOver
extends CanvasLayer
## 結算頁：三振之後蓋住整個畫面。分數從 0 跳上來，接著說有沒有破紀錄、拿到哪些新成就，按「再來一次」回去打。
## 廣告只在這一頁出現：分數跳上來之前偶爾一次全螢幕，按鈕開放時最上面放橫幅。什麼時候輪到由 AdsPlayer 決定。
## 這一輪的帳由 GameFlow 給，最高分和拿過的成就問 SaveStore，成就要做到什麼程度問 RoundGoals。

signal retry_pressed

const NEW_BEST_TITLE_TEXT: String = "新紀錄！"
const NO_BEST_TEXT: String = "還沒有最高分"
const FIRST_BEST_TEXT: String = "第一次留下最高分"
const BEAT_BEST_FORMAT: String = "比原本的 %d 分多 %d 分"
const TIE_BEST_FORMAT: String = "追平最高分 %d 分"
const BELOW_BEST_FORMAT: String = "最高分 %d 分，還差 %d 分"
const MEDAL_COUNT_FORMAT: String = "成就 %d / %d"
const NEW_MEDAL_FORMAT: String = "拿到 %d 個新成就！"
const GOLD_COLOR: Color = Color(1.0, 0.92, 0.3)
const DIM_TEXT_COLOR: Color = Color(0.8, 0.82, 0.88)
const MEDAL_TEXT_COLOR: Color = Color(0.24, 0.12, 0.02)
# 平常是夜空的深藍，破紀錄整頁換成橘金色。
const BACKGROUND_COLOR: Color = Color(0.05, 0.07, 0.17)
const RAYS_COLOR: Color = Color(0.09, 0.12, 0.26)
const NEW_BEST_BACKGROUND_COLOR: Color = Color(0.7, 0.27, 0.06)
const NEW_BEST_RAYS_COLOR: Color = Color(0.87, 0.45, 0.08)
const RAYS_TURN_SEC: float = 40.0
const FADE_IN_SEC: float = 0.2
const COUNT_UP_SEC: float = 0.7
const POP_START_SCALE: float = 2.2
const POP_SEC: float = 0.25
const MEDAL_SCROLL_SEC: float = 0.3
const BATTER_HOP_PX: float = 60.0
const BATTER_HOP_SEC: float = 1.0
const BATTER_HOP_COUNT: int = 3
# 「再來一次」晚一點才按得動：三振時手指常常還在連點，不會一出來就被按掉。
const RETRY_GUARD_SEC: float = 0.5
# 「三振！」停完再等這麼久才放全螢幕廣告，手指還在連點時不會點到廣告。
const FULL_SCREEN_AD_DELAY_SEC: float = 0.5
# 場景裡的內容照 1080x1920 擺，標題的上緣和最底下那行存檔提示的下緣在這裡。
const CONTENT_HEIGHT_PX: float = 1920.0
const TITLE_TOP_PX: float = 90.0
const NOTICE_BOTTOM_PX: float = 1890.0
const BANNER_GAP_PX: float = 20.0
const NO_ROOM_FOR_BANNER: float = -1.0

var _store: SaveStore = null
var _tween: Tween = null
var _rays_tween: Tween = null
var _scroll_tween: Tween = null
var _batter_rest_y_px: float = 0.0
var _has_banner_room: bool = false

@onready var _background: ColorRect = %Background
@onready var _content: Control = %Content
@onready var _rays: Polygon2D = %Rays
@onready var _title_label: Label = %TitleLabel
@onready var _batter: Sprite2D = %Batter
@onready var _score_title: Label = %ScoreTitle
@onready var _final_score_label: Label = %FinalScoreLabel
@onready var _best_label: Label = %BestLabel
@onready var _hit_value: Label = %HitValue
@onready var _home_run_value: Label = %HomeRunValue
@onready var _pitch_value: Label = %PitchValue
@onready var _medal_count_label: Label = %MedalCountLabel
@onready var _new_medal_label: Label = %NewMedalLabel
@onready var _medal_scroll: ScrollContainer = %MedalScroll
@onready var _medals: Control = %Medals
@onready var _retry_button: Button = %RetryButton
@onready var _save_notice: Label = %SaveNotice
@onready var _confetti: CPUParticles2D = %Confetti
@onready var _sound: BattingSound = %Sound


func _ready() -> void:
	if not is_scene_complete():
		return
	_store = SaveStore.new()
	_batter_rest_y_px = _batter.position.y
	_retry_button.pressed.connect(_sound.play.bind(BattingSound.Cue.UI_TAP))
	_retry_button.pressed.connect(retry_pressed.emit)
	AdsPlayer.start()


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_background, _content, _rays, _title_label, _batter]
	required_nodes.append_array([_final_score_label, _score_title, _best_label, _hit_value])
	required_nodes.append_array([_home_run_value, _pitch_value, _medal_count_label, _medals])
	required_nodes.append_array([_new_medal_label, _medal_scroll, _retry_button, _save_notice])
	required_nodes.append_array([_confetti, _sound])
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("結算頁：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	if _medals.get_child_count() != RoundGoals.GOAL_TARGETS.size():
		push_error(
			"結算頁：獎牌有 %d 個，成就有 %d 個" % [_medals.get_child_count(), RoundGoals.GOAL_TARGETS.size()]
		)
		return false
	return true


# 大看板要顯示最高分。存檔只有這一頁在讀寫，別處都來這裡問。
func get_best_score() -> int:
	return _store.get_best_score()


# 標題要往下讓多少，橫幅才不會壓到。短螢幕往下讓會把最底下擠出畫面，就回 NO_ROOM_FOR_BANNER。
static func calc_banner_push_px(view_height_px: float, banner_bottom_px: float) -> float:
	var content_top_px := (view_height_px - CONTENT_HEIGHT_PX) / 2.0
	var push_px := maxf(banner_bottom_px + BANNER_GAP_PX - content_top_px - TITLE_TOP_PX, 0.0)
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


# 一輪只准呼叫一次，這裡就是存檔的時機。存完才放廣告，玩家在廣告中關掉遊戲，成就也不會不見。
func open(game_flow: GameFlow) -> void:
	var report := _store.submit_round(game_flow.score, RoundGoals.find_reached_goals(game_flow))
	_hit_value.text = str(game_flow.hit_count)
	_home_run_value.text = str(game_flow.home_run_count)
	_pitch_value.text = str(game_flow.pitch_count)
	_save_notice.text = report.problem
	_best_label.text = _get_best_text(game_flow.score, report)
	_show_medals(game_flow, report)
	_make_room_for_banner()
	_reset_stage(game_flow)
	visible = true
	AdsPlayer.count_round()
	# 破紀錄是最開心的一刻，不拿廣告打斷，順延到下一輪。
	if report.is_new_best or not AdsPlayer.is_full_screen_due():
		_play(game_flow, report)
		return
	_tween = _create_physics_tween()
	var play_result := _play.bind(game_flow, report)
	_tween.tween_callback(AdsPlayer.show_full_screen.bind(play_result)).set_delay(
		FULL_SCREEN_AD_DELAY_SEC
	)


func close() -> void:
	AdsPlayer.hide_banner()
	for tween: Tween in [_tween, _rays_tween, _scroll_tween]:
		if tween != null:
			tween.kill()
	_confetti.emitting = false
	_sound.stop_round_result()
	visible = false


func _get_best_text(score: int, report: SaveStore.RoundReport) -> String:
	if report.best_score == 0:
		return NO_BEST_TEXT
	if report.is_new_best and report.previous_best == 0:
		return FIRST_BEST_TEXT
	if report.is_new_best:
		return BEAT_BEST_FORMAT % [report.previous_best, score - report.previous_best]
	if score == report.best_score:
		return TIE_BEST_FORMAT % score
	return BELOW_BEST_FORMAT % [report.best_score, report.best_score - score]


# 場景裡的獎牌照 Achievement 的順序排。還沒拿到的是灰的，寫這一輪做到多少。
func _show_medals(game_flow: GameFlow, report: SaveStore.RoundReport) -> void:
	_show_medal_count(_store.get_achievement_count() - report.new_achievements.size())
	_new_medal_label.text = NEW_MEDAL_FORMAT % report.new_achievements.size()
	for achievement: SaveStore.Achievement in RoundGoals.GOAL_TARGETS:
		var is_new := report.new_achievements.has(achievement)
		var is_lit := _store.has_achievement(achievement) and not is_new
		_set_medal_lit(achievement, game_flow, is_lit, is_new)


func _show_medal_count(medal_count: int) -> void:
	_medal_count_label.text = MEDAL_COUNT_FORMAT % [medal_count, RoundGoals.GOAL_TARGETS.size()]


# 這一輪才拿到的等一下才亮，亮之前不寫「達成」，亮了掛上「新」。
func _set_medal_lit(
	achievement: SaveStore.Achievement, game_flow: GameFlow, is_lit: bool, is_new: bool
) -> void:
	var medal := _medals.get_child(achievement) as Control
	var medal_texts := RoundGoals.get_medal_texts(achievement, game_flow, is_lit)
	for label_name in medal_texts:
		(medal.get_node(label_name) as Label).text = medal_texts[label_name]
	(medal.get_node("GoldDisc") as CanvasItem).visible = is_lit
	(medal.get_node("NewTag") as CanvasItem).visible = is_lit and is_new
	(medal.get_node("Name") as Label).modulate = GOLD_COLOR if is_lit else DIM_TEXT_COLOR
	(medal.get_node("Progress") as Label).visible = is_lit or not is_new
	for label_name: String in ["Number", "Unit"]:
		(medal.get_node(label_name) as Label).modulate = MEDAL_TEXT_COLOR if is_lit else Color.WHITE


# 破沒破紀錄等分數跳完才揭曉，所以一開始都長一樣。
func _reset_stage(game_flow: GameFlow) -> void:
	_title_label.text = Arena.get_ending_text(game_flow)
	_score_title.text = Arena.get_reached_text(game_flow)
	_title_label.modulate = Color.WHITE
	_title_label.scale = Vector2.ONE
	_background.color = BACKGROUND_COLOR
	_rays.color = RAYS_COLOR
	_batter.position.y = _batter_rest_y_px
	_best_label.visible = false
	_new_medal_label.visible = false
	_confetti.emitting = false
	_medal_scroll.scroll_vertical = 0
	_content.modulate.a = 0.0
	_show_counted_score(0)
	_retry_button.disabled = true


func _play(game_flow: GameFlow, report: SaveStore.RoundReport) -> void:
	_rays_tween = _create_physics_tween().set_loops()
	_rays_tween.tween_property(_rays, "rotation", TAU, RAYS_TURN_SEC).from(0.0)
	_tween = _create_physics_tween().set_parallel()
	_tween.tween_property(_content, "modulate:a", 1.0, FADE_IN_SEC)
	_tween.tween_callback(_unlock_retry).set_delay(RETRY_GUARD_SEC)
	_tween.tween_method(_show_counted_score, 0, game_flow.score, COUNT_UP_SEC)
	_tween.tween_callback(_best_label.show).set_delay(COUNT_UP_SEC)
	_tween.tween_callback(_sound.play_round_result.bind(report.is_new_best)).set_delay(COUNT_UP_SEC)
	if report.is_new_best:
		_tween.tween_callback(_show_new_best).set_delay(COUNT_UP_SEC)
		_pop(_title_label, COUNT_UP_SEC)
		_pop(_final_score_label, COUNT_UP_SEC)
		_tween.tween_method(_hop_batter, 0.0, 1.0, BATTER_HOP_SEC).set_delay(COUNT_UP_SEC)
	var medal_delay_sec := COUNT_UP_SEC + POP_SEC
	_scroll_tween = _create_physics_tween().set_parallel()
	# 手指一碰就停。不等 scroll_started：補間每寫一次捲動位置都會取消拖曳，它永遠不會來。
	_medal_scroll.gui_input.connect(_scroll_tween.kill.unbind(1))
	var new_goals := report.new_achievements
	var first_goal := RoundGoals.find_nearest_goal(game_flow, _store.has_achievement)
	if not new_goals.is_empty():
		first_goal = new_goals[0]
		_tween.tween_callback(_new_medal_label.show).set_delay(medal_delay_sec)
		var count_medals := _show_medal_count.bind(_store.get_achievement_count())
		_tween.tween_callback(count_medals).set_delay(medal_delay_sec)
	var scroll_px := (_medals.get_child(first_goal) as Control).position.y
	_scroll_medals(scroll_px, medal_delay_sec)
	_scroll_medals(scroll_px, medal_delay_sec + RoundGoals.SCROLL_BACK_SEC)
	for achievement in new_goals:
		var medal := _medals.get_child(achievement) as Control
		# 後面的獎牌在更下面的列，亮到才跟著捲，不然只聽到聲音看不到。
		var row_end_px := medal.position.y + medal.size.y - _medal_scroll.size.y
		if row_end_px > scroll_px:
			scroll_px = row_end_px
			_scroll_medals(scroll_px, medal_delay_sec)
		var light_medal := _set_medal_lit.bind(achievement, game_flow, true, true)
		_tween.tween_callback(light_medal).set_delay(medal_delay_sec)
		_tween.tween_callback(_sound.play.bind(BattingSound.Cue.MEDAL)).set_delay(medal_delay_sec)
		_pop(medal, medal_delay_sec)
		medal_delay_sec += RoundGoals.calc_light_interval_sec(new_goals.size())


# 剛好在 arrive_sec 捲到，獎牌亮的時候已經停在眼前。
func _scroll_medals(scroll_px: float, arrive_sec: float) -> void:
	var scrolling := _scroll_tween.tween_property(
		_medal_scroll, "scroll_vertical", int(scroll_px), MEDAL_SCROLL_SEC
	)
	scrolling.set_delay(arrive_sec - MEDAL_SCROLL_SEC).set_trans(Tween.TRANS_SINE)


func _unlock_retry() -> void:
	_retry_button.disabled = false
	if _has_banner_room:
		AdsPlayer.show_banner()


func _show_counted_score(counted_score: int) -> void:
	_final_score_label.text = str(counted_score)


func _show_new_best() -> void:
	_title_label.text = NEW_BEST_TITLE_TEXT
	_title_label.modulate = GOLD_COLOR
	_background.color = NEW_BEST_BACKGROUND_COLOR
	_rays.color = NEW_BEST_RAYS_COLOR
	_confetti.restart()


# 從很大摔回原本的大小，跟打擊畫面的結果大字同一種出場。
func _pop(control: Control, delay_sec: float) -> void:
	var pop_tween := _tween.tween_property(control, "scale", Vector2.ONE, POP_SEC)
	pop_tween.from(Vector2.ONE * POP_START_SCALE).set_delay(delay_sec)
	pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# 進度 0 到 1 之間跳 BATTER_HOP_COUNT 下，頭尾都在地上。
func _hop_batter(hop_progress: float) -> void:
	var height_fraction := absf(sin(hop_progress * BATTER_HOP_COUNT * PI))
	_batter.position.y = _batter_rest_y_px - BATTER_HOP_PX * height_fraction


# 打擊畫面的補間都跟著 physics 走，這裡也一樣。
func _create_physics_tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
