extends SceneTree
## 草地筆觸的測試：貼圖有接上、有縮圖層級、草撮不碰每一條的上下邊、不會讓整片草變亮或變暗，
## 著色器不會動、一個點最多查兩次貼圖，草撮拉長的比例跟平常的鏡頭對得上。
##
## 執行：Godot --headless --path . --script res://features/batting/grass_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const GRASS_SHADER: Shader = preload("res://features/batting/grass_stripes.gdshader")
const GRASS_TUFTS: Texture2D = preload("res://features/batting/grass_tufts.png")
const TEXTURE_PARAM: StringName = &"tuft_texture"
# 8 位元灰階的 128 是沒有草。
const BLANK_GRAY: float = 128.0 / 255.0
const MAX_BLANK_ERROR: float = 0.01
const MAX_MEAN_ERROR: float = 0.02
# 有疏有密、留很多空：畫到草的地方最多占這麼多。
const MAX_COVER_RATIO: float = 0.3
# 查貼圖只寫在這個函式裡，大撮、小撮各呼叫一次；多出來的那一次是函式自己的宣告。
const LAYER_CALL: String = "calc_tuft_layer("
const MAX_LAYER_COUNT: int = 2
const TEXTURE_CALLS: Array[String] = ["texture(", "textureLod(", "textureGrad("]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_texture()
	_test_shader()
	await _test_scene()
	print("草地測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 沒有畫面的模式問不到著色器的預設值，直接從程式裡找。找不到回 0，後面的比對就會沒過。
func _get_default(param: String) -> float:
	var pattern := RegEx.create_from_string("uniform float %s = ([0-9.]+);" % param)
	var found := pattern.search(GRASS_SHADER.code)
	if found == null:
		push_error("草地測試：著色器裡找不到 %s" % param)
		return 0.0
	return found.get_string(1).to_float()


func _test_texture() -> void:
	var image := GRASS_TUFTS.get_image()
	_check(image.has_mipmaps(), "草撮貼圖要有縮圖層級，不然遠處會閃")
	var size_code := (
		"tuft_texture_size_px = vec2(%d.0, %d.0)" % [image.get_width(), image.get_height()]
	)
	_check(GRASS_SHADER.code.contains(size_code), "貼圖大小跟著色器寫的一樣")
	var strip_count := _get_default("tuft_strip_count")
	if strip_count <= 0.0:
		_check(false, "著色器要寫貼圖分成幾條")
		return
	var strip_height_px := roundi(image.get_height() / strip_count)
	var gray_sum := 0.0
	var covered_count := 0
	var is_border_blank := true
	for y in range(image.get_height()):
		var is_border := posmod(y + 1, strip_height_px) <= 1
		for x in range(image.get_width()):
			var gray := image.get_pixel(x, y).r
			gray_sum += gray
			var is_blank := absf(gray - BLANK_GRAY) < MAX_BLANK_ERROR
			covered_count += 0 if is_blank else 1
			is_border_blank = is_border_blank and (is_blank or not is_border)
	var pixel_count := float(image.get_width() * image.get_height())
	_check(is_border_blank, "每條的上下邊要留空，草撮才不會被切斷")
	_check(absf(gray_sum / pixel_count - BLANK_GRAY) < MAX_MEAN_ERROR, "深淺要互相抵掉，草地平均亮度不變")
	_check(covered_count / pixel_count < MAX_COVER_RATIO, "草撮要留很多空的地方")


func _test_shader() -> void:
	var texture_call_count := 0
	for texture_call in TEXTURE_CALLS:
		texture_call_count += GRASS_SHADER.code.count(texture_call)
	var layer_count := GRASS_SHADER.code.count(LAYER_CALL) - 1
	_check(texture_call_count == 1 and layer_count <= MAX_LAYER_COUNT, "一個點最多查兩次貼圖")
	_check(not GRASS_SHADER.code.contains("TIME"), "草地不會自己動")
	var rest_position_m := BattingCamera.REST_POSITION_M
	_check(is_equal_approx(_get_default("rest_camera_height_m"), rest_position_m.y), "鏡頭高度跟平常的鏡頭一樣")
	_check(is_equal_approx(_get_default("rest_camera_z_m"), rest_position_m.z), "鏡頭前後跟平常的鏡頭一樣")


func _test_scene() -> void:
	var scene := BATTING_SCENE.instantiate()
	root.add_child(scene)
	await physics_frame
	var grass_surface_count := 0
	for mesh_node in scene.get_node("%Stadium").find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		for surface_index in range(mesh_instance.get_surface_override_material_count()):
			var material := (
				mesh_instance.get_surface_override_material(surface_index) as ShaderMaterial
			)
			if material != null and material.shader == GRASS_SHADER:
				grass_surface_count += 1
				_check(material.get_shader_parameter(TEXTURE_PARAM) == GRASS_TUFTS, "草地材質要接上草撮貼圖")
	_check(grass_surface_count == 2, "亮草、暗草兩塊都換成草地著色器")
	scene.queue_free()
	await physics_frame
