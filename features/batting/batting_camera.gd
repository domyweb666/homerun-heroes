class_name BattingCamera
extends Camera3D
## 打擊畫面的鏡頭：站在本壘正後方往投手看，好球帶、本壘板、投手排在畫面左右正中間。
## 平常幾乎平視，球場佔滿整個畫面。
## 打中時往擊球點推近、歪一點、震一下；定格結束跟著打出去的球抬頭。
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
# 完美定格那 1.2 秒，鏡頭從打中的倍率慢慢再擠到這個倍率。
const PERFECT_ZOOM_SCALE: float = 1.6
# 震一下：鏡頭上下各偏這麼多公尺，越來越小，最後回正。每一下停這麼久。
const SHAKE_OFFSETS_M: Array[float] = [0.07, -0.05, 0.03, -0.015, 0.0]
const SHAKE_STEP_SEC: float = 0.034
# 跟球只轉到「正對著球」的這幾成：全轉過去球會停在畫面正中間，被結果大字蓋住。
const FOLLOW_TURN_SHARE: float = 0.7

# 打完到下一球之間鏡頭慢慢擺回平常的位置，不用暗場遮。要比投手動之前那一秒短。
const RETURN_SEC: float = 0.3

var _view_tween: Tween = null
var _shake_tween: Tween = null


func _ready() -> void:
	keep_aspect = Camera3D.KEEP_WIDTH
	reset_view()


# 回到平常的擺法。打中的推近、歪斜、跟球做到一半也直接停掉。
func reset_view() -> void:
	_stop_tweens()
	fov = REST_FOV_DEG
	position = REST_POSITION_M
	rotation_degrees = _calc_rest_rotation_deg(get_viewport().get_visible_rect().size)
	v_offset = 0.0


# 從現在的樣子慢慢回到 reset_view 的擺法。呼叫完的當下鏡頭已經在平常的位置，補間同一格才從舊的樣子開始走：
# 投球提示的點距要照平常的鏡頭算，緊接著呼叫就算得對。
func return_to_rest() -> void:
	var start_fov_deg := fov
	var start_rotation_deg := rotation_degrees
	var start_v_offset_m := v_offset
	reset_view()
	_view_tween = _create_physics_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_view_tween.tween_property(self, "fov", fov, RETURN_SEC).from(start_fov_deg)
	_view_tween.tween_property(self, "rotation_degrees", rotation_degrees, RETURN_SEC).from(
		start_rotation_deg
	)
	_view_tween.tween_property(self, "v_offset", v_offset, RETURN_SEC).from(start_v_offset_m)


func _stop_tweens() -> void:
	for tween: Tween in [_view_tween, _shake_tween]:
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


# 打中那一下：往擊球點推近、歪一點、震一下。完美的話接著在定格期間慢慢再往前擠。
# 要在平常的擺法下呼叫，推近是從現在的鏡頭算起的。
func push_in(contact_position_m: Vector3, is_perfect: bool) -> void:
	_view_tween = _create_physics_tween()
	_tween_zoom(contact_position_m, CONTACT_ZOOM_SCALE, CONTACT_ZOOM_SEC)
	if is_perfect:
		_view_tween.chain()
		_tween_zoom(
			contact_position_m, PERFECT_ZOOM_SCALE, HitEffects.PERFECT_STOP_SEC - CONTACT_ZOOM_SEC
		)
	_shake_tween = _create_physics_tween()
	for shake_offset_m in SHAKE_OFFSETS_M:
		_shake_tween.chain().tween_property(self, "v_offset", shake_offset_m, SHAKE_STEP_SEC)


# 定格結束：鏡頭擺正，跟著打出去的球抬頭。球是先快後慢，鏡頭也先快後慢才跟得上。
func follow_ball(target_position_m: Vector3, follow_sec: float) -> void:
	if _view_tween != null:
		_view_tween.kill()
	var look_rotation_rad := global_transform.looking_at(target_position_m).basis.get_euler()
	var follow_rotation_rad := rotation.lerp(look_rotation_rad, FOLLOW_TURN_SHARE)
	follow_rotation_rad.z = 0.0
	_view_tween = _create_physics_tween()
	(
		_view_tween
		. tween_property(self, "rotation", follow_rotation_rad, follow_sec)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_OUT)
	)


# 放大 zoom_scale 倍，而且擊球點留在畫面上原本的位置（像把畫面以擊球點為中心放大）。
# 視角縮小之後，擊球點離畫面中心的角度要跟著縮，所以鏡頭得朝擊球點轉過去一點。
# 從鏡頭現在的擺法算起，所以完美的兩段都要在補間開始跑之前排好。
func _tween_zoom(contact_position_m: Vector3, zoom_scale: float, zoom_sec: float) -> void:
	var contact_local_m := to_local(contact_position_m)
	var right_slope := contact_local_m.x / -contact_local_m.z
	var up_slope := contact_local_m.y / -contact_local_m.z
	var zoomed_rotation_rad := Vector3(
		rotation.x + atan(up_slope) - atan(up_slope / zoom_scale),
		rotation.y - atan(right_slope) + atan(right_slope / zoom_scale),
		deg_to_rad(CONTACT_ROLL_DEG)
	)
	var zoomed_fov_deg := rad_to_deg(atan(tan(deg_to_rad(fov) * 0.5) / zoom_scale)) * 2.0
	_view_tween.tween_property(self, "rotation", zoomed_rotation_rad, zoom_sec)
	_view_tween.tween_property(self, "fov", zoomed_fov_deg, zoom_sec)


# 打擊的時間都在 physics 往前推，鏡頭的補間也一樣，跟定格的計時器同一個步調。
func _create_physics_tween() -> Tween:
	return create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
