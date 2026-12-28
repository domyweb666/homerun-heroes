class_name SwingShow
extends RefCounted
## 打到球之後的表演：定格那一下，和定格演完球飛出去、慶祝、鏡頭跟著看。2026-12-28 從 batting.gd 拆出來的，那邊 300 行滿了。
## 只管演。結果由打擊畫面傳進來，要演幾秒回傳給它；下一球什麼時候準備、字什麼時候收，還是打擊畫面決定。

const BATTING_SCRIPT: GDScript = preload("res://features/batting/batting.gd")

var _camera: BattingCamera = null
var _hit_effects: HitEffects = null
var _hit_flight: HitFlight = null
var _celebration: Celebration = null
var _pitcher_animation: AnimationPlayer = null
var _batter_animation: AnimationPlayer = null


func _init(
	camera: BattingCamera,
	hit_effects: HitEffects,
	hit_flight: HitFlight,
	celebration: Celebration,
	pitcher_animation: AnimationPlayer,
	batter_animation: AnimationPlayer
) -> void:
	_camera = camera
	_hit_effects = hit_effects
	_hit_flight = hit_flight
	_celebration = celebration
	_pitcher_animation = pitcher_animation
	_batter_animation = batter_animation


# 打到球的定格，回傳停幾秒。只暫停打者的動畫，不動全域的時間：投手收勢、計時器、補間都照常走。
func play_contact(
	outcome: TimingJudge.SwingOutcome, contact_position_m: Vector3, pitcher_position_m: Vector3
) -> float:
	_batter_animation.seek(0.0, true)
	_batter_animation.pause()
	if outcome.result == TimingJudge.SwingResult.FOUL:
		_hit_flight.play_foul(contact_position_m, outcome.sweet_spot_offset_progress > 0.0)
		return HitFlight.FOUL_STOP_SEC
	_camera.push_in(contact_position_m, outcome.result)
	_hit_effects.play_hit_stop(outcome.result, contact_position_m, pitcher_position_m)
	return HitEffects.get_stop_sec(outcome.result)


# 定格結束：打者把棒子揮完，球飛出去，慶祝開始，回傳演幾秒。投手被打爆也從這裡演，定格那段他被大字和光球整個蓋住。
# 全壘打鏡頭跟上去看完。界外球不斷連轟，但那一球自己不算連轟。
func play_fly_out(
	outcome: TimingJudge.SwingOutcome, game_flow: GameFlow, batter_position_m: Vector3
) -> float:
	var is_home_run := outcome.result == TimingJudge.SwingResult.HOME_RUN
	_batter_animation.play(
		BATTING_SCRIPT.CHEER_ANIMATION if is_home_run else BATTING_SCRIPT.SWING_ANIMATION
	)
	BatterSwitch.play_reaction(_pitcher_animation, outcome.result, game_flow.round_step)
	var combo_count := game_flow.get_combo_count() if is_home_run else 0
	_celebration.play(outcome.result, combo_count, game_flow.last_streak_score)
	_celebration.show_pickoff(game_flow)
	if outcome.result != TimingJudge.SwingResult.FOUL:
		_hit_effects.play_follow_through(batter_position_m)
		_hit_flight.play_fly_out(_hit_effects.get_contact_position_m(), outcome)
	if not is_home_run:
		return BATTING_SCRIPT.HIT_CLEAR_SEC
	_camera.follow_ball(HitFlight.calc_landing_position_m(outcome), HitFlight.HOME_RUN_FLY_SEC)
	_camera.shake_combo(game_flow.get_combo_count())
	return Celebration.HOME_RUN_SEC
