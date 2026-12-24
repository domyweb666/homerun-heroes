extends SceneTree
## 球場後面的 3D 背景測試（月亮、行星、城市）：跟著天空換局的顏色、不投影子、三角面不超過手機的額度。
## 跑法：Godot --headless --path . --script res://features/batting/night_backdrop_test.gd

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const FIREWORKS_SCENE: PackedScene = preload("res://features/batting/fireworks.tscn")
const MAX_TRIANGLES: int = 15000
const CORNERS_PER_TRIANGLE: int = 3
# 第一局、二、三、四局，再回到第一局（重開一輪）。
const INNINGS: Array[int] = [0, 1, 2, 3, 0]

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	var batting := BATTING_SCENE.instantiate()
	_test_scenery(batting)
	await _test_nights(batting.get_node("FieldView/NightSky") as WorldEnvironment)
	batting.free()
	print("背景測試：通過 %d 條，沒過 %d 條" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_passed_count += 1
		return
	_failed_count += 1
	print("沒過：%s" % description)


func _test_scenery(batting: Node) -> void:
	var scenery := batting.get_node("FieldView/NightBackdrop/Scenery") as MeshInstance3D
	var material := scenery.material_override as ShaderMaterial
	_check(material == Fireworks.BACKDROP_MATERIAL, "背景的材質不是煙火會換色的那一份")
	var is_shadow_off := scenery.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_check(is_shadow_off, "背景不該投影子")
	_check(scenery.mesh.get_surface_count() == 1, "背景要合成一塊，只畫一次")
	var triangle_count := roundi(float(scenery.mesh.get_faces().size()) / CORNERS_PER_TRIANGLE)
	_check(triangle_count > 0 and triangle_count <= MAX_TRIANGLES, "背景有 %d 個三角面" % triangle_count)


# 用打擊場景真的那一份天空，城市和天空要一起換。
func _test_nights(night_sky: WorldEnvironment) -> void:
	var world := WorldEnvironment.new()
	world.environment = night_sky.environment
	var fireworks := FIREWORKS_SCENE.instantiate() as Fireworks
	root.add_child(world)
	root.add_child(fireworks)
	await process_frame
	var sky_material := world.environment.sky.sky_material as ShaderMaterial
	var backdrop := Fireworks.BACKDROP_MATERIAL
	for inning in INNINGS:
		fireworks.show_inning_sky(inning)
		var wanted_mix := 0.0 if inning == 0 else 1.0
		var sky_mix: float = sky_material.get_shader_parameter(Fireworks.NIGHT_MIX_PARAM)
		var backdrop_mix: float = backdrop.get_shader_parameter(Fireworks.NIGHT_MIX_PARAM)
		_check(sky_mix == wanted_mix, "第 %d 局：天空混了 %.1f" % [inning + 1, sky_mix])
		_check(backdrop_mix == wanted_mix, "第 %d 局：城市混了 %.1f" % [inning + 1, backdrop_mix])
		if inning == 0:
			continue
		var scenery_color: Color = backdrop.get_shader_parameter(Fireworks.NIGHT_SCENERY_PARAM)
		var is_right := scenery_color == Fireworks.NIGHT_SCENERY_COLORS[inning - 1]
		_check(is_right, "第 %d 局：城市的顏色不對" % (inning + 1))
	world.queue_free()
	fireworks.queue_free()
	await process_frame
