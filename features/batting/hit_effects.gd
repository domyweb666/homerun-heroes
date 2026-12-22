class_name HitEffects
extends Node3D
## 打中的表演，按下揮棒那一刻和定格期間的部分：擊球點的光球、往四周射的光線、投手頭上的驚嘆號、
## 揮棒的弧形殘影、按下揮棒那一刻繞著球棒的氣流、後腳揚起的塵土。
## 只管演。有沒有打中、是不是完美、擊球點在哪、打者和投手站哪裡都由打擊畫面傳進來，這裡不判定、不記帳。
## 定格結束飛出去的那顆球在 HitFlight。
## 數字照 .vibe/3D改版-技術約定.md 的「打中的表演」那一段，要調先改那一份。

# 定格幾秒照打出什麼分級，越值錢停越久（多米 2026-12-22：「安打就是小停頓一下」）。
# 參考錄影的普通打中停 6 格（一格 1/30 秒），拿來當中間那一級。全壘打原本 1.2 秒，多米嫌拖，2026-12-21 縮短。
# 沒列在這裡的結果沒有定格。界外球那一頓在 HitFlight。
const STOP_SECS: Dictionary[TimingJudge.SwingResult, float] = {
	TimingJudge.SwingResult.SINGLE: 0.12,
	TimingJudge.SwingResult.DOUBLE: 0.22,
	TimingJudge.SwingResult.HOME_RUN: 0.55,
}
const HIT_COLOR: Color = Color(0.15, 0.6, 1.0)
const PERFECT_COLOR: Color = Color(1.0, 0.82, 0.1)
# 光球的直徑。剛出來時跟球差不多大（看起來就是黏在球棒上的那顆球在發光），定格結束長到最大。
# 完美的長到普通的兩倍，定格那半秒才看得出它一直在變亮；再大會把球棒和打者的手整個蓋掉。
const ORB_START_SIZE_M: float = 0.3
const ORB_HIT_SIZE_M: float = 0.75
const ORB_PERFECT_SIZE_M: float = 1.5
# 定格結束光球留在擊球點縮掉，不跟著球走：畫面上才分得出「這裡被打到」和「球飛走了」。
const ORB_SHRINK_SEC: float = 0.15
const ORB_END_SIZE_M: float = 0.02
# 驚嘆號放在投手頭的左上方：投手投完會往前彎腰，放正上方會離頭太遠。
const SURPRISE_OFFSET_M: Vector3 = Vector3(-0.8, 2.6, 0.0)
const SURPRISE_POP_START_SCALE: float = 0.1
const SURPRISE_POP_SEC: float = 0.15
# 殘影是球棒收到頭頂、繞到背後那一段留下的弧。參考錄影在定格結束後第 2 格出現，留約 0.1 秒。
const SWING_ARC_DELAY_SEC: float = 0.05
const SWING_ARC_SEC: float = 0.1
# 弧的圓心在打者胸口、往投手那邊退一點，打者才會擋在它前面（身後閃過）。
const SWING_ARC_CENTER_OFFSET_M: Vector3 = Vector3(-0.25, 0.69, -0.35)
const SWING_ARC_RADIUS_M: float = 0.73
const SWING_ARC_WIDTH_M: float = 0.17
# 從鏡頭看：右邊比球棒打到球的高度高一點的地方起，繞過頭頂，到左邊腰的高度。
const SWING_ARC_START_DEG: float = 15.0
const SWING_ARC_END_DEG: float = 195.0
const SWING_ARC_SEGMENT_COUNT: int = 20
# 塵土從後腳（靠捕手那隻）的腳跟後面揚起來。放在腳底正中間會整團被打者的腿擋住。
const DUST_OFFSET_M: Vector3 = Vector3(-0.05, 0.08, 0.38)
# 氣流：幾條細白弧線繞著打者，沿球棒掃過來的那一圈，按下揮棒就出現，邊轉邊淡掉。有沒有打中都有。
const SWING_WIND_SEC: float = 0.3
const SWING_WIND_PAST_CONTACT_M: float = 0.2
const SWING_WIND_TURN_DEG: float = 35.0
# 每條弧線：半徑佔最外圈幾成、比擊球點高幾成半徑、從擊球方向往回幾度開始、超過幾度結束。
const SWING_WIND_STREAKS: Array[Vector4] = [
	Vector4(1.0, 0.0, -230.0, 12.0), Vector4(0.75, -0.1, -160.0, 6.0)
]
const SWING_WIND_WIDTH_SHARE: float = 0.045

var _tween: Tween = null
var _wind_tween: Tween = null
var _wind_material: StandardMaterial3D = null
var _glow_material: StandardMaterial3D = null

@onready var _orb: Node3D = %Orb
@onready var _rays: CPUParticles3D = %Rays
@onready var _surprise: Label3D = %Surprise
@onready var _swing_arc: MeshInstance3D = %SwingArc
@onready var _swing_wind: MeshInstance3D = %SwingWind
@onready var _dust: CPUParticles3D = %Dust
@onready var _orb_glow: MeshInstance3D = %OrbGlow


func _ready() -> void:
	if _orb_glow != null and _swing_wind != null:
		_wind_material = _swing_wind.material_override as StandardMaterial3D
		_glow_material = _orb_glow.material_override as StandardMaterial3D
	if not is_scene_complete():
		return
	_swing_arc.mesh = _build_swing_arc_mesh()
	_swing_wind.mesh = _build_swing_wind_mesh()


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_orb, _orb_glow, _rays, _surprise]
	required_nodes += [_swing_arc, _swing_wind, _dust] as Array[Node]
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("打中的表演：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	if _glow_material == null or _wind_material == null:
		push_error("打中的表演：光球或氣流沒有掛可以換顏色的材質")
		return false
	return true


static func get_stop_sec(result: TimingJudge.SwingResult) -> float:
	if not STOP_SECS.has(result):
		push_error("打中的表演：結果 %d 不是安打也不是全壘打，沒有定格" % result)
		return 0.0
	return STOP_SECS[result]


# 按下揮棒那一刻，打中、揮空都演。自己一條補間：打中的話同一格還會接定格的表演，不能被它停掉。
func play_swing(batter_position_m: Vector3, contact_position_m: Vector3) -> void:
	_dust.global_position = batter_position_m + DUST_OFFSET_M
	_dust.restart()
	var reach_m := contact_position_m - batter_position_m
	var radius_m := Vector2(reach_m.x, reach_m.z).length() + SWING_WIND_PAST_CONTACT_M
	var contact_rad := atan2(-reach_m.z, reach_m.x)
	_swing_wind.global_position = batter_position_m + Vector3.UP * reach_m.y
	_swing_wind.scale = Vector3.ONE * radius_m
	_swing_wind.visible = true
	if _wind_tween != null:
		_wind_tween.kill()
	_wind_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_swing_wind.rotation.y = contact_rad - deg_to_rad(SWING_WIND_TURN_DEG)
	_wind_tween.tween_property(_swing_wind, "rotation:y", contact_rad, SWING_WIND_SEC)
	_wind_tween.tween_property(_wind_material, "albedo_color:a", 0.0, SWING_WIND_SEC).from(1.0)


# 定格這一段：光球從擊球點長出來，剛好在定格結束時長到最大。
# 完美多了往四周射的光線和投手頭上的驚嘆號。
func play_hit_stop(
	result: TimingJudge.SwingResult, contact_position_m: Vector3, pitcher_position_m: Vector3
) -> void:
	var is_perfect := result == TimingJudge.SwingResult.HOME_RUN
	_glow_material.albedo_color = PERFECT_COLOR if is_perfect else HIT_COLOR
	_orb.global_position = contact_position_m
	_orb.scale = Vector3.ONE * ORB_START_SIZE_M
	_orb.visible = true
	var end_size_m := ORB_PERFECT_SIZE_M if is_perfect else ORB_HIT_SIZE_M
	var tween := _restart_tween()
	tween.tween_property(_orb, "scale", Vector3.ONE * end_size_m, get_stop_sec(result))
	if not is_perfect:
		return
	_rays.global_position = contact_position_m
	_rays.emitting = true
	_surprise.global_position = pitcher_position_m + SURPRISE_OFFSET_M
	_surprise.scale = Vector3.ONE * SURPRISE_POP_START_SCALE
	_surprise.visible = true
	(
		tween
		. tween_property(_surprise, "scale", Vector3.ONE, SURPRISE_POP_SEC)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


# 定格那段光球停在哪，打出去的球從這裡起飛。
func get_contact_position_m() -> Vector3:
	return _orb.global_position


# 定格結束：光球留在擊球點縮掉，打者身後閃一下弧形殘影。
func play_follow_through(batter_position_m: Vector3) -> void:
	_rays.emitting = false
	_surprise.visible = false
	_swing_arc.global_position = batter_position_m + SWING_ARC_CENTER_OFFSET_M
	var tween := _restart_tween()
	tween.tween_property(_orb, "scale", Vector3.ONE * ORB_END_SIZE_M, ORB_SHRINK_SEC)
	tween.tween_property(_orb, "visible", false, 0.0).set_delay(ORB_SHRINK_SEC)
	tween.tween_property(_swing_arc, "visible", true, 0.0).set_delay(SWING_ARC_DELAY_SEC)
	tween.tween_property(_swing_arc, "visible", false, 0.0).set_delay(
		SWING_ARC_DELAY_SEC + SWING_ARC_SEC
	)


# 結果字收掉時一起收乾淨。
func hide_all() -> void:
	if _tween != null:
		_tween.kill()
	_rays.emitting = false
	for effect_node: Node3D in [_orb, _surprise, _swing_arc, _swing_wind]:
		effect_node.visible = false


# 打擊的時間都在 physics 往前推，表演的補間也一樣，跟定格的計時器同一個步調。
# 同一段表演的補間一起跑；換下一段時上一段還沒跑完的直接停掉。
func _restart_tween() -> Tween:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	return _tween


# 兩頭尖、中間寬的彎月形，畫在面向鏡頭的平面上。Godot 沒有現成的弧形網格，所以用三角形帶排出來。
func _build_swing_arc_mesh() -> ImmediateMesh:
	var arc_mesh := ImmediateMesh.new()
	arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for segment_index in range(SWING_ARC_SEGMENT_COUNT + 1):
		var arc_share := float(segment_index) / SWING_ARC_SEGMENT_COUNT
		var angle_rad := deg_to_rad(lerpf(SWING_ARC_START_DEG, SWING_ARC_END_DEG, arc_share))
		var direction := Vector3.RIGHT.rotated(Vector3.BACK, angle_rad)
		var half_width_m := SWING_ARC_WIDTH_M * sin(arc_share * PI) * 0.5
		arc_mesh.surface_add_vertex(direction * (SWING_ARC_RADIUS_M - half_width_m))
		arc_mesh.surface_add_vertex(direction * (SWING_ARC_RADIUS_M + half_width_m))
	arc_mesh.surface_end()
	return arc_mesh


# 半徑 1 的幾條直立細帶，兩頭尖。大小和朝向由 play_swing 用節點的縮放和旋轉決定。
func _build_swing_wind_mesh() -> ImmediateMesh:
	var wind_mesh := ImmediateMesh.new()
	for streak in SWING_WIND_STREAKS:
		wind_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for segment_index in range(SWING_ARC_SEGMENT_COUNT + 1):
			var arc_share := float(segment_index) / SWING_ARC_SEGMENT_COUNT
			var angle_rad := deg_to_rad(lerpf(streak.z, streak.w, arc_share))
			var rim := Vector3(cos(angle_rad), streak.y / streak.x, -sin(angle_rad)) * streak.x
			var half_width := Vector3.UP * SWING_WIND_WIDTH_SHARE * sin(arc_share * PI) * 0.5
			wind_mesh.surface_add_vertex(rim - half_width)
			wind_mesh.surface_add_vertex(rim + half_width)
		wind_mesh.surface_end()
	return wind_mesh
