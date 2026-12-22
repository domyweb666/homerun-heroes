class_name BigWord
extends Control
## 畫面上的大字（全壘打！、三連轟！、界外球……）：厚重海報字，一個字一個字大小、角度錯開，
## 白邊包深色邊、底下拉出一截厚度，字面上亮下深。連轟大字和結果大字都用這一份。
## 只管畫。寫什麼字、多大、什麼顏色、第幾級都由外面傳進來；砸下來、震動也是外面做。
## 節點擺在哪裡，字的正中間就在哪裡。

# 最熱鬧的一級：字面換成金色，後面冒火。
const TOP_LEVEL: int = 8
const FONT: Font = preload("res://features/batting/word_font.ttf")
# 整句連外框最寬這麼多，畫面寬 1080。太長的整句照比例縮。
const MAX_WIDTH_PX: float = 1000.0
# 這套字偏扁，拉高一點才有海報的份量。
const GLYPH_STRETCH: Vector2 = Vector2(1.0, 1.26)
# 最高一級字最多、橫的放不大，改往上長。
const TOP_GLYPH_STRETCH: Vector2 = Vector2(1.0, 1.55)
# 字的中線離基線幾個字高。
const GLYPH_MIDDLE_EM: float = 0.38
# 沒列在這裡的字都是 1 倍。虛字縮小、重音的字放大，才像設計過的標題。
const CHAR_SCALES: Dictionary[String, float] = {
	"之": 0.66, "了": 0.84, "的": 0.7, "！": 1.12, "轟": 1.14, "砲": 1.1, "神": 1.24, "擋": 1.14, "賽": 1.12
}
# 一個字佔幾個字寬，小於 1 會互相咬住。
const CHAR_ADVANCE_EM: float = 0.95
const MARK_ADVANCE_EM: float = 0.46
const MARK: String = "！"
# 一個一個輪流用：歪幾度、往下挪幾個字高。
const TILTS_DEG: Array[float] = [-4.0, 2.5, -2.0, 3.0, -3.0, 7.0]
const DROPS_EM: Array[float] = [0.02, -0.03, 0.02, -0.02, 0.0, -0.03]

# 由外到內：白邊、深色邊。寬度是佔字高幾成。
const RIM_EM: float = 0.3
const EDGE_EM: float = 0.2
const RIM_COLOR: Color = Color("ffffff")
const EDGE_COLOR: Color = Color("14132b")
# 側面的顏色是字色乘上這個：變深、偏紅，黃字的側面才不會變成橄欖綠。
const SIDE_TINT: Color = Color(0.72, 0.36, 0.5)
const SHINE_EDGE_WHITE: float = 0.6
# 厚度往右下拉多長：沒有裝飾的字到最高一級，佔字高幾成。
const DEPTHS_EM: Vector2 = Vector2(0.07, 0.17)
const DEPTH_DIRECTION: Vector2 = Vector2(0.25, 1.0)
const DEPTH_STEPS: int = 6
# 字面上緣那一道亮邊有多厚。
const SHINE_EDGE_EM: float = 0.028

# 後面冒出來的星星：一級一級變多變大。一顆星切成十個小面，一亮一暗才有立體感。
const STAR_POINTS: int = 5
const STAR_INNER_SHARE: float = 0.5
const STAR_RADII_PX: Vector2 = Vector2(38.0, 60.0)
# 星星的白邊、深色邊各比裡面那一圈大幾倍。
const STAR_RIM_SCALE: float = 1.46
const STAR_EDGE_SCALE: float = 1.27
const STAR_COLORS: Array[Color] = [Color("ffd91a"), Color("2ee6e0"), Color("ff5ac8")]
const STAR_SHADE: float = 0.22
# 最高一級後面有爆炸板，星星太多會糊成一團。
const TOP_STAR_COUNT: int = 4
# 星星中心離畫面正中間最遠這麼多，尖角才不會被畫面切掉。
const STAR_MAX_REACH_PX: float = 455.0
# 星星擺在字的四周：左右佔半寬幾成、上下佔半高幾成。先排的先出現，正上方留給得分的字。
const STAR_SPOTS: Array[Vector2] = [
	Vector2(-0.94, -0.9),
	Vector2(0.92, 1.0),
	Vector2(-0.82, 1.12),
	Vector2(0.84, -1.16),
	Vector2(-0.56, -1.12),
	Vector2(0.52, 1.18),
	Vector2(-0.4, 1.2),
	Vector2(-0.22, -1.2),
]
# 最高一級墊在字後面的紅色爆炸板：幾根刺、刺尖和凹處離中心多遠（佔字的半寬半高幾成）。
const PLATE_SPIKES: int = 22
const PLATE_OUTER: Vector2 = Vector2(1.16, 1.46)
const PLATE_INNER: Vector2 = Vector2(1.0, 1.16)
const PLATE_COLORS: Array[Color] = [Color("fff3a6"), Color("7d0a2a"), Color("e31b33")]
const PLATE_LAYER_SCALES: Array[float] = [1.0, 0.965, 0.92]

# 字面上的閃光：一個細長的十字，第幾級開始有、擺在哪（同星星的算法）。
const GLINT_FROM_LEVEL: int = 4
const GLINT_RADIUS_PX: float = 58.0
const GLINT_INNER_SHARE: float = 0.14
const GLINT_CORNERS: int = 8
const GLINT_SPOTS: Array[Vector2] = [
	Vector2(-0.74, -0.52),
	Vector2(0.62, -0.6),
	Vector2(-0.18, 0.5),
	Vector2(0.36, 0.52),
	Vector2(-0.42, -0.62)
]

var _word_text: String = ""
var _level: int = 0
var _face_color: Color = Color.WHITE
var _glyph_transforms: Array[Transform2D] = []
var _glyph_sizes_px: Array[int] = []
var _font_size_px: float = 0.0
var _half_size_px: Vector2 = Vector2.ZERO

@onready var _back: Control = %Back
@onready var _face: Control = %Face
@onready var _front: Control = %Front
@onready var _face_material: ShaderMaterial = _face.material as ShaderMaterial


func _ready() -> void:
	_back.draw.connect(_draw_back)
	_face.draw.connect(_draw_face)
	_front.draw.connect(_draw_glints)


# level 是第幾級裝飾：0 沒有，1 是單支全壘打，2 以上照連轟的級數，TOP_LEVEL 最熱鬧。
func show_word(word_text: String, font_size_px: int, face_color: Color, level: int) -> void:
	_word_text = word_text
	_face_color = face_color
	_level = clampi(level, 0, TOP_LEVEL)
	_lay_out(font_size_px)
	_face_material.set_shader_parameter("base_color", face_color)
	_face_material.set_shader_parameter("font_size_px", _font_size_px)
	_back.queue_redraw()
	_face.queue_redraw()
	_front.queue_redraw()


# 掃過字面的那道光走到哪，0 在最左邊外面，1 在最右邊外面。
func set_shine(shine_progress: float) -> void:
	_face_material.set_shader_parameter("shine_progress", shine_progress)


# 每個字的位置、大小、角度。整句以原點為中心，太寬就整句縮小。
func _lay_out(font_size_px: int) -> void:
	var width_em := RIM_EM
	for char_index in range(_word_text.length()):
		width_em += _get_advance_em(char_index)
	_font_size_px = minf(font_size_px, MAX_WIDTH_PX / width_em)
	var stretch := TOP_GLYPH_STRETCH if _level == TOP_LEVEL else GLYPH_STRETCH
	_half_size_px = Vector2(width_em, stretch.y) * _font_size_px * 0.5
	_glyph_transforms.clear()
	_glyph_sizes_px.clear()
	var left_em := (RIM_EM - width_em) * 0.5
	for char_index in range(_word_text.length()):
		var advance_em := _get_advance_em(char_index)
		var middle_em := Vector2(left_em + advance_em * 0.5, DROPS_EM[char_index % DROPS_EM.size()])
		var tilt_rad := deg_to_rad(TILTS_DEG[char_index % TILTS_DEG.size()])
		_glyph_transforms.append(Transform2D(tilt_rad, stretch, 0.0, middle_em * _font_size_px))
		_glyph_sizes_px.append(roundi(_font_size_px * _get_char_scale(char_index)))
		left_em += advance_em


func _get_char_scale(char_index: int) -> float:
	return CHAR_SCALES.get(_word_text[char_index], 1.0)


func _get_advance_em(char_index: int) -> float:
	var is_mark := _word_text[char_index] == MARK
	return (MARK_ADVANCE_EM if is_mark else CHAR_ADVANCE_EM) * _get_char_scale(char_index)


func _draw_back() -> void:
	if _level == TOP_LEVEL:
		_draw_plate()
	_draw_stars()
	var depth_px := lerpf(DEPTHS_EM.x, DEPTHS_EM.y, float(_level) / TOP_LEVEL) * _font_size_px
	_draw_thick_layer(RIM_EM, RIM_COLOR, depth_px)
	_draw_thick_layer(EDGE_EM, EDGE_COLOR, depth_px)
	_draw_thick_layer(0.0, _face_color * SIDE_TINT, depth_px)
	_draw_layer(_back, 0.0, _face_color.lerp(Color.WHITE, SHINE_EDGE_WHITE), Vector2.ZERO)


# 同一圈外框沿著厚度的方向疊過去，看起來就是一整塊有厚度的字。
func _draw_thick_layer(outline_em: float, layer_color: Color, depth_px: float) -> void:
	for step in range(DEPTH_STEPS, -1, -1):
		var offset_px := DEPTH_DIRECTION * depth_px * step / DEPTH_STEPS
		_draw_layer(_back, outline_em, layer_color, offset_px)


func _draw_face() -> void:
	_draw_layer(_face, 0.0, Color.WHITE, Vector2(0.0, SHINE_EDGE_EM * _font_size_px))


# 整句畫一層。outline_em 是 0 就只畫字面。
func _draw_layer(
	canvas: Control, outline_em: float, layer_color: Color, offset_px: Vector2
) -> void:
	var outline_px := roundi(outline_em * _font_size_px)
	for char_index in range(_glyph_transforms.size()):
		var size_px := _glyph_sizes_px[char_index]
		var start_px := Vector2(-0.5, GLYPH_MIDDLE_EM) * size_px
		canvas.draw_set_transform_matrix(
			Transform2D(0.0, offset_px) * _glyph_transforms[char_index]
		)
		var letter := _word_text[char_index]
		if outline_px > 0:
			canvas.draw_char_outline(FONT, start_px, letter, size_px, outline_px, layer_color)
		else:
			canvas.draw_char(FONT, start_px, letter, size_px, layer_color)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_plate() -> void:
	for layer_index in range(PLATE_COLORS.size()):
		var corners := PackedVector2Array()
		for corner_index in range(PLATE_SPIKES * 2):
			var reach := PLATE_OUTER if corner_index % 2 == 0 else PLATE_INNER
			var toward := Vector2.from_angle(PI * corner_index / PLATE_SPIKES)
			corners.append(toward * reach * _half_size_px * PLATE_LAYER_SCALES[layer_index])
		_back.draw_colored_polygon(corners, PLATE_COLORS[layer_index])


func _draw_stars() -> void:
	var radius_px := lerpf(STAR_RADII_PX.x, STAR_RADII_PX.y, float(_level) / TOP_LEVEL)
	for star_index in range(TOP_STAR_COUNT if _level == TOP_LEVEL else _level):
		var spot_px := STAR_SPOTS[star_index] * _half_size_px
		spot_px.x = clampf(spot_px.x, -STAR_MAX_REACH_PX, STAR_MAX_REACH_PX)
		var turn_rad := deg_to_rad(TILTS_DEG[star_index % TILTS_DEG.size()] * STAR_POINTS)
		_back.draw_set_transform(spot_px, turn_rad, Vector2.ONE * radius_px)
		_back.draw_colored_polygon(_calc_star_corners(STAR_RIM_SCALE), RIM_COLOR)
		_back.draw_colored_polygon(_calc_star_corners(STAR_EDGE_SCALE), EDGE_COLOR)
		_draw_star_facets(STAR_COLORS[star_index % STAR_COLORS.size()])
	_back.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_star_facets(star_color: Color) -> void:
	var corners := _calc_star_corners(1.0)
	for corner_index in range(corners.size()):
		var is_dark := corner_index % 2 == 0
		var facet_color := star_color.darkened(STAR_SHADE) if is_dark else star_color
		var next_corner := corners[(corner_index + 1) % corners.size()]
		_back.draw_colored_polygon(
			PackedVector2Array([Vector2.ZERO, corners[corner_index], next_corner]), facet_color
		)


# 半徑 1 的星星，尖角朝上。
func _calc_star_corners(star_scale: float) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for corner_index in range(STAR_POINTS * 2):
		var share := 1.0 if corner_index % 2 == 0 else STAR_INNER_SHARE
		var angle_rad := PI * corner_index / STAR_POINTS - PI * 0.5
		corners.append(Vector2.from_angle(angle_rad) * share * star_scale)
	return corners


func _draw_glints() -> void:
	for glint_index in range(_level - GLINT_FROM_LEVEL + 1):
		var corners := PackedVector2Array()
		for corner_index in range(GLINT_CORNERS):
			var share := 1.0 if corner_index % 2 == 0 else GLINT_INNER_SHARE
			var toward := Vector2.from_angle(TAU * corner_index / GLINT_CORNERS)
			corners.append(toward * GLINT_RADIUS_PX * share)
		_front.draw_set_transform(GLINT_SPOTS[glint_index] * _half_size_px)
		_front.draw_colored_polygon(corners, RIM_COLOR)
	_front.draw_set_transform(Vector2.ZERO)
