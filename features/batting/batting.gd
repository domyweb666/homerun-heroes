extends Control
## 直向打擊畫面，投手擂台：投手一位一位上場，抓時機揮棒，沒達標或通關這一輪結束，原地再來一次。
## 球路問 PitchPath、揮棒的結果問 TimingJudge、分數和錢問 GameFlow。中間不切畫面、不暗場：安打的球還在飛，下一球就開始準備。

# HALTED 不投球、按了沒反應：場景沒備齊、第一位投手正要上場，或這一輪已經結束。BALL_PASSING 是揮了沒打到，球照樣飛完，飛完才出結果字。
# HIT_STOP 是打到球的定格：打者停在擊球那一格，等定格演完球才飛出去。SHOWING_RESULT 是沒打到的結果字停著，或全壘打看球飛遠、看慶祝，等完才準備下一球或進商店。
enum BattingPhase {HALTED, PREPARING, WINDING_UP, PITCHING, BALL_PASSING, SHOWING_RESULT, HIT_STOP}

# 投手動之前留這麼久看投球提示。下面那個是揮空、沒揮的結果字停這麼久才準備下一球。
const PREPARE_SEC: float = 0.45
const RESULT_SHOW_SEC: float = 0.35
# 安打和界外球飛出去這麼久，打者就回到舉棒。要在下一球出手（約 0.78 秒）之前，不然會蓋掉打者的抬腳。球自己飛多久在 HitFlight。
const HIT_CLEAR_SEC: float = 0.6
const THROW_ANIMATION: StringName = &"throw"
const READY_ANIMATION: StringName = &"ready"
const LOAD_ANIMATION: StringName = &"load"
const SWING_ANIMATION: StringName = &"swing"
const CHEER_ANIMATION: StringName = &"cheer"
# 投球動作播到這一秒球才離手，從投手手上的標記飛出去。動作播快一點，實際約 0.33 秒就出手。收勢跟站姿差約 0.3 公尺，用最下面那個慢慢混回去。
const PITCHER_RELEASE_SEC: float = 0.44
const THROW_PLAY_SPEED: float = 1.35
const PITCHER_RETURN_BLEND_SEC: float = 0.3

# 這一輪的帳，跟 GameFlow.current_game 同一本。秒數是照這一球變快的倍率走的，問 PitchPath 一律用這個。
var _game_flow: GameFlow = null
var _phase: BattingPhase = BattingPhase.HALTED
var _pitch_elapsed_sec: float = 0.0
var _speed_scale: float = 1.0
var _pitch_progress: float = 0.0
var _target_cell: int = 0
var _pitch_type: PitchPath.PitchType = PitchPath.PitchType.FASTBALL
var _swing_outcome: TimingJudge.SwingOutcome = null
var _gained_score: int = 0
var _run_save: RunSave = RunSave.new()

@onready var _strike_zone: Node3D = %StrikeZone
@onready var _field_view: FieldView = %FieldView
@onready var _target_marker: Node3D = %TargetMarker
@onready var _hud: BattingHud = %Hud
@onready var _camera: BattingCamera = %Camera
@onready var _hit_effects: HitEffects = %HitEffects
@onready var _hit_flight: HitFlight = %HitFlight
@onready var _celebration: Celebration = %Celebration
@onready var _sound: BattingSound = %Sound
@onready var _arena: Arena = %Arena
@onready var _shop: Shop = %Shop
# 蓋滿整個畫面的透明按鈕，疊在最上面，點哪裡都算揮棒。
@onready var _tap_area: Button = %TapArea
@onready var _prepare_timer: Timer = %PrepareTimer
@onready var _result_timer: Timer = %ResultTimer
@onready var _pitcher_animation: AnimationPlayer = FieldView.find_animation_player(%Pitcher)
@onready var _batter_animation: AnimationPlayer = FieldView.find_animation_player(%Batter)


func _ready() -> void:
	if not _is_scene_complete():
		push_error("打擊畫面：場景沒備齊，停在不投球的狀態")
		return
	_prepare_timer.timeout.connect(_on_prepare_timer_timeout)
	_result_timer.timeout.connect(_on_result_timer_timeout)
	_hud.retry_pressed.connect(func() -> void: _start_round(GameFlow.start_new_game(randi())))
	_hud.endless_pressed.connect(func() -> void: _start_round(_game_flow.start_endless()))
	_arena.pitcher_ready.connect(_prepare_next_pitch)
	_arena.pitcher_entered.connect(%EntranceShow.play.bind(_camera, _arena.pitcher_ready))
	_shop.closed.connect(func() -> void: _arena.call_next_pitcher(_game_flow))
	_shop.closed.connect(func() -> void: _hud.show_new_pitcher(_game_flow))
	_shop.closed.connect(func() -> void: _celebration.show_status(_game_flow))
	# 手指按下那一刻就算，時機才不會多吃一段放開的時間。動畫跟投球的秒數走同一個固定步調，60Hz 和 120Hz 的手機才會一樣。
	_tap_area.button_down.connect(_on_swing_pressed)
	for animation: AnimationPlayer in [_pitcher_animation, _batter_animation]:
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	# 打者站哪裡要看擊球那一格球棒伸到哪：先擺出那一格（揮棒動畫的第 0 秒），球場那一層照擊球點把人挪到位。
	_batter_animation.play(SWING_ANIMATION)
	_batter_animation.seek(0.0, true)
	_field_view.stand_batter_at_contact()
	_arena.pitcher_set.connect(_field_view.mark_release.bind(THROW_ANIMATION, PITCHER_RELEASE_SEC))
	_celebration.take_over_crowd(%Stadium)
	_arena.take_over_pitcher(%Pitcher)
	_arena.pitcher_set.connect(BatterSwitch.show_fielders.bind(%Fielders, %Pitcher))
	BatterSwitch.show_fielders(%Fielders, %Pitcher)
	_start_round(_run_save.take_run(randi()))


func _physics_process(delta: float) -> void:
	if _phase == BattingPhase.WINDING_UP:
		_release_ball_if_thrown()
		return
	if _phase != BattingPhase.PITCHING and _phase != BattingPhase.BALL_PASSING:
		return
	_pitch_elapsed_sec += delta * _speed_scale
	_show_ball_at(_pitch_elapsed_sec)
	if not PitchPath.is_pitch_finished(_pitch_elapsed_sec, _pitch_type):
		return
	_field_view.hide_ball()
	if _phase == BattingPhase.PITCHING:
		_swing_outcome = TimingJudge.judge_no_swing()
		_record_swing()
	_phase = BattingPhase.SHOWING_RESULT
	_strike_zone.visible = true
	_target_marker.visible = true
	_show_result()
	BatterSwitch.play_reaction(_pitcher_animation, _swing_outcome.result, _game_flow.round_step)
	_celebration.show_pickoff(_game_flow)
	_sound.play_pitch_end(_game_flow.is_finished())
	_result_timer.start(RESULT_SHOW_SEC)


# 節點被改名或動畫被刪掉時，寧可整個畫面不投球，也不要投到一半才壞掉。
func _is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_pitcher_animation, _batter_animation, _hud, _shop]
	required_nodes += [_strike_zone, _field_view, _target_marker, _camera, _arena] as Array[Node]
	required_nodes += [_hit_effects, _hit_flight, _celebration, _tap_area, _sound] as Array[Node]
	required_nodes += [_prepare_timer, _result_timer] as Array[Node]
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("打擊畫面：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return (
		_hud.is_scene_complete()
		and _field_view.is_scene_complete()
		and _hit_effects.is_scene_complete()
		and _hit_flight.is_scene_complete()
		and _celebration.is_scene_complete()
		and _sound.is_scene_complete()
		and _arena.is_scene_complete()
		and _shop.is_scene_complete()
		and BatterSwitch.has_animation(_pitcher_animation, FieldView.IDLE_ANIMATION)
		and BatterSwitch.has_animation(_pitcher_animation, THROW_ANIMATION, PITCHER_RELEASE_SEC)
		and BatterSwitch.has_reactions(_pitcher_animation)
		and BatterSwitch.has_animation(_batter_animation, READY_ANIMATION)
		and BatterSwitch.has_animation(_batter_animation, LOAD_ANIMATION)
		and BatterSwitch.has_animation(_batter_animation, SWING_ANIMATION)
		and BatterSwitch.has_animation(_batter_animation, CHEER_ANIMATION)
	)


func _start_round(game_flow: GameFlow) -> void:
	_game_flow = game_flow
	_hud.hide_round_over()
	_celebration.start_round(_hud.get_best_score())
	_clear_result()
	_tap_area.mouse_filter = Control.MOUSE_FILTER_STOP
	_sound.play_round_start()
	_shop.open(_run_save.keep_run(_game_flow), _hud.get_locked_cards(), _run_save.take_notice())


func _prepare_next_pitch() -> void:
	_phase = BattingPhase.PREPARING
	_target_cell = PitchPath.calc_target_cell(randi())
	var pitcher_order := _game_flow.pitcher_order
	var score_left := _game_flow.get_target_score() - _game_flow.pitcher_score
	var bases := _game_flow.is_base_occupied
	var is_clutch := PitchBrain.is_clutch(bases, score_left, _game_flow.get_pitches_left())
	var brain := _game_flow.pitch_brain
	_pitch_type = brain.pick_pitch_type(_game_flow.get_rule(), pitcher_order, is_clutch, randi())
	_speed_scale = PitchSpeed.calc_speed_scale(_game_flow.pitch_count, randf(), pitcher_order)
	_field_view.hide_ball()
	_strike_zone.visible = true
	_camera.return_to_rest()
	# 落點先擺好不亮，球出手才跟圓環一起出現。
	_target_marker.global_position = _field_view.calc_target_cell_center_m(_target_cell)
	_target_marker.visible = false
	_hud.show_pitch_type(_pitch_type)
	_pitcher_animation.play(FieldView.IDLE_ANIMATION, PITCHER_RETURN_BLEND_SEC)
	_prepare_timer.start(PREPARE_SEC + _hud.count_last_pitches(_game_flow, HIT_CLEAR_SEC))


func _on_prepare_timer_timeout() -> void:
	if _phase != BattingPhase.PREPARING:
		return
	_phase = BattingPhase.WINDING_UP
	_celebration.stop()
	_hud.hide_result()  # 安打的球還在飛，字先收，這一球是哪一種才露得出來。
	_strike_zone.visible = false
	_pitcher_animation.play(THROW_ANIMATION, -1.0, THROW_PLAY_SPEED)


# 動畫一格可能已經播過頭一點：先把動作擺回剛好出手那一秒再放球，60Hz 和 120Hz 的手機才會一樣。
func _release_ball_if_thrown() -> void:
	if _pitcher_animation.current_animation != THROW_ANIMATION:
		push_error("打擊畫面：投手的投球動作被停掉或換掉了，等不到出手，停在不投球的狀態")
		_phase = BattingPhase.HALTED
		return
	if _pitcher_animation.current_animation_position < PITCHER_RELEASE_SEC:
		return
	_phase = BattingPhase.PITCHING
	_pitch_elapsed_sec = 0.0
	_pitcher_animation.seek(PITCHER_RELEASE_SEC, true)
	_batter_animation.play(LOAD_ANIMATION)
	_sound.play(BattingSound.Cue.PITCH)
	_show_ball_at(_pitch_elapsed_sec)


func _on_swing_pressed() -> void:
	if _phase != BattingPhase.PITCHING:
		return
	# 參考錄影按下揮棒那一格球棒已經水平打到球，所以揮棒動畫的第 0 秒就是擊球，前面沒有引棒。
	_batter_animation.play(SWING_ANIMATION)
	var contact_position_m := _field_view.aim_bat_at_ball(_target_cell)
	_hit_effects.play_swing(_field_view.get_batter_position_m(), contact_position_m)
	_swing_outcome = TimingJudge.judge_swing(_pitch_progress)
	_record_swing()
	_sound.play_swing(_swing_outcome.result, _gained_score)
	if _swing_outcome.result in GameFlow.STRIKE_RESULTS:
		_phase = BattingPhase.BALL_PASSING
		return
	_play_contact(contact_position_m)


func _record_swing() -> void:
	_gained_score = _game_flow.record_swing(_swing_outcome, PitchPath.is_special_pitch(_pitch_type))
	_game_flow.pitch_brain.record_ball(_game_flow.pitcher_order, _pitch_type, _swing_outcome.result)


# 打到球的定格。多米說過「被打即時沒敲出去」：按下這一格投來的球就換成打出去的球，大字、鏡頭一起到。只暫停打者的動畫，不動全域的時間：投手收勢、計時器、補間都照常走。
func _play_contact(contact_position_m: Vector3) -> void:
	_phase = BattingPhase.HIT_STOP
	_field_view.hide_ball()
	_target_marker.visible = false
	_batter_animation.seek(0.0, true)
	_batter_animation.pause()
	_show_result()
	if _swing_outcome.result == TimingJudge.SwingResult.FOUL:
		_hit_flight.play_foul(contact_position_m, _swing_outcome.sweet_spot_offset_progress > 0.0)
		_result_timer.start(HitFlight.FOUL_STOP_SEC)
		return
	var result := _swing_outcome.result
	_camera.push_in(contact_position_m, result)
	_hit_effects.play_hit_stop(result, contact_position_m, _field_view.get_pitcher_position_m())
	_result_timer.start(HitEffects.get_stop_sec(result))


# 定格結束：打者把棒子揮完，球飛出去，慶祝開始。投手被打爆也從這裡演，定格那段他被大字和光球整個蓋住。全壘打鏡頭跟上去看完；安打和界外球不等，直接準備下一球。界外球不斷連轟，但那一球自己不算連轟。
func _play_fly_out() -> void:
	var is_home_run := _swing_outcome.result == TimingJudge.SwingResult.HOME_RUN
	_batter_animation.play(CHEER_ANIMATION if is_home_run else SWING_ANIMATION)
	BatterSwitch.play_reaction(_pitcher_animation, _swing_outcome.result, _game_flow.round_step)
	_celebration.play(_swing_outcome.result, _game_flow.get_combo_count() if is_home_run else 0)
	_celebration.show_pickoff(_game_flow)
	if _swing_outcome.result != TimingJudge.SwingResult.FOUL:
		_hit_effects.play_follow_through(_field_view.get_batter_position_m())
		_hit_flight.play_fly_out(_hit_effects.get_contact_position_m(), _swing_outcome)
	_phase = BattingPhase.SHOWING_RESULT
	if not is_home_run:
		if _game_flow.round_step == GameFlow.RoundStep.BATTING:
			_prepare_next_pitch()
		_result_timer.start(HIT_CLEAR_SEC)
		return
	var landing_position_m := HitFlight.calc_landing_position_m(_swing_outcome)
	_camera.follow_ball(landing_position_m, HitFlight.HOME_RUN_FLY_SEC)
	_camera.shake_combo(_game_flow.get_combo_count())
	_hud.hide_result_text()
	_result_timer.start(Celebration.HOME_RUN_SEC)


# 同一個計時器等三種事：定格演完、結果字停夠、球飛遠。安打和界外球收字時下一球已經在準備了，收完就好。
func _on_result_timer_timeout() -> void:
	if _phase == BattingPhase.HIT_STOP:
		_play_fly_out()
		return
	_clear_result()
	if _game_flow.is_finished():
		_finish_round()
	elif _game_flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN:
		_camera.return_to_rest()
		_shop.open(_run_save.keep_run(_game_flow), _hud.get_locked_cards(), _run_save.take_notice())
	elif _phase == BattingPhase.SHOWING_RESULT:
		_prepare_next_pitch()


# 揮完棒停在最後一格，到這裡才回舉棒：馬上彈回去很假。
func _clear_result() -> void:
	_hud.hide_result()
	_hit_effects.hide_all()
	_batter_animation.play(READY_ANIMATION)


func _finish_round() -> void:
	_phase = BattingPhase.HALTED
	_run_save.clear_run()
	_target_marker.visible = false
	_tap_area.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 讓開，手指才點得到「再來一次」。
	_hud.show_round_over(_game_flow)


func _show_ball_at(elapsed_sec: float) -> void:
	_pitch_progress = PitchPath.calc_pitch_progress(elapsed_sec, _pitch_type)
	_field_view.show_ball_at(elapsed_sec, _pitch_type, _target_cell)
	var ring_fraction := FieldView.calc_lane_fraction(_pitch_progress)
	var is_green := TimingJudge.is_in_hit_window(_pitch_progress)
	_field_view.show_timing_ring(_target_cell, ring_fraction, is_green)
	var is_seen := PitchPath.is_ball_visible(_pitch_progress, _pitch_type)
	_target_marker.visible = is_seen and ring_fraction <= 1.0


func _show_result() -> void:
	_hud.show_result(_swing_outcome, _gained_score)
	_hud.show_pitch_speed(_pitch_type, _speed_scale)
	_hud.show_game_status(_game_flow)
	_arena.show_ball_result(_game_flow)
	_celebration.show_status(_game_flow)
