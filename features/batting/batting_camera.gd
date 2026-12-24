class_name BattingCamera
extends Camera3D
## 打擊畫面的鏡頭：站在本壘正後方往投手看，好球帶、本壘板、投手排在畫面左右正中間。
## 平常幾乎平視，球場佔滿整個畫面。
## 打中時往擊球點推近、歪一點、震一下；定格結束跟著打出去的球抬頭，全壘打再整個畫面震動。
## 擊球點在哪、球飛去哪由打擊畫面傳進來；定格幾秒問 HitEffects。
## 數字照 .vibe/3D改版-技術約定.md 的「鏡頭」「打中的表演」兩段，要調先改那一份。

# 多米 2026-12-15 選的鏡頭 E：「打擊要在中間」「打擊區要再拉近點，放大點」。站在本壘正後方、不左右轉，
# 好球帶才會在畫面正中間；離好球帶 4.8 公尺、高 1.2 公尺，比舊的擺法近又低，打擊區看起來大。
# 這組數字是 Blender 示意圖算的，進遊戲量過構圖對得上。代價是照擊球點對位站在 x = -1.04 的舊打者，
# 身體有一半在畫面左邊外面，舉棒和抬腳時球棒也會被切掉；之後換新打者站到 x = -0.8 才會整個進畫面。
const REST_POSITION_M: Vector3 = Vector3(0.0, 1.2, 4.8)
# 左右的視角，跟示意圖同一個。直向手機有長有短，固定左右、上下跟著螢幕長，長手機只多看到天空和地面。
const REST_FOV_DEG: float = 27.0
# 往下看 2 度，好球帶中心在 v 0.60，結果字和球速的位置（batting_hud.tscn 的 CenterBoard）照這個角度擺。
# 畫面最下面兩成只剩本壘後方的紅土，手指放那裡擋不到東西。
# 這是 9:16 的角度，比它長的螢幕見 BOTTOM_EDGE_MAX_DOWN_DEG。
const REST_ROTATION_DEG: Vector3 = Vector3(-2.0, 0.0, 0.0)
# 畫面下緣最多只能看到水平線以下這麼多度。左右視角固定，螢幕越長上下看得越多，
# 往下看 2 度的話 19.5:9 的下緣會看到水平以下 29.5 度，框外正上方那一格的球收掉時（水平以下 27.8 度，現在只投框內，比這個寬鬆）
# 還在畫面裡，看起來像憑空消失。所以長螢幕改成少往下看，讓下緣停在這裡；9:16 的下緣只到 25.1 度，照舊 2 度。
# 留 0.5 度的餘裕。換投手模型（出手點變了）要重量，量法見 .vibe/3D改版-技術約定.md 的「鏡頭」。
const BOTTOM_EDGE_MAX_DOWN_DEG: float = 27.3
# 打中那一下整個畫面放大的倍率。用縮小視角來放大，鏡頭不往前走：遠處的投手和球場跟著一起變大，
# 跟參考錄影一樣；鏡頭真的往前走的話只有近的打者變大。
const CONTACT_ZOOM_SCALE: float = 1.35
# 參考錄影打中那一格鏡頭就已經推到位，這裡用兩格（60Hz）推過去，看得出「推」又不拖。
const CONTACT_ZOOM_SEC: float = 0.034
const CONTACT_ROLL_DEG: float = 3.0
# 完美定格的那段時間，鏡頭從打中的倍率慢慢再擠到這個倍率。
const PERFECT_ZOOM_SCALE: float = 1.6
# 震一下：鏡頭上下各偏這麼多公尺，越來越小，最後回正。這是沒分級之前的大小，現在當基準。
const SHAKE_OFFSETS_M: Array[float] = [0.07, -0.05, 0.03, -0.015, 0.0]
# 打出什麼震多大：基準的幾倍（多米 2026-12-22：「震動幅度會隨著越高價值越高」）。沒列在這裡的結果不推近、不震。
const SHAKE_SCALES: Dictionary[TimingJudge.SwingResult, float] = {
	TimingJudge.SwingResult.SINGLE: 0.6,
	TimingJudge.SwingResult.DOUBLE: 1.2,
	TimingJudge.SwingResult.HOME_RUN: 2.0,
}
# 每一下停這麼久，越值錢震越久：五下加起來約 0.17、0.25、0.33 秒。
# 都是 60Hz 的整數格（2、3、4 格）。試過 1.5 格，每一下的最高點落在兩格中間，量到的幅度只剩六成。
const SHAKE_STEP_SECS: Dictionary[TimingJudge.SwingResult, float] = {
	TimingJudge.SwingResult.SINGLE: 0.034,
	TimingJudge.SwingResult.DOUBLE: 0.05,
	TimingJudge.SwingResult.HOME_RUN: 0.067,
}
# 跟球只轉到「正對著球」的這幾成：全轉過去球會停在畫面正中間，被結果大字蓋住。
const FOLLOW_TURN_SHARE: float = 0.42
# 全壘打飛出去的震動。這時畫面上多半是遠處的看台和夜空，鏡頭左右上下移幾公分根本看不出來，
# 所以主要靠轉角度，位移只讓近的打者跟著晃。單支的大小，加上連轟每多一支多多少；到上限就不再加，再大會暈。
const HOME_RUN_SHAKE_DEG: float = 0.4
const COMBO_SHAKE_STEP_DEG: float = 0.16
const MAX_SHAKE_DEG: float = 1.3
const HOME_RUN_SHAKE_SEC: float = 0.4
const COMBO_SHAKE_STEP_SEC: float = 0.05
# 要在 Celebration.HOME_RUN_SEC 之前停下來，下一球的鏡頭才是穩的。
const MAX_SHAKE_SEC: float = 0.75
# 上下、左右、歪斜各用不一樣快的波，震起來才不會像在畫圓。一秒幾下，震動不用亂數，免得動到球路的那一組。
const SHAKE_WAVES_PER_SEC: Vector3 = Vector3(13.0, 10.0, 7.0)
const SHAKE_ROLL_SCALE: float = 1.5
# 角度每 1 度，鏡頭跟著移這麼多公尺。
const SHAKE_OFFSET_M_PER_DEG: float = 0.04

# 打完到下一球之間鏡頭慢慢擺回平常的位置，不用暗場遮。要比 batting.gd 的 PREPARE_SEC 短。
const RETURN_SEC: float = 0.3

# 新投手進場的近景：鏡頭真的走到投手面前，低低地往上看，伸向鏡頭的手才會變大。打者和球棒都在鏡頭後面，擋不到。
const ENTRANCE_FOV_DEG: float = 40.0
# 對準的地方擺在畫面多高（從上往下幾成）。底下三成多是投手卡，所以比正中間高。
const ENTRANCE_AIM_SCREEN_SHARE: float = 0.4
# 繞到旁邊時跟著歪一點，斜的畫面比較有力。
const ENTRANCE_ROLL_PER_YAW: float = -0.25
# 砸地那一下放大幾倍、多久彈回來。
const PUNCH_ZOOM_SCALE: float = 0.3
const PUNCH_BACK_SEC: float = 0.3
const LANDING_SHAKE_SEC: float = 0.25

var _view_tween: Tween = null
var _shake_tween: Tween = null
var _zoom_tween: Tween = null
# 鏡頭朝哪裡、震動偏多少分開記，最後才加起來：跟球和震動同時在動，都直接改 rotation 會互相蓋掉。
var _view_rotation_rad: Vector3 = Vector3.ZERO:
	set(view_rotation_rad):
		_view_rotation_rad = view_rotation_rad
		rotation = _view_rotation_rad + _shake_rotation_rad
var _shake_rotation_rad: Vector3 = Vector3.ZERO


func _ready() -> void:
	keep_aspect = Camera3D.KEEP_WIDTH
	reset_view()


# 回到平常的擺法。打中的推近、歪斜、跟球做到一半也直接停掉。
func reset_view() -> void:
	_stop_tweens()
	fov = REST_FOV_DEG
	position = REST_POSITION_M
	var rest_rotation_deg := _calc_rest_rotation_deg(get_viewport().get_visible_rect().size)
	_view_rotation_rad = rest_rotation_deg * deg_to_rad(1.0)
	_set_shake(Vector3.ZERO)


# 從現在的樣子慢慢回到 reset_view 的擺法。呼叫完的當下鏡頭已經在平常的位置，補間同一格才從舊的樣子開始走：
# 投球提示的點距要照平常的鏡頭算，緊接著呼叫就算得對。
func return_to_rest() -> void:
	var start_fov_deg := fov
	var start_rotation_rad := rotation
	var start_v_offset_m := v_offset
	var start_position_m := position
	reset_view()
	_view_tween = _create_physics_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_view_tween.tween_property(self, "fov", fov, RETURN_SEC).from(start_fov_deg)
	_view_tween.tween_property(self, "_view_rotation_rad", _view_rotation_rad, RETURN_SEC).from(
		start_rotation_rad
	)
	_view_tween.tween_property(self, "v_offset", v_offset, RETURN_SEC).from(start_v_offset_m)
	_view_tween.tween_property(self, "position", position, RETURN_SEC).from(start_position_m)


# 直接切到投手的近景，不慢慢推：這一刻商店剛關，看不出是切的，進場才來得及從第一格看起。用 return_to_rest 回去。
# shots 一列一個鏡頭：第幾秒、離投手幾公尺、比他腳底高幾公尺、繞幾度、對準多高，見 entrance_beats.json。
func show_entrance(pitcher_position_m: Vector3, shots: Array) -> void:
	reset_view()
	fov = ENTRANCE_FOV_DEG
	_view_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var last_sec := 0.0
	var last_shot := Vector4.ZERO
	for shot: Array in shots:
		var sec := shot[0] as float
		var next_shot := Vector4(shot[1], shot[2], shot[3], shot[4])
		if sec > 0.0:
			var move := _view_tween.tween_method(
				_frame_pitcher.bind(pitcher_position_m), last_shot, next_shot, sec - last_sec
			)
			move.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:
			_frame_pitcher(next_shot, pitcher_position_m)
		last_sec = sec
		last_shot = next_shot


func _frame_pitcher(shot: Vector4, pitcher_position_m: Vector3) -> void:
	var yaw_rad := deg_to_rad(shot.z)
	var screen_size_px := get_viewport().get_visible_rect().size
	var aim_up_widths := (0.5 - ENTRANCE_AIM_SCREEN_SHARE) * screen_size_px.y / screen_size_px.x
	var aim_up_rad := atan(aim_up_widths * 2.0 * tan(deg_to_rad(ENTRANCE_FOV_DEG) * 0.5))
	position = pitcher_position_m + Vector3(0.0, shot.y, shot.x).rotated(Vector3.UP, yaw_rad)
	var look_up_rad := atan2(shot.w - shot.y, shot.x) - aim_up_rad
	_view_rotation_rad = Vector3(look_up_rad, yaw_rad, yaw_rad * ENTRANCE_ROLL_PER_YAW)


# 砸地那一下：猛然放大再彈回來。
func punch_in(strength: float) -> void:
	if _zoom_tween != null:
		_zoom_tween.kill()
	_zoom_tween = _create_physics_tween()
	var punched_fov_deg := ENTRANCE_FOV_DEG / (1.0 + PUNCH_ZOOM_SCALE * strength)
	var back := _zoom_tween.tween_property(self, "fov", ENTRANCE_FOV_DEG, PUNCH_BACK_SEC)
	back.from(punched_fov_deg).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


# 投手落地、踏步的那一震。
func shake_landing(shake_deg: float) -> void:
	if _shake_tween != null:
		_shake_tween.kill()
	_shake_tween = _create_physics_tween()
	_shake_tween.tween_method(
		_shake_at.bind(shake_deg, LANDING_SHAKE_SEC), 0.0, LANDING_SHAKE_SEC, LANDING_SHAKE_SEC
	)


func _stop_tweens() -> void:
	for tween: Tween in [_view_tween, _shake_tween, _zoom_tween]:
		if tween != null:
			tween.kill()


# 平常往下看幾度：照 9:16 的 2 度，但畫面下緣不能低過 BOTTOM_EDGE_MAX_DOWN_DEG。
static func _calc_rest_rotation_deg(screen_size_px: Vector2) -> Vector3:
	if screen_size_px.x <= 0.0 or screen_size_px.y <= 0.0:
		push_error("打擊鏡頭：畫面大小不合法（%s），照 9:16 的角度擺" % screen_size_px)
		return REST_ROTATION_DEG
	var half_height_deg := rad_to_deg(
		atan(tan(deg_to_rad(REST_FOV_DEG) * 0.5) * screen_size_px.y / screen_size_px.x)
	)
	var look_down_deg := minf(-REST_ROTATION_DEG.x, BOTTOM_EDGE_MAX_DOWN_DEG - half_height_deg)
	return Vector3(-look_down_deg, 0.0, 0.0)


# 長螢幕往下看得少，球場在畫面上比 9:16 再低這麼多。結果大字照這個跟著往下，才不會蓋住外野看板。
static func calc_extra_drop_px(screen_size_px: Vector2) -> float:
	var look_down_deg := -_calc_rest_rotation_deg(screen_size_px).x
	var focal_length_px := screen_size_px.x * 0.5 / tan(deg_to_rad(REST_FOV_DEG) * 0.5)
	return (
		focal_length_px * (tan(deg_to_rad(-REST_ROTATION_DEG.x)) - tan(deg_to_rad(look_down_deg)))
	)


# 打中那一下：往擊球點推近、歪一點、震一下，震多大多久看打出什麼。全壘打接著在定格期間慢慢再往前擠。
# 要在平常的擺法下呼叫，推近是從現在的鏡頭算起的。
func push_in(contact_position_m: Vector3, result: TimingJudge.SwingResult) -> void:
	if not SHAKE_SCALES.has(result):
		push_error("打擊鏡頭：結果 %d 不是安打也不是全壘打，不推近" % result)
		return
	_view_tween = _create_physics_tween()
	_tween_zoom(contact_position_m, CONTACT_ZOOM_SCALE, CONTACT_ZOOM_SEC)
	if result == TimingJudge.SwingResult.HOME_RUN:
		var squeeze_sec := HitEffects.get_stop_sec(result) - CONTACT_ZOOM_SEC
		_view_tween.chain()
		_tween_zoom(contact_position_m, PERFECT_ZOOM_SCALE, squeeze_sec)
	_shake_tween = _create_physics_tween()
	for shake_offset_m in SHAKE_OFFSETS_M:
		var offset_m := shake_offset_m * SHAKE_SCALES[result]
		_shake_tween.chain().tween_property(self, "v_offset", offset_m, SHAKE_STEP_SECS[result])


# 定格結束：鏡頭擺正，跟著打出去的球抬頭。球是先快後慢，鏡頭也先快後慢才跟得上。
func follow_ball(target_position_m: Vector3, follow_sec: float) -> void:
	if _view_tween != null:
		_view_tween.kill()
	var look_rotation_rad := global_transform.looking_at(target_position_m).basis.get_euler()
	var follow_rotation_rad := _view_rotation_rad.lerp(look_rotation_rad, FOLLOW_TURN_SHARE)
	follow_rotation_rad.z = 0.0
	_view_tween = _create_physics_tween()
	(
		_view_tween
		. tween_property(self, "_view_rotation_rad", follow_rotation_rad, follow_sec)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_OUT)
	)


# 全壘打飛出去那一刻整個畫面震動，越震越小。跟 follow_ball 一起跑，誰先呼叫都可以。
# combo_count 是全壘打連到第幾支，沒連起來是 0。
func shake_combo(combo_count: int) -> void:
	if _shake_tween != null:
		_shake_tween.kill()
	var shake_deg := calc_shake_deg(combo_count)
	var shake_sec := calc_shake_sec(combo_count)
	_shake_tween = _create_physics_tween()
	_shake_tween.tween_method(_shake_at.bind(shake_deg, shake_sec), 0.0, shake_sec, shake_sec)


static func calc_shake_deg(combo_count: int) -> float:
	return minf(HOME_RUN_SHAKE_DEG + COMBO_SHAKE_STEP_DEG * combo_count, MAX_SHAKE_DEG)


static func calc_shake_sec(combo_count: int) -> float:
	return minf(HOME_RUN_SHAKE_SEC + COMBO_SHAKE_STEP_SEC * combo_count, MAX_SHAKE_SEC)


# 震到第幾秒。最後一格剛好回到 0，不會突然彈回去。用餘弦，第一格就偏到最大，才有「被打到」的感覺。
func _shake_at(elapsed_sec: float, shake_deg: float, shake_sec: float) -> void:
	var remaining := 1.0 - elapsed_sec / shake_sec
	var wave_rad := SHAKE_WAVES_PER_SEC * TAU * elapsed_sec
	var wave := Vector3(cos(wave_rad.x), -cos(wave_rad.y), SHAKE_ROLL_SCALE * cos(wave_rad.z))
	_set_shake(wave * shake_deg * remaining * remaining)


func _set_shake(shake_rotation_deg: Vector3) -> void:
	_shake_rotation_rad = shake_rotation_deg * deg_to_rad(1.0)
	_view_rotation_rad = _view_rotation_rad
	v_offset = shake_rotation_deg.x * SHAKE_OFFSET_M_PER_DEG
	h_offset = shake_rotation_deg.y * SHAKE_OFFSET_M_PER_DEG


# 放大 zoom_scale 倍，而且擊球點留在畫面上原本的位置（像把畫面以擊球點為中心放大）。
# 視角縮小之後，擊球點離畫面中心的角度要跟著縮，所以鏡頭得朝擊球點轉過去一點。
# 從鏡頭現在的擺法算起，所以完美的兩段都要在補間開始跑之前排好。
func _tween_zoom(contact_position_m: Vector3, zoom_scale: float, zoom_sec: float) -> void:
	var contact_local_m := to_local(contact_position_m)
	var right_slope := contact_local_m.x / -contact_local_m.z
	var up_slope := contact_local_m.y / -contact_local_m.z
	var zoomed_rotation_rad := Vector3(
		_view_rotation_rad.x + atan(up_slope) - atan(up_slope / zoom_scale),
		_view_rotation_rad.y - atan(right_slope) + atan(right_slope / zoom_scale),
		deg_to_rad(CONTACT_ROLL_DEG)
	)
	var zoomed_fov_deg := rad_to_deg(atan(tan(deg_to_rad(fov) * 0.5) / zoom_scale)) * 2.0
	_view_tween.tween_property(self, "_view_rotation_rad", zoomed_rotation_rad, zoom_sec)
	_view_tween.tween_property(self, "fov", zoomed_fov_deg, zoom_sec)


# 打擊的時間都在 physics 往前推，鏡頭的補間也一樣，跟定格的計時器同一個步調。
func _create_physics_tween() -> Tween:
	return create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
