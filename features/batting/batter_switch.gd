class_name BatterSwitch
extends Control
## 暫時的比較開關：按一下在「平面、立體」之間換，打者、投手、外野手一起換，讓多米兩版都打來比。
## 打擊畫面一開場就把人都記住了，所以換人是整個畫面重新載入，這一輪從頭來。
## 只換畫的是誰，球在哪、判定、時間都不經過這裡。
## 多米選定之後，這個場景和腳本拆掉，球場那一層改回直接拿選上的那一種人物。

enum Look { FLAT, MODEL }

const LOOK_TEXTS: Dictionary[Look, String] = {
	Look.FLAT: "人物：平面",
	Look.MODEL: "人物：立體",
}
const NEXT_LOOKS: Dictionary[Look, Look] = {
	Look.FLAT: Look.MODEL,
	Look.MODEL: Look.FLAT,
}
const MODEL_SCENE: PackedScene = preload("res://features/batting/batter_model.tscn")
const PITCHER_SCENE: PackedScene = preload("res://features/batting/pitcher_model.tscn")
# 外星投手共用一副身體、骨架和動作，掛在立體投手底下，上場才露出來，見 show_pitcher。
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
# 外野手跟投手是同一個模型，守備姿勢也在裡面，叫這個名字。
const FIELDER_READY_ANIMATION: StringName = &"ready"
# 三個人各慢一點，才不會整齊劃一地晃。
const FIELDER_SPEED_STEP: float = 0.12

# static 才能撐過重新載入畫面。不存檔：遊戲關掉再開就回到立體。
# 外星投手只有立體版，所以預設是立體。
static var current_look: Look = Look.MODEL

@onready var _switch_button: Button = %SwitchButton


func _ready() -> void:
	if _switch_button == null:
		push_error("打者開關：場景裡少了切換鈕，這一輪照平面打者")
		return
	# 跟顆粒鈕一樣，跟著上方的牌子一起避開瀏海和動態島。
	var board_drop_px := BattingHud.calc_top_board_drop_px(
		AdsPlayer.calc_safe_top_px(get_viewport_rect().size.x)
	)
	_switch_button.offset_top += board_drop_px
	_switch_button.offset_bottom += board_drop_px
	_switch_button.text = LOOK_TEXTS[current_look]
	_switch_button.pressed.connect(_on_switch_button_pressed)


## 球場那一層開場時問一次：場景裡擺的是平面打者，選了立體就在同一個位置換成立體的。
## 立體打者接手原本的名字，打擊畫面用同一個名字找打者，不用知道換過人。
static func pick_batter(flat_batter: BatterSprite) -> Node3D:
	if flat_batter == null or current_look == Look.FLAT:
		return flat_batter
	var model_batter := MODEL_SCENE.instantiate() as BatterModel
	if model_batter == null:
		push_error("打者開關：立體打者的場景開不起來，這一輪照平面打者")
		return flat_batter
	_take_place(flat_batter, model_batter)
	return model_batter


## 投手也一樣，跟打者共用這顆開關。
static func pick_pitcher(flat_pitcher: Node3D) -> Node3D:
	if flat_pitcher == null or current_look == Look.FLAT:
		return flat_pitcher
	var model_pitcher := PITCHER_SCENE.instantiate() as Node3D
	var alien := ALIEN_SCENE.instantiate() as Node3D
	alien.name = ALIEN_NAME
	alien.visible = false
	model_pitcher.add_child(alien)
	_take_place(flat_pitcher, model_pitcher)
	return model_pitcher


## 換投手只換看得到的身體和動作，節點和動畫播放器都是同一個：打擊畫面一開場就記住它們，換掉就投不出球。
## 兩副身體的動作同名、骨頭同名，播放器改指向上場的那一副就好。平面投手只有一種，不換。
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


## 現在露出來的是哪一副身體。出手點要在這一副的手上找。
static func get_shown_model(model: Node3D) -> Node3D:
	var alien := model.get_node_or_null(ALIEN_NAME) as Node3D
	return alien if alien != null and alien.visible else model


## 外野手站的位置不變。球場那一層一律叫他們播待機，所以把立體外野手的待機換成守備姿勢。
static func pick_fielders(fielders: Node3D) -> Node3D:
	if fielders == null or current_look == Look.FLAT:
		return fielders
	for flat_fielder: Node3D in fielders.get_children():
		var model_fielder := PITCHER_SCENE.instantiate() as Node3D
		var animation_player := FieldView.find_animation_player(model_fielder)
		if animation_player == null or not animation_player.has_animation(FIELDER_READY_ANIMATION):
			push_error("人物開關：立體外野手沒有守備動作，這一輪外野手照平面")
			model_fielder.free()
			return fielders
		var ready_library := AnimationLibrary.new()
		ready_library.add_animation(
			FieldView.IDLE_ANIMATION, animation_player.get_animation(FIELDER_READY_ANIMATION)
		)
		animation_player.remove_animation_library(&"")
		animation_player.add_animation_library(&"", ready_library)
		animation_player.speed_scale = 1.0 - FIELDER_SPEED_STEP * flat_fielder.get_index()
		_take_place(flat_fielder, model_fielder)
	return fielders


## 兩種打者的 aim_bat 長得一樣，但各是各的腳本，所以在這裡分。回傳球棒碰到球的位置。
static func aim_bat(batter: Node3D, ball_position_m: Vector3, cell_center_m: Vector3) -> Vector3:
	if batter is BatterModel:
		return (batter as BatterModel).aim_bat(ball_position_m, cell_center_m)
	if batter is BatterSprite:
		return (batter as BatterSprite).aim_bat(ball_position_m, cell_center_m)
	push_error("打者開關：場景裡的打者不是平面也不是立體，球棒不對球，光球放在落點")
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


# 身體的材質是球場那一層開場時換上的卡通上色，這裡只換它的貼圖。
static func _dress_alien(alien: Node3D, alien_index: int) -> void:
	var body := alien.find_child(ALIEN_BODY_NAME) as MeshInstance3D
	var material := body.get_surface_override_material(0) as ShaderMaterial if body else null
	if material == null:
		push_error("人物開關：外星投手的身體沒有卡通上色，不換人")
		return
	material.set_shader_parameter(FieldView.TOON_TEXTURE_PARAM, ALIEN_BODY_TEXTURES[alien_index])
	for head_index in ALIEN_HEAD_NAMES.size():
		var head := alien.find_child(ALIEN_HEAD_NAMES[head_index]) as Node3D
		head.visible = head_index == alien_index


static func _take_place(flat: Node3D, model: Node3D) -> void:
	var shared_name := flat.name
	model.transform = flat.transform
	var is_unique := flat.unique_name_in_owner
	flat.unique_name_in_owner = false
	flat.name = shared_name + "Flat"
	flat.add_sibling(model)
	model.name = shared_name
	model.owner = flat.owner
	model.unique_name_in_owner = is_unique
	flat.free()


func _on_switch_button_pressed() -> void:
	var previous_look := current_look
	current_look = NEXT_LOOKS[current_look]
	var reload_error := get_tree().reload_current_scene()
	if reload_error != OK:
		current_look = previous_look
		push_error("打者開關：畫面重新載入失敗（%d），打者沒有換" % reload_error)
