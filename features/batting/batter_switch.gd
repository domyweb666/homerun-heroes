class_name BatterSwitch
extends RefCounted
## 場景裡擺好的人物開場時要補的設定：投手掛上外星人、投球時讓開球路，外野手擺守備姿勢。
## 外星投手和外野手換人、球棒對球、投手漏球得意和被打爆的反應也在這裡。
## 只換畫的是誰，球在哪、判定、時間都不經過這裡。

# 外星投手共用一副身體、骨架和動作，掛在投手底下，上場才露出來，見 show_pitcher。
const ALIEN_SCENE: PackedScene = preload("res://features/batting/alien_model.tscn")
const ALIEN_NAME: String = "Alien"
const ALIEN_BODY_NAME: String = "Body"
# 每位換一顆頭、換一張身體的貼圖。照投手名單的順序，第一位是慢郎中。最後一位影子的頭還沒建模，不在裡面。
const ALIEN_HEAD_NAMES: Array[String] = ["Head", "HeadJelly", "HeadShell", "HeadTwin", "HeadBeetle"]
const ALIEN_BODY_TEXTURES: Array[Texture2D] = [
	preload("res://features/batting/alien_rig_basecolor.png"),
	preload("res://features/batting/jelly_body.png"),
	preload("res://features/batting/shell_body.png"),
	preload("res://features/batting/twin_body.png"),
	preload("res://features/batting/beetle_body.png"),
]
# 王牌和還沒建模的影子用原本的人類。
const HUMAN_INDEX: int = -1
const PITCHER_BODY_NAME: String = "Armature"
# 出手和投球動作的名字、秒數都問打擊畫面，不另抄一份。
const BATTING_SCRIPT: GDScript = preload("res://features/batting/batting.gd")
# 投手的手離身體近，出手點靠中線，球會壓在自己身上飛。跨步時整個人往右移這麼多，
# 出手點才會落在畫面上原本定好的左右位置。兩副身體的手不一樣遠，各量各的；模型重出要重量。
const HUMAN_STEP_ASIDE_M: float = 0.387
const ALIEN_STEP_ASIDE_M: float = 0.3285
# 只往右移的話身體跟著手一起過去，球還是壓在身上（量過，比不移更糟）。所以球離手之後，
# 身體順勢往戴手套那邊倒這麼多，把球路讓出來。0.3 公尺不夠，0.5 公尺才乾淨。
const FALL_AWAY_M: float = 0.5
# 動作裡的秒數，投球播得比較快，實際約 0.3 秒倒完，趕在球飛低到身體的高度之前。
const FALL_AWAY_SEC: float = 0.4
# 負的是慢慢起步、慢慢停。
const STEP_EASING: float = -2.0
# 待機的前 0.6 秒是手套頓一下，每球都從頭播就每球都在動。循環改從頓完的地方開始，頓一下排到最後面。
const IDLE_QUIET_START_SEC: float = 0.6
# 投手的反應：打者漏球他得意，被打全壘打或打到過關他崩潰。
const SMUG_ANIMATION: StringName = &"smug"
const BEATEN_ANIMATION: StringName = &"beaten_hold_head"
const REACTION_ANIMATIONS: Array[StringName] = [SMUG_ANIMATION, BEATEN_ANIMATION]
# 結果字只停 0.35 秒，收勢要很快換成反應，重點姿勢才看得到。
const REACTION_BLEND_SEC: float = 0.08
# 新投手上場演的那一段，每位不一樣。王牌先看王牌那張表，不是王牌才看名單。
const BOSS_ENTRANCES: Dictionary[BossRules.Boss, StringName] = {
	BossRules.Boss.IRON_WALL: &"enter_shield",
	BossRules.Boss.QUICK: &"enter_dash",
	BossRules.Boss.MAGICIAN: &"enter_bow",
	BossRules.Boss.SEALER: &"enter_seal",
	BossRules.Boss.CHAMPION: &"enter_quake",
	BossRules.Boss.PICKOFF: &"enter_pickoff",
}
const ENTRANCES: Dictionary[BossRules.Pitcher, StringName] = {
	BossRules.Pitcher.TERMINATOR: &"enter_slam",
	BossRules.Pitcher.SLOWPOKE: &"enter_yawn",
	BossRules.Pitcher.FLOATER: &"enter_float",
	BossRules.Pitcher.SPINNER: &"enter_spin",
	BossRules.Pitcher.TWINS: &"enter_double",
	BossRules.Pitcher.BRAKER: &"enter_skid",
	BossRules.Pitcher.SHADOW: &"enter_shadow",
}
# 外野手跟外星投手是同一個模型，守備姿勢也在裡面，叫這個名字。
const FIELDER_READY_ANIMATION: StringName = &"ready"
# 三個人各慢一點，才不會整齊劃一地晃。
const FIELDER_SPEED_STEP: float = 0.12
# 外野手的身體和頭壓暗這麼多，五顏六色才不會搶走對球和圓環的注意力。乘在貼圖上，投手不壓。
const FIELDER_SHADE: Color = Color("b8bccc")
const HAND_BALL_NAME: String = "HandBall"


## 球場那一層開場時叫一次：把外星人掛到投手底下先藏著，兩副身體投球時都讓開球路。
static func set_up_pitcher(pitcher: Node3D) -> Node3D:
	if pitcher == null:
		return pitcher
	var alien := ALIEN_SCENE.instantiate() as Node3D
	alien.name = ALIEN_NAME
	alien.visible = false
	pitcher.add_child(alien)
	var body_scale := pitcher.scale.x
	_clear_ball_lane(pitcher, HUMAN_STEP_ASIDE_M / body_scale, FALL_AWAY_M / body_scale)
	_clear_ball_lane(alien, ALIEN_STEP_ASIDE_M / body_scale, FALL_AWAY_M / body_scale)
	return pitcher


## 換投手只換看得到的身體和動作，節點和動畫播放器都是同一個：打擊畫面一開場就記住它們，換掉就投不出球。
## 兩副身體的動作同名、骨頭同名，播放器改指向上場的那一副就好。
static func show_pitcher(pitcher: Node3D, alien_index: int) -> void:
	var alien := pitcher.get_node_or_null(ALIEN_NAME) as Node3D
	if alien == null:
		return
	var is_alien := alien_index != HUMAN_INDEX
	if is_alien:
		_dress_alien(alien, alien_index)
	if alien.visible == is_alien:
		return
	var animation_player := FieldView.find_animation_player(pitcher)
	var alien_player := FieldView.find_animation_player(alien)
	if animation_player == null or alien_player == null:
		push_error("人物開關：投手或外星人的模型沒有動畫，投手不換人")
		return
	# 收起來的那一副動作寄放在外星人的播放器，兩邊對調，下次換回來才找得到。
	var next_library := alien_player.get_animation_library(&"")
	var previous_library := animation_player.get_animation_library(&"")
	animation_player.stop()
	for player: AnimationPlayer in [animation_player, alien_player]:
		player.remove_animation_library(&"")
	animation_player.add_animation_library(&"", next_library)
	alien_player.add_animation_library(&"", previous_library)
	alien.visible = is_alien
	(pitcher.get_node(PITCHER_BODY_NAME) as Node3D).visible = not is_alien
	animation_player.root_node = animation_player.get_path_to(alien if is_alien else pitcher)


static func has_reactions(animation_player: AnimationPlayer) -> bool:
	return REACTION_ANIMATIONS.all(
		func(reaction: StringName) -> bool: return has_animation(animation_player, reaction)
	)


static func get_entrance(game_flow: GameFlow) -> StringName:
	var roster_pitcher := BossRules.calc_roster_pitcher(game_flow.pitcher_order)
	return BOSS_ENTRANCES.get(game_flow.get_boss(), ENTRANCES[roster_pitcher])


## 回傳演的是哪一段。演完停在最後一格，等打擊畫面準備第一球時混回待機。
static func play_entrance(pitcher: Node3D, game_flow: GameFlow) -> StringName:
	var entrance := get_entrance(game_flow)
	var animation_player := FieldView.find_animation_player(pitcher)
	if has_animation(animation_player, entrance):
		animation_player.play(entrance)
		animation_player.advance(0.0)
	return entrance


## 界外球和沒打到過關的安打不反應，照舊演完收勢。播完停在最後一格，等打擊畫面準備下一球時混回待機。
static func play_reaction(
	animation_player: AnimationPlayer,
	result: TimingJudge.SwingResult,
	round_step: GameFlow.RoundStep
) -> void:
	var is_beaten := round_step in [GameFlow.RoundStep.PITCHER_BEATEN, GameFlow.RoundStep.CLEARED]
	if result in GameFlow.STRIKE_RESULTS:
		animation_player.play(SMUG_ANIMATION, REACTION_BLEND_SEC)
	elif is_beaten or result == TimingJudge.SwingResult.HOME_RUN:
		animation_player.play(BEATEN_ANIMATION, REACTION_BLEND_SEC)


## 現在露出來的是哪一副身體。出手點要在這一副的手上找。
static func get_shown_model(model: Node3D) -> Node3D:
	var alien := model.get_node_or_null(ALIEN_NAME) as Node3D
	return alien if alien != null and alien.visible else model


## 球場那一層一律叫外野手播待機，所以開場時把他們的待機換成守備姿勢。
static func set_up_fielders(fielders: Node3D) -> Node3D:
	if fielders == null:
		return fielders
	for fielder: Node3D in fielders.get_children():
		var animation_player := FieldView.find_animation_player(fielder)
		if animation_player == null or not animation_player.has_animation(FIELDER_READY_ANIMATION):
			push_error("人物開關：外野手 %s 沒有守備動作，不換守備姿勢" % fielder.name)
			return fielders
		var ready_library := AnimationLibrary.new()
		ready_library.add_animation(
			FieldView.IDLE_ANIMATION, animation_player.get_animation(FIELDER_READY_ANIMATION)
		)
		animation_player.remove_animation_library(&"")
		animation_player.add_animation_library(&"", ready_library)
		animation_player.speed_scale = 1.0 - FIELDER_SPEED_STEP * fielder.get_index()
		# 守備姿勢把手上的球縮到看不見，但縮小了還是照畫，整顆收掉才省。
		(fielder.find_child(HAND_BALL_NAME) as Node3D).visible = false
	return fielders


## 投手換人時跟著換：從場上那位投手的下一位外星人開始，照順序各挑一位，所以三位不重複、也不會撞到投手。
## 人類投手上場時從第一位外星人挑起。要在球場那一層換完卡通上色之後才叫得動。
static func show_fielders(fielders: Node3D, pitcher: Node3D) -> void:
	var first_index := _find_pitcher_alien_index(pitcher) + 1
	for fielder: Node3D in fielders.get_children():
		var alien_index := (first_index + fielder.get_index()) % ALIEN_HEAD_NAMES.size()
		_dress_alien(fielder, alien_index)
		for part_name: String in [ALIEN_BODY_NAME, ALIEN_HEAD_NAMES[alien_index]]:
			var part := fielder.find_child(part_name) as MeshInstance3D
			var material := part.get_surface_override_material(0) as ShaderMaterial
			if material == null:
				push_error("人物開關：外野手 %s 的 %s 沒有卡通上色，不壓暗" % [fielder.name, part_name])
				return
			material.set_shader_parameter(FieldView.TOON_COLOR_PARAM, FIELDER_SHADE)


## 回傳球棒碰到球的位置。
static func aim_bat(batter: Node3D, ball_position_m: Vector3, cell_center_m: Vector3) -> Vector3:
	if batter is BatterModel:
		return (batter as BatterModel).aim_bat(ball_position_m, cell_center_m)
	push_error("打者開關：場景裡的打者不是立體打者，球棒不對球，光球放在落點")
	return cell_center_m


static func has_animation(
	animation_player: AnimationPlayer, animation_name: StringName, min_length_sec: float = 0.0
) -> bool:
	if not animation_player.has_animation(animation_name):
		push_error("打擊畫面：模型裡找不到動畫「%s」" % animation_name)
		return false
	if animation_player.get_animation(animation_name).length < min_length_sec:
		push_error("打擊畫面：動畫「%s」不到 %s 秒" % [animation_name, min_length_sec])
		return false
	return true


# 場上的投手是第幾位外星人，看他露出哪一顆頭。人類回 HUMAN_INDEX。
static func _find_pitcher_alien_index(pitcher: Node3D) -> int:
	var alien := pitcher.get_node_or_null(ALIEN_NAME) as Node3D
	if alien == null or not alien.visible:
		return HUMAN_INDEX
	return ALIEN_HEAD_NAMES.find_custom(
		func(head_name: String) -> bool: return (alien.find_child(head_name) as Node3D).visible
	)


# 身體的材質是球場那一層開場時換上的卡通上色，這裡只換它的貼圖。
static func _dress_alien(alien: Node3D, alien_index: int) -> void:
	var body := alien.find_child(ALIEN_BODY_NAME) as MeshInstance3D
	var material := body.get_surface_override_material(0) as ShaderMaterial if body else null
	if material == null:
		push_error("人物開關：外星人 %s 的身體沒有卡通上色，不換人" % alien.name)
		return
	material.set_shader_parameter(FieldView.TOON_TEXTURE_PARAM, ALIEN_BODY_TEXTURES[alien_index])
	for head_index in ALIEN_HEAD_NAMES.size():
		var head := alien.find_child(ALIEN_HEAD_NAMES[head_index]) as Node3D
		head.visible = head_index == alien_index


# 球路讓開寫成動作裡的一條位移軌：手和標記跟著身體一起動，球照樣從手上出去，接回待機時也會自己混回原位。
# 動作是模型檔共用的，外野手也在用，所以改的是複製出來的那一份。
static func _clear_ball_lane(body: Node3D, step_aside: float, fall_away: float) -> void:
	var animation_player := FieldView.find_animation_player(body)
	var throw_name: StringName = BATTING_SCRIPT.THROW_ANIMATION
	if (
		animation_player == null
		or not has_animation(animation_player, throw_name, BATTING_SCRIPT.PITCHER_RELEASE_SEC)
		or not has_animation(animation_player, FieldView.IDLE_ANIMATION, IDLE_QUIET_START_SEC)
		or not has_reactions(animation_player)
	):
		push_error("人物開關：立體投手的動作不齊，球路不讓開")
		return
	var throw := animation_player.get_animation(throw_name).duplicate() as Animation
	var release_sec: float = BATTING_SCRIPT.PITCHER_RELEASE_SEC
	var throw_track := _add_body_track(throw)
	throw.position_track_insert_key(throw_track, release_sec, Vector3.RIGHT * step_aside)
	throw.track_set_key_transition(throw_track, 1, STEP_EASING)
	throw.position_track_insert_key(
		throw_track, release_sec + FALL_AWAY_SEC, Vector3.RIGHT * (step_aside - fall_away)
	)
	var idle := _start_idle_quiet(animation_player.get_animation(FieldView.IDLE_ANIMATION))
	_add_body_track(idle)
	var library := animation_player.get_animation_library(&"").duplicate() as AnimationLibrary
	library.add_animation(throw_name, throw)
	library.add_animation(FieldView.IDLE_ANIMATION, idle)
	# 反應接在收勢後面，人就站在收勢倒過去的那個位置演，不然會橫移。
	for reaction_name in REACTION_ANIMATIONS:
		var reaction := animation_player.get_animation(reaction_name).duplicate() as Animation
		var fallen_position := Vector3.RIGHT * (step_aside - fall_away)
		reaction.position_track_insert_key(_add_body_track(reaction), 0.0, fallen_position)
		library.add_animation(reaction_name, reaction)
	# 進場從頭到尾站在原位演，騰空和橫移寫在動作自己的骨盆上。
	for entrance: StringName in BOSS_ENTRANCES.values() + ENTRANCES.values():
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
