class_name BatterSwitch
extends RefCounted
## 場景裡擺好的人物要補的演出：外野手擺守備姿勢和換人、球棒對球、投手進場、漏球得意和被打爆的反應。
## 投手露出哪一副身體在 PitcherBody。
## 只換畫的是誰，球在哪、判定、時間都不經過這裡。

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
# 外野手的守備姿勢。人類和外星人的模型檔裡有，王牌沒有，見 borrow_ready。
const FIELDER_READY_ANIMATION: StringName = &"ready"
# 三個人各慢一點，才不會整齊劃一地晃。
const FIELDER_SPEED_STEP: float = 0.12
# 外野手的身體和頭壓暗這麼多，五顏六色才不會搶走對球和圓環的注意力。乘在貼圖上，手套和投手不壓。
const FIELDER_SHADE: Color = Color("b8bccc")
const HAND_BALL_NAME: String = "HandBall"
const SKELETON_PATH: NodePath = ^"Armature/Skeleton3D"
const TOE_BONE: String = "mixamorig_LeftToeBase"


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


## 球場那一層一律叫外野手播待機，所以開場時把他們的待機換成守備姿勢。
static func set_up_fielders(fielders: Node3D) -> Node3D:
	if fielders == null:
		return fielders
	for fielder: Node3D in fielders.get_children():
		var animation_player := FieldView.find_animation_player(fielder)
		if animation_player == null or not animation_player.has_animation(FIELDER_READY_ANIMATION):
			push_error("人物開關：外野手 %s 沒有守備動作，不換守備姿勢" % fielder.name)
			return fielders
		_hold_ready(fielder, animation_player.get_animation(FIELDER_READY_ANIMATION))
	return fielders


## 投手換人時跟著換，三位都跟場上的投手同一個角色。要在球場那一層換完卡通上色之後才叫得動。
## 只掛現在這一種：身體不一樣才拆掉重掛，六位外星人共用一副身體，換頭和球衣就好。
static func show_fielders(fielders: Node3D, pitcher: Node3D) -> void:
	var shown_body := PitcherBody.get_shown_model(pitcher)
	var body_scene := PitcherBody.get_shown_scene(pitcher)
	var pitcher_animation := FieldView.find_animation_player(pitcher)
	if not has_animation(pitcher_animation, FIELDER_READY_ANIMATION):
		return
	for old_fielder: Node3D in fielders.get_children():
		var fielder := old_fielder
		if old_fielder.scene_file_path != body_scene.resource_path:
			fielder = _replace_fielder(old_fielder, fielders, body_scene)
			_hold_ready(fielder, pitcher_animation.get_animation(FIELDER_READY_ANIMATION))
			FieldView.find_animation_player(fielder).play(FieldView.IDLE_ANIMATION)
		_dress_fielder(fielder, shown_body)


## 王牌的模型檔沒有守備姿勢，借人類那一份。骨頭同名，但每副骨架的骨頭自己轉的角度、腿長都不一樣，
## 直接套會扭到肩膀、陷進地裡。所以每根骨頭照兩邊 T 字站姿差的角度轉正，骨盆照身高縮放，最後讓腳踩回地上。
static func borrow_ready(body: Node3D, human: Node3D) -> void:
	var skeleton := body.get_node(SKELETON_PATH) as Skeleton3D
	var human_skeleton := human.get_node(SKELETON_PATH) as Skeleton3D
	var human_ready := FieldView.find_animation_player(human).get_animation(FIELDER_READY_ANIMATION)
	var ready := human_ready.duplicate() as Animation
	for track in ready.get_track_count():
		var bone := skeleton.find_bone(ready.track_get_path(track).get_concatenated_subnames())
		if ready.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_turn := _calc_rest_turn(skeleton, human_skeleton, bone)
		var parent := skeleton.get_bone_parent(bone)
		var parent_turn := _calc_rest_turn(skeleton, human_skeleton, parent).inverse()
		for key in ready.track_get_key_count(track):
			var human_turn: Quaternion = ready.track_get_key_value(track, key)
			ready.track_set_key_value(track, key, parent_turn * human_turn * bone_turn)
	var animation_player := FieldView.find_animation_player(body)
	animation_player.get_animation_library(&"").add_animation(FIELDER_READY_ANIMATION, ready)
	_plant_feet(animation_player, skeleton, human_skeleton)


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


static func _hold_ready(fielder: Node3D, ready: Animation) -> void:
	var ready_library := AnimationLibrary.new()
	ready_library.add_animation(FieldView.IDLE_ANIMATION, ready)
	var animation_player := FieldView.find_animation_player(fielder)
	animation_player.remove_animation_library(&"")
	animation_player.add_animation_library(&"", ready_library)
	animation_player.speed_scale = 1.0 - FIELDER_SPEED_STEP * fielder.get_index()
	# 守備姿勢把手上的球縮到看不見，但縮小了還是照畫，整顆收掉才省。
	(fielder.find_child(HAND_BALL_NAME) as Node3D).visible = false


# 站的位置、名字、排第幾個都接著用，舊的當場收掉。
static func _replace_fielder(
	old_fielder: Node3D, fielders: Node3D, body_scene: PackedScene
) -> Node3D:
	var fielder := body_scene.instantiate() as Node3D
	var order := old_fielder.get_index()
	fielder.transform = old_fielder.transform
	fielder.name = old_fielder.name
	fielders.remove_child(old_fielder)
	old_fielder.free()
	fielders.add_child(fielder)
	fielders.move_child(fielder, order)
	return fielder


# 照投手身上的穿：露哪顆頭、什麼材質都一樣，貼圖是同一份。材質要複製，不然壓暗會連投手一起暗。
static func _dress_fielder(fielder: Node3D, shown_body: Node3D) -> void:
	for part: MeshInstance3D in fielder.find_children("*", "MeshInstance3D"):
		var worn_part := shown_body.get_node(fielder.get_path_to(part)) as MeshInstance3D
		var is_held := part.name.begins_with(Arena.GLOVE_NAME) or part.name == HAND_BALL_NAME
		part.visible = worn_part.visible and part.name != HAND_BALL_NAME
		for surface_index in part.get_surface_override_material_count():
			var worn_material := worn_part.get_surface_override_material(surface_index)
			if worn_material == null:
				push_error("人物開關：投手的 %s 沒有卡通上色，外野手不換衣服" % part.name)
				return
			var material := worn_material.duplicate() as ShaderMaterial
			if not is_held:
				material.set_shader_parameter(FieldView.TOON_COLOR_PARAM, FIELDER_SHADE)
			part.set_surface_override_material(surface_index, material)


# 同一根骨頭，兩副骨架在 T 字站姿時差多少角度。最上面那根沒有上一層，傳 -1 進來，算沒差。
static func _calc_rest_turn(
	skeleton: Skeleton3D, human_skeleton: Skeleton3D, bone: int
) -> Quaternion:
	if bone < 0:
		return Quaternion.IDENTITY
	var human_bone := human_skeleton.find_bone(skeleton.get_bone_name(bone))
	var human_rest := human_skeleton.get_bone_global_rest(human_bone).basis
	var own_rest := skeleton.get_bone_global_rest(bone).basis
	return human_rest.get_rotation_quaternion().inverse() * own_rest.get_rotation_quaternion()


# 腿張開的角度每副骨架不一樣，光照身高縮放還會陷兩三公分，所以擺出第一格，量腳尖差多少再整段抬回來。
static func _plant_feet(
	animation_player: AnimationPlayer, skeleton: Skeleton3D, human_skeleton: Skeleton3D
) -> void:
	var ready := animation_player.get_animation(FIELDER_READY_ANIMATION)
	var hips := skeleton.get_parentless_bones()[0]
	var hips_track := ready.find_track(
		NodePath("%s:%s" % [SKELETON_PATH, skeleton.get_bone_name(hips)]),
		Animation.TYPE_POSITION_3D
	)
	var rest_m := skeleton.get_bone_rest(hips).origin
	var human_hips := human_skeleton.find_bone(skeleton.get_bone_name(hips))
	var human_rest_m := human_skeleton.get_bone_rest(human_hips).origin
	_move_keys(ready, hips_track, -human_rest_m, rest_m.y / human_rest_m.y, rest_m)
	animation_player.play(FIELDER_READY_ANIMATION)
	animation_player.seek(0.0, true)
	var toe := skeleton.find_bone(TOE_BONE)
	var sunk_m := skeleton.get_bone_global_rest(toe).origin.y
	sunk_m -= skeleton.get_bone_global_pose(toe).origin.y
	animation_player.stop()
	skeleton.reset_bone_poses()
	_move_keys(ready, hips_track, Vector3.ZERO, 1.0, Vector3.UP * sunk_m)


static func _move_keys(
	animation: Animation, track: int, before_m: Vector3, ratio: float, after_m: Vector3
) -> void:
	for key in animation.track_get_key_count(track):
		var position_m: Vector3 = animation.track_get_key_value(track, key)
		animation.track_set_key_value(track, key, (position_m + before_m) * ratio + after_m)
