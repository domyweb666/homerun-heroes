class_name PitcherBody
extends RefCounted
## 投手的身體：人類、外星人、王牌自己的，全掛在同一個投手節點底下，換人只換露出哪一副。
## 外星人的頭和球衣、投球時身體讓開球路也在這裡。誰上場由擂台決定，反應和進場演哪一段在 BatterSwitch。

const HUMAN_SCENE: PackedScene = preload("res://features/batting/pitcher_model.tscn")
# 外星投手共用一副身體、骨架和動作，掛在投手底下，上場才露出來，見 show_pitcher。
const ALIEN_SCENE: PackedScene = preload("res://features/batting/alien_model.tscn")
const ALIEN_NAME: String = "Alien"
const ALIEN_BODY_NAME: String = "Body"
# 換別人上場時，人類的動作寄放在掛上去那副身體的播放器，用這個名字找回來。
const HUMAN_LIBRARY: StringName = &"human"
# 每位換一顆頭、換一張身體的貼圖。照投手名單的順序，第一位是慢郎中。
const ALIEN_HEAD_NAMES: Array[String] = [
	"Head", "HeadJelly", "HeadShell", "HeadTwin", "HeadBeetle", "HeadShadow"
]
const ALIEN_BODY_TEXTURES: Array[Texture2D] = [
	preload("res://features/batting/alien_rig_basecolor.png"),
	preload("res://features/batting/jelly_body.png"),
	preload("res://features/batting/shell_body.png"),
	preload("res://features/batting/twin_body.png"),
	preload("res://features/batting/beetle_body.png"),
	preload("res://features/batting/shadow_body.png"),
]
# 亮卡的大頭像，順序同上。
const ALIEN_FACES: Array[Texture2D] = [
	preload("res://features/batting/snail_face.png"),
	preload("res://features/batting/jelly_face.png"),
	preload("res://features/batting/shell_face.png"),
	preload("res://features/batting/twin_face.png"),
	preload("res://features/batting/beetle_face.png"),
	preload("res://features/batting/shadow_face.png"),
]
# 人類和王牌都不是外星人，要露出哪一副再看王牌是誰。
const NO_ALIEN_INDEX: int = -1
const PITCHER_BODY_NAME: String = "Armature"
# 出手和投球動作的名字、秒數都問打擊畫面，不另抄一份。
const BATTING_SCRIPT: GDScript = preload("res://features/batting/batting.gd")
# 投手的手離身體近，出手點靠中線，球會壓在自己身上飛。跨步時整個人往右移這麼多，
# 出手點才會落在畫面上原本定好的左右位置。每副身體的手不一樣遠，各量各的；模型重出要重量。
const HUMAN_STEP_ASIDE_M: float = 0.387
const ALIEN_STEP_ASIDE_M: float = 0.3285
# 有自己身體的王牌，一位一列：身體、亮卡的大頭像、跨步時往右移多少。每位王牌都要有一列。
const BOSS_BODIES: Dictionary[BossRules.Boss, Dictionary] = {
	BossRules.Boss.CHAMPION:
	{
		"scene": preload("res://features/batting/champion_model.tscn"),
		"face": preload("res://features/batting/champion_face.png"),
		"step_aside_m": 0.217,
	},
	BossRules.Boss.IRON_WALL:
	{
		"scene": preload("res://features/batting/iron_wall_model.tscn"),
		"face": preload("res://features/batting/iron_wall_face.png"),
		"step_aside_m": 0.242,
	},
	BossRules.Boss.QUICK:
	{
		"scene": preload("res://features/batting/quick_model.tscn"),
		"face": preload("res://features/batting/quick_face.png"),
		"step_aside_m": 0.316,
	},
	BossRules.Boss.MAGICIAN:
	{
		"scene": preload("res://features/batting/magician_model.tscn"),
		"face": preload("res://features/batting/magician_face.png"),
		"step_aside_m": 0.337,
	},
	BossRules.Boss.SEALER:
	{
		"scene": preload("res://features/batting/sealer_model.tscn"),
		"face": preload("res://features/batting/sealer_face.png"),
		"step_aside_m": 0.325,
	},
	BossRules.Boss.PICKOFF:
	{
		"scene": preload("res://features/batting/pickoff_model.tscn"),
		"face": preload("res://features/batting/pickoff_face.png"),
		"step_aside_m": 0.274,
	},
}
# 只往右移的話身體跟著手一起過去，球還是壓在身上（量過，比不移更糟）。所以球離手之後，
# 身體順勢往戴手套那邊倒這麼多，把球路讓出來。0.3 公尺不夠，0.5 公尺才乾淨。
const FALL_AWAY_M: float = 0.5
# 動作裡的秒數，投球播得比較快，實際約 0.3 秒倒完，趕在球飛低到身體的高度之前。
const FALL_AWAY_SEC: float = 0.4
# 負的是慢慢起步、慢慢停。
const STEP_EASING: float = -2.0
# 待機的前 0.6 秒是手套頓一下，每球都從頭播就每球都在動。循環改從頓完的地方開始，頓一下排到最後面。
const IDLE_QUIET_START_SEC: float = 0.6


## 球場那一層開場時叫一次：把外星人和王牌自己的身體掛到投手底下先藏著，每副身體投球時都讓開球路。
static func set_up_pitcher(pitcher: Node3D) -> Node3D:
	if pitcher == null:
		return pitcher
	_clear_ball_lane(pitcher, HUMAN_STEP_ASIDE_M / pitcher.scale.x, FALL_AWAY_M / pitcher.scale.x)
	_hang_body(pitcher, ALIEN_SCENE, ALIEN_NAME, ALIEN_STEP_ASIDE_M)
	for boss in BOSS_BODIES:
		var entry := BOSS_BODIES[boss]
		_hang_body(pitcher, entry["scene"], get_boss_body_name(boss), entry["step_aside_m"])
	return pitcher


## 直接拿王牌的編號當節點的名字，表裡才不用每一列再多取一個。
static func get_boss_body_name(boss: BossRules.Boss) -> String:
	return BossRules.Boss.find_key(boss)


## 人類的大頭像放在擂台的場景裡，這裡回 null。
static func get_own_face(boss: BossRules.Boss, alien_index: int) -> Texture2D:
	if BOSS_BODIES.has(boss):
		return BOSS_BODIES[boss]["face"]
	return null if alien_index == NO_ALIEN_INDEX else ALIEN_FACES[alien_index]


## 換投手只換看得到的身體和動作，節點和動畫播放器都是同一個：打擊畫面一開場就記住它們，換掉就投不出球。
## 每副身體的動作同名、骨頭同名，播放器改指向上場的那一副就好。
static func show_pitcher(pitcher: Node3D, boss: BossRules.Boss, alien_index: int) -> void:
	var is_boss := boss != BossRules.Boss.NONE
	var is_alien := alien_index != NO_ALIEN_INDEX
	var is_human := not is_boss and not is_alien
	var body_name := get_boss_body_name(boss) if is_boss else ALIEN_NAME
	var hung_body := pitcher.get_node_or_null(body_name) as Node3D
	if hung_body == null:
		push_error("投手身體：找不到 %s 的身體，不換人" % body_name)
		return
	if is_alien:
		dress_alien(hung_body, alien_index)
	var body := pitcher if is_human else hung_body
	if body == get_shown_model(pitcher):
		return
	var library_name := HUMAN_LIBRARY if is_human else &""
	var library := FieldView.find_animation_player(hung_body).get_animation_library(library_name)
	var animation_player := FieldView.find_animation_player(pitcher)
	animation_player.stop()
	animation_player.remove_animation_library(&"")
	animation_player.add_animation_library(&"", library)
	(pitcher.get_node(ALIEN_NAME) as Node3D).visible = is_alien
	for hung_boss in BOSS_BODIES:
		(pitcher.get_node(get_boss_body_name(hung_boss)) as Node3D).visible = hung_boss == boss
	(pitcher.get_node(PITCHER_BODY_NAME) as Node3D).visible = is_human
	animation_player.root_node = animation_player.get_path_to(body)


## 現在露出來的是哪一副身體，看播放器指著誰。出手點要在這一副的手上找。
static func get_shown_model(model: Node3D) -> Node3D:
	var player := FieldView.find_animation_player(model)
	return player.get_node(player.root_node) as Node3D if player else model


## 現在露出來的那副身體是哪個場景，外野手照這個掛。
static func get_shown_scene(pitcher: Node3D) -> PackedScene:
	var body := get_shown_model(pitcher)
	if body == pitcher:
		return HUMAN_SCENE
	if body.name == ALIEN_NAME:
		return ALIEN_SCENE
	return BOSS_BODIES[BossRules.Boss[String(body.name)]]["scene"]


## 身體的材質是球場那一層開場時換上的卡通上色，這裡只換它的貼圖。
static func dress_alien(alien: Node3D, alien_index: int) -> void:
	var body := alien.find_child(ALIEN_BODY_NAME) as MeshInstance3D
	var material := body.get_surface_override_material(0) as ShaderMaterial if body else null
	if material == null:
		push_error("人物開關：外星人 %s 的身體沒有卡通上色，不換人" % alien.name)
		return
	material.set_shader_parameter(FieldView.TOON_TEXTURE_PARAM, ALIEN_BODY_TEXTURES[alien_index])
	for head_index in ALIEN_HEAD_NAMES.size():
		var head := alien.find_child(ALIEN_HEAD_NAMES[head_index]) as Node3D
		head.visible = head_index == alien_index


static func _hang_body(
	pitcher: Node3D, scene: PackedScene, body_name: String, step_aside_m: float
) -> void:
	var body := scene.instantiate() as Node3D
	body.name = body_name
	body.visible = false
	pitcher.add_child(body)
	_clear_ball_lane(body, step_aside_m / pitcher.scale.x, FALL_AWAY_M / pitcher.scale.x)
	var human_library := FieldView.find_animation_player(pitcher).get_animation_library(&"")
	var animation_player := FieldView.find_animation_player(body)
	animation_player.add_animation_library(HUMAN_LIBRARY, human_library)
	if not animation_player.has_animation(BatterSwitch.FIELDER_READY_ANIMATION):
		BatterSwitch.borrow_ready(body, pitcher)


# 球路讓開寫成動作裡的一條位移軌：手和標記跟著身體一起動，球照樣從手上出去，接回待機時也會自己混回原位。
# 動作是模型檔共用的，外野手也在用，所以改的是複製出來的那一份。
static func _clear_ball_lane(body: Node3D, step_aside: float, fall_away: float) -> void:
	var animation_player := FieldView.find_animation_player(body)
	var throw_name: StringName = BATTING_SCRIPT.THROW_ANIMATION
	if (
		animation_player == null
		or not BatterSwitch.has_animation(
			animation_player, throw_name, BATTING_SCRIPT.PITCHER_RELEASE_SEC
		)
		or not BatterSwitch.has_animation(
			animation_player, FieldView.IDLE_ANIMATION, IDLE_QUIET_START_SEC
		)
		or not BatterSwitch.has_reactions(animation_player)
	):
		push_error("人物開關：立體投手的動作不齊，球路不讓開")
		return
	var throw := animation_player.get_animation(throw_name).duplicate() as Animation
	var release_sec: float = BATTING_SCRIPT.PITCHER_RELEASE_SEC
	var throw_track := _add_body_track(throw)
	throw.position_track_insert_key(throw_track, release_sec, Vector3.RIGHT * step_aside)
	throw.track_set_key_transition(throw_track, 1, STEP_EASING)
	var fallen_position := Vector3.RIGHT * (step_aside - fall_away)
	throw.position_track_insert_key(throw_track, release_sec + FALL_AWAY_SEC, fallen_position)
	var idle := _start_idle_quiet(animation_player.get_animation(FieldView.IDLE_ANIMATION))
	_add_body_track(idle)
	var library := animation_player.get_animation_library(&"").duplicate() as AnimationLibrary
	library.add_animation(throw_name, throw)
	library.add_animation(FieldView.IDLE_ANIMATION, idle)
	# 反應接在收勢後面，人就站在收勢倒過去的那個位置演，不然會橫移。
	for reaction_name in BatterSwitch.REACTION_ANIMATIONS:
		var reaction := animation_player.get_animation(reaction_name).duplicate() as Animation
		reaction.position_track_insert_key(_add_body_track(reaction), 0.0, fallen_position)
		library.add_animation(reaction_name, reaction)
	# 進場從頭到尾站在原位演，騰空和橫移寫在動作自己的骨盆上。
	for entrance: StringName in (
		BatterSwitch.BOSS_ENTRANCES.values() + BatterSwitch.ENTRANCES.values()
	):
		if animation_player.has_animation(entrance):
			var entering := animation_player.get_animation(entrance).duplicate() as Animation
			_add_body_track(entering)
			library.add_animation(entrance, entering)
	animation_player.remove_animation_library(&"")
	animation_player.add_animation_library(&"", library)


static func _add_body_track(animation: Animation) -> int:
	var track := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(track, NodePath(PITCHER_BODY_NAME))
	animation.position_track_insert_key(track, 0.0, Vector3.ZERO)
	animation.track_set_key_transition(track, 0, STEP_EASING)
	return track


static func _start_idle_quiet(idle: Animation) -> Animation:
	var quiet_idle := idle.duplicate() as Animation
	for track in idle.get_track_count():
		for key in range(idle.track_get_key_count(track) - 1, -1, -1):
			quiet_idle.track_remove_key(track, key)
		for key in idle.track_get_key_count(track):
			var key_sec := idle.track_get_key_time(track, key)
			quiet_idle.track_insert_key(
				track,
				fposmod(key_sec - IDLE_QUIET_START_SEC, idle.length),
				idle.track_get_key_value(track, key)
			)
	return quiet_idle
