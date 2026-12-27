class_name EntranceShow
extends Node3D
## 新投手進場的表演：特效、聲音、手機震動、叫鏡頭怎麼動。每位第幾秒出什麼、欄位的意思都寫在 entrance_beats.json。
## 只管演。誰上場、演哪一段由投手擂台決定，人物的動作在模型檔裡。演完或被點掉，intro_over 一響就全部收乾淨。

enum Fx { DARK, RUSH, BOLT, RAY, SLAM, SQUASH, DUST, SMOKE, SWIRL, LEVITATE, AURA, SEAL, WARD, PIT }

const SHEET: JSON = preload("res://features/batting/entrance_beats.json")
# 砸地先停這麼久才噴塵土和石塊，跟動作的停格一起，才有「打到東西」的感覺。
const STOP_SEC: float = 0.06
const FADE_SEC: float = 0.18
const SLAM_SHAKE_DEG: float = 1.7
const DUST_SHAKE_DEG: float = 0.4
const RING_SEC: float = 0.34
const RING_START_M: Vector3 = Vector3(0.5, 1.1, 0.5)
const RING_END_M: Vector3 = Vector3(4.6, 0.15, 4.6)
const BOLT_SEC: float = 0.16
const BOLT_GLOW: float = 0.28
const SWIRL_TURNS_PER_SEC: float = 5.0
const FLOATING_GRAVITY: Vector3 = Vector3(0.0, 0.3, 0.0)
const FALLING_GRAVITY: Vector3 = Vector3(0.0, -22.0, 0.0)
# 人動得比這快才有拖尾，拉的長度是這麼多秒前的位置。
const TRAIL_MIN_M_PER_SEC: float = 8.0
const TRAIL_SEC: float = 0.11
const SILENT_DB: float = -60.0
# 站直時骨盆離腳底多高。
const STAND_HIP_M: float = 1.4

var _tweens: Array[Tween] = []
var _sound_tween: Tween = null
var _camera: BattingCamera = null
var _pitcher: Node3D = null
var _pitcher_scale: Vector3 = Vector3.ONE
var _skeleton: Skeleton3D = null
var _last_hips_m: Vector3 = Vector3.ZERO

@onready var _effects: Node3D = %Effects
@onready var _backdrop: MeshInstance3D = %Backdrop
@onready var _crack: MeshInstance3D = %Crack
@onready var _aura: MeshInstance3D = %Aura
@onready var _ring: MeshInstance3D = %Ring
@onready var _star: MeshInstance3D = %Star
@onready var _bolt: MeshInstance3D = %Bolt
@onready var _trail: MeshInstance3D = %Trail
@onready var _swirl: Node3D = %Swirl
@onready var _seal: MeshInstance3D = %Seal
@onready var _dust: CPUParticles3D = %Dust
@onready var _rocks: CPUParticles3D = %Rocks
@onready var _floating_rocks: CPUParticles3D = %FloatingRocks
@onready var _smoke: CPUParticles3D = %Smoke
@onready var _embers: CPUParticles3D = %Embers
@onready var _scene_animations: AnimationPlayer = %SceneAnimations
@onready var _sounds: Node = %Sounds
@onready var _volumes_db: Array = _sounds.get_children().map(
	func(player: AudioStreamPlayer) -> float: return player.volume_db
)
@onready var _fx_players: Dictionary[Fx, Callable] = {
	Fx.DARK: _fade_backdrop.bind(&"dark"),
	Fx.RUSH: _fade_backdrop.bind(&"rush"),
	Fx.BOLT: _play_bolt.bind(_bolt),
	Fx.RAY: _play_bolt.bind(%Ray),
	Fx.SLAM: _play_slam,
	Fx.SQUASH: _squash_pitcher,
	Fx.DUST: _play_dust,
	Fx.SMOKE: _play_smoke,
	Fx.SWIRL: _play_swirl,
	Fx.LEVITATE: _play_levitate,
	Fx.AURA: _play_aura,
	Fx.SEAL: _play_seal.bind(_seal),
	Fx.WARD: _play_seal.bind(%Ward),
	Fx.PIT: _play_seal.bind(%Pit),
}


func _ready() -> void:
	stop_show()


# 人移動得快的時候身後拉一條拖尾，煙塵跟著他的腳走，人在半空中就從半空中冒。
func _physics_process(delta: float) -> void:
	var hips_m := _calc_hips_m()
	var velocity := (hips_m - _last_hips_m) / delta
	_last_hips_m = hips_m
	_smoke.global_position = hips_m - Vector3.UP * minf(STAND_HIP_M, hips_m.y - _effects.position.y)
	_trail.visible = velocity.length() > TRAIL_MIN_M_PER_SEC
	if not _trail.visible:
		return
	var away := (hips_m - _camera.global_position).normalized()
	var side := velocity.cross(away).normalized()
	_trail.global_basis = Basis(side, -velocity * TRAIL_SEC, -away)
	_trail.global_position = hips_m + away * 0.5


# 這一位的那一段，沒寫的項目用預設的。
static func get_entry(entrance: StringName) -> Dictionary:
	var sheet := SHEET.data as Dictionary
	if not sheet.has(entrance):
		push_error("進場秀：entrance_beats.json 裡沒有 %s，照預設的演" % entrance)
	return (sheet.get(entrance, {}) as Dictionary).merged(sheet["default"] as Dictionary)


func play(entrance: StringName, pitcher: Node3D, camera: BattingCamera, intro_over: Signal) -> void:
	stop_show()
	_reset_sounds()
	if not intro_over.is_connected(stop_show):
		intro_over.connect(stop_show, CONNECT_ONE_SHOT)
	_pitcher = pitcher
	_pitcher_scale = pitcher.scale
	_camera = camera
	_skeleton = PitcherBody.get_shown_model(pitcher).get_node("Armature/Skeleton3D") as Skeleton3D
	_last_hips_m = _calc_hips_m()
	_effects.global_position = pitcher.global_position
	var entry := get_entry(entrance)
	_paint(Color(entry["color"] as String), Color(entry["smoke_color"] as String))
	_camera.show_entrance(pitcher.global_position, entry["shots"] as Array)
	var tween := _start_tween()
	for beat: Dictionary in entry["beats"]:
		tween.tween_callback(_play_beat.bind(beat)).set_delay(beat["sec"] as float)
	var fade := tween.tween_method(_set_shader.bind(_crack, &"fade"), 1.0, 0.0, FADE_SEC)
	fade.set_delay((entry["total_sec"] as float) - FADE_SEC)
	set_physics_process(true)


# 馬上收乾淨：特效全收、人的大小還原、聲音很快淡掉。演完了再叫一次也沒關係。
func stop_show() -> void:
	set_physics_process(false)
	_scene_animations.stop()
	for tween in _tweens:
		tween.kill()
	_tweens.clear()
	for effect_node: Node3D in _effects.get_children():
		effect_node.visible = false
		if effect_node is CPUParticles3D:
			(effect_node as CPUParticles3D).emitting = false
	for param: StringName in [&"dark", &"rush", &"burst", &"glow"]:
		_set_shader(0.0, _backdrop, param)
	_set_shader(0.0, _aura, &"power")
	_set_shader(1.0, _crack, &"fade")
	if _pitcher != null:
		_pitcher.scale = _pitcher_scale
		_fade_sounds()
	_pitcher = null


func _play_beat(beat: Dictionary) -> void:
	for fx_name: String in beat.get("fx", {}):
		_fx_players[Fx[fx_name]].call(beat["fx"][fx_name] as float)
	if beat.has("scene_animation"):
		_scene_animations.play(beat["scene_animation"] as String)
	if beat.has("sound"):
		(_sounds.get_node(beat["sound"] as String) as AudioStreamPlayer).play()
	if beat.has("vibrate_msec"):
		Input.vibrate_handheld(beat["vibrate_msec"] as int, 1.0)


# 壓暗（dark）和往上刷的速度線（rush）：0 沒有，1 全滿。
func _fade_backdrop(strength: float, param: StringName) -> void:
	_backdrop.visible = true
	_tween_shader(_backdrop, param, strength, FADE_SEC)


# 一閃就收細不見：天上劈下來的雷、射向一壘的光（RAY）。數字是多粗，1 以上才照亮背景（一秒最多亮兩次）。
func _play_bolt(size: float, bolt: MeshInstance3D) -> void:
	bolt.visible = true
	bolt.scale = Vector3(-signf(bolt.scale.x) * size, 1.0, 1.0)
	var tween := _start_tween()
	tween.tween_property(bolt, "scale:x", bolt.scale.x * 0.1, BOLT_SEC).set_ease(Tween.EASE_IN)
	tween.tween_property(bolt, "visible", false, 0.0).set_delay(BOLT_SEC)
	_tween_shader(_backdrop, &"glow", 0.0, BOLT_SEC).from(BOLT_GLOW if size >= 1.0 else 0.0)


# 砸地：裂痕、撞擊星（再大會蓋成整片白）、集中線、鏡頭猛推先到，停一下才噴塵土、石塊、衝擊波。數字是多大。
func _play_slam(size: float) -> void:
	_camera.punch_in(size)
	_camera.shake_landing(SLAM_SHAKE_DEG * size)
	_crack.visible = true
	_crack.scale = Vector3.ONE * size
	_tween_shader(_crack, &"reveal", 1.0, STOP_SEC).from(0.0)
	_tween_shader(_backdrop, &"burst", 0.0, RING_SEC).from(1.0)
	_star.visible = true
	_star.scale = Vector3.ONE * minf(size, 1.0)
	var tween := _start_tween()
	tween.tween_callback(_throw_dirt.bind(size)).set_delay(STOP_SEC)
	var grow := tween.tween_property(_ring, "scale", RING_END_M * size, RING_SEC).from(RING_START_M)
	grow.set_delay(STOP_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_ring, "visible", false, 0.0).set_delay(STOP_SEC + RING_SEC)


func _throw_dirt(size: float) -> void:
	_star.visible = false
	_ring.visible = true
	_dust.position = Vector3.ZERO
	_spray(_dust, size)
	_spray(_rocks, size)


# 高矮變成幾倍再彈回來，寬度跟著補，體積看起來不變。小於 1 是壓扁，大於 1 是拉長。
func _squash_pitcher(height: float) -> void:
	_pitcher.scale = _pitcher_scale * Vector3(1.0 / sqrt(height), height, 1.0 / sqrt(height))
	var back := _start_tween().tween_property(_pitcher, "scale", _pitcher_scale, FADE_SEC)
	back.set_delay(STOP_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# 輕的落地、踏步：只有一圈塵土，數字是多大。
func _play_dust(size: float) -> void:
	_dust.global_position = _smoke.global_position
	_spray(_dust, size)
	_camera.shake_landing(DUST_SHAKE_DEG * size)


# 腳邊一路冒煙，數字是冒幾秒。
func _play_smoke(smoke_sec: float) -> void:
	_spray(_smoke, 1.0)
	_start_tween().tween_property(_smoke, "emitting", false, 0.0).set_delay(smoke_sec)


# 塵土漩渦和鼓起來的土堆，數字是轉幾秒，最後往外甩開。
func _play_swirl(swirl_sec: float) -> void:
	_swirl.visible = true
	var tween := _start_tween()
	tween.tween_property(_swirl, "scale", Vector3.ONE, FADE_SEC).from(Vector3.ONE * 0.1)
	_swirl.rotation.y = 0.0
	tween.tween_property(_swirl, "rotation:y", TAU * SWIRL_TURNS_PER_SEC * swirl_sec, swirl_sec)
	tween.tween_property(_swirl, "visible", false, 0.0).set_delay(swirl_sec)


# 石塊從地上浮起來，數字是浮幾秒，時間到一起掉下去。
func _play_levitate(hover_sec: float) -> void:
	_floating_rocks.gravity = FLOATING_GRAVITY
	_spray(_floating_rocks, 1.0)
	var drop := _start_tween().tween_property(_floating_rocks, "gravity", FALLING_GRAVITY, 0.0)
	drop.set_delay(hover_sec)


# 身上往上竄的氣焰，數字是多高，0 是熄掉。
func _play_aura(power: float) -> void:
	_aura.visible = true
	_embers.visible = true
	_embers.emitting = power > 0.0
	_tween_shader(_aura, &"power", power, FADE_SEC)


# 彈出來的一片：腳下的法陣、身前的法陣（WARD）、地上的黑影漩渦（PIT）。數字是多大，再叫一次就變成新的大小。
func _play_seal(size: float, plate: MeshInstance3D) -> void:
	var start := plate.scale if plate.visible else Vector3.ONE * 0.1
	plate.visible = true
	var pop := _start_tween().tween_property(plate, "scale", Vector3.ONE * size, FADE_SEC)
	pop.from(start).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spray(particles: CPUParticles3D, size: float) -> void:
	particles.scale = Vector3.ONE * size
	particles.visible = true
	particles.restart()


func _paint(color: Color, smoke_color: Color) -> void:
	for tinted: MeshInstance3D in [_ring, _star, _bolt, _trail, _seal, _aura, _crack, _backdrop]:
		(tinted.material_override as ShaderMaterial).set_shader_parameter(&"flame_color", color)
	_embers.color = color
	_dust.color = smoke_color
	_smoke.color = smoke_color


func _calc_hips_m() -> Vector3:
	var hips_pose := _skeleton.get_bone_global_pose(_skeleton.find_bone("mixamorig_Hips"))
	return _skeleton.global_transform * hips_pose.origin


func _set_shader(amount: float, mesh_node: MeshInstance3D, param: StringName) -> void:
	(mesh_node.material_override as ShaderMaterial).set_shader_parameter(param, amount)


func _tween_shader(
	mesh_node: MeshInstance3D, param: StringName, amount: float, sec: float
) -> PropertyTweener:
	var path := NodePath("shader_parameter/" + param)
	return _start_tween().tween_property(mesh_node.material_override, path, amount, sec)


func _fade_sounds() -> void:
	_sound_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	for player: AudioStreamPlayer in _sounds.get_children():
		_sound_tween.tween_property(player, "volume_db", SILENT_DB, FADE_SEC)
	_sound_tween.chain().tween_callback(_reset_sounds)


func _reset_sounds() -> void:
	if _sound_tween != null:
		_sound_tween.kill()
	for player: AudioStreamPlayer in _sounds.get_children():
		player.stop()
		player.volume_db = _volumes_db[player.get_index()]


# 打擊的時間都在 physics 往前推，表演的補間也一樣。開過的都記著，收的時候一起停。
func _start_tween() -> Tween:
	var tween := create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tweens.append(tween)
	return tween
