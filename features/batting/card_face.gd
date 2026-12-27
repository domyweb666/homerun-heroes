class_name CardFace
extends Control
## 一張卡的樣子：種類顏色的外框和底紋、圖示、特別大的數字、名字、效果。商店、手上、打擊中三種大小都畫這一份。
## 只管畫。名字、效果、大字從 CardText 讀，多幾分從 CardTable 讀，改了數值不用回來改這裡。

# FULL 是商店架上的大卡，MINI 是商店裡手上的卡，CHIP 是打擊時上方的小牌。
enum Layout { FULL, MINI, CHIP }

const ICONS: Texture2D = preload("res://features/batting/card_icons.svg")
const SKIN: Texture2D = preload("res://features/batting/ui_skin.svg")
# 圖集一格多大、一列幾格。前五列是圖示，照 CardDeck.Card 的順序排；最後一列是底紋，照 CardDeck.Kind 排。
const CELL_PX: float = 256.0
const ICON_COLUMNS: int = 5
const PATTERN_ROW: int = 5
const KIND_COLORS: Dictionary[CardDeck.Kind, Color] = {
	CardDeck.Kind.SCORE: Color("3d8bff"),
	CardDeck.Kind.RUNNER: Color("ff9412"),
	CardDeck.Kind.PITCH: Color("33c93a"),
	CardDeck.Kind.MONEY: Color("ff4fa3"),
	CardDeck.Kind.MULTIPLIER: Color("9a5cff"),
}
const FRAME_REGION: Rect2 = Rect2(388, 260, 120, 120)
const PLATE_REGION: Rect2 = Rect2(516, 388, 120, 120)
const PAPER_REGION: Rect2 = Rect2(260, 260, 120, 120)
const FRAME_MARGIN_PX: float = 34.0
const INK_COLOR: Color = Color("05040f")
const NUMBER_COLOR: Color = Color("ffd91a")
const SCORE_BADGE_FORMAT: String = "+%d"
# 小字的邊要細一點，筆畫才不會糊在一起。
const OUTLINE_EM: float = 0.3
const SMALL_OUTLINE_EM: float = 0.2
const SMALL_SIZE_PX: int = 50
const DROP_EM: float = 0.07
# 文字的正中間離基線幾個字高。
const TEXT_MIDDLE_EM: float = 0.37
const LINE_EM: float = 1.24

const FULL_ART: Rect2 = Rect2(24, 104, 280, 224)
const FULL_ICON: Rect2 = Rect2(50, 86, 228, 228)
const FULL_NAME: Rect2 = Rect2(22, 24, 284, 80)
const FULL_NUMBER: Rect2 = Rect2(16, 288, 296, 104)
const FULL_PAPER: Rect2 = Rect2(4, 388, 320, 162)
# 紙的邊框左右各佔這麼寬，字不能壓到。
const PAPER_EDGE_PX: float = 8.0
const FULL_KIND: Rect2 = Rect2(24, 546, 280, 46)
const MINI_ART: Rect2 = Rect2(24, 24, 140, 130)
const MINI_ICON: Rect2 = Rect2(24, 10, 140, 140)
const MINI_NUMBER: Rect2 = Rect2(20, 116, 148, 52)
const MINI_NAME: Rect2 = Rect2(20, 164, 148, 48)
const CHIP_ICON: Rect2 = Rect2(-2, -2, 92, 92)
const CHIP_NAME: Rect2 = Rect2(84, 6, 102, 76)
const NAME_SIZE_PX: int = 70
const NUMBER_SIZE_PX: int = 108
const EFFECT_SIZE_PX: int = 40
const KIND_SIZE_PX: int = 40
const MINI_NUMBER_SIZE_PX: int = 54
const MINI_NAME_SIZE_PX: int = 46
const CHIP_NAME_SIZE_PX: int = 44
# 被王牌封住的小牌：整張蓋黑，圖示上面壓一個紅字。
const SEALED_TEXT: String = "封"
const SEALED_SIZE_PX: int = 84
const SEALED_COLOR: Color = Color("ff5c4d")
const SEALED_SHADE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.7)
# 發動時從這麼大、這麼亮回到原樣。
const FLASH_START_SCALE: float = 1.3
const FLASH_COLOR: Color = Color(2.2, 2.2, 2.2)
const FLASH_SEC: float = 0.45

@export var layout: Layout = Layout.FULL

var _card: CardDeck.Card = CardDeck.Card.LEADOFF
var _is_sealed: bool = false
var _flash_tween: Tween = null


# 換卡才重畫。
func show_card(card: CardDeck.Card) -> void:
	if card == _card:
		return
	_card = card
	queue_redraw()


# 只有打擊時的小牌會被封。
func show_sealed(is_sealed: bool) -> void:
	if is_sealed == _is_sealed:
		return
	_is_sealed = is_sealed
	queue_redraw()


# 卡片上最大的那幾個字：會多得分的寫「+幾」，其他的寫幫了什麼。
static func get_badge_text(card: CardDeck.Card) -> String:
	if CardTable.SCORE_BONUSES.has(card):
		return SCORE_BADGE_FORMAT % CardTable.SCORE_BONUSES[card]
	return CardText.BADGES[card]


# 這一球發動了：原地亮一下、彈一下，不另外跳東西出來。
func flash() -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	pivot_offset = size * 0.5
	_flash_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	_flash_tween.tween_property(self, "modulate", Color.WHITE, FLASH_SEC).from(FLASH_COLOR)
	var pop_tween := _flash_tween.tween_property(self, "scale", Vector2.ONE, FLASH_SEC)
	pop_tween.from(Vector2.ONE * FLASH_START_SCALE)
	pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	match layout:
		Layout.FULL:
			_draw_full()
		Layout.MINI:
			_draw_mini()
		Layout.CHIP:
			_draw_chip()


func _draw_full() -> void:
	var poster := _get_poster_font()
	_draw_piece(FRAME_REGION, Rect2(Vector2.ZERO, size), _get_kind_color())
	_draw_pattern(FULL_ART)
	_draw_icon(FULL_ICON)
	_draw_line(poster, CardText.NAMES[_card], FULL_NAME, NAME_SIZE_PX, Color.WHITE)
	_draw_piece(PAPER_REGION, FULL_PAPER, Color.WHITE)
	_draw_line(poster, get_badge_text(_card), FULL_NUMBER, NUMBER_SIZE_PX, NUMBER_COLOR)
	_draw_effect()
	var kind_name := Shop.KIND_NAMES[CardTable.CARD_KINDS[_card]]
	_draw_line(poster, kind_name, FULL_KIND, KIND_SIZE_PX, _get_kind_color())


func _draw_mini() -> void:
	var poster := _get_poster_font()
	_draw_piece(FRAME_REGION, Rect2(Vector2.ZERO, size), _get_kind_color())
	_draw_pattern(MINI_ART)
	_draw_icon(MINI_ICON)
	_draw_line(poster, get_badge_text(_card), MINI_NUMBER, MINI_NUMBER_SIZE_PX, NUMBER_COLOR)
	_draw_line(poster, CardText.NAMES[_card], MINI_NAME, MINI_NAME_SIZE_PX, Color.WHITE)


func _draw_chip() -> void:
	_draw_piece(PLATE_REGION, Rect2(Vector2.ZERO, size), _get_kind_color())
	_draw_icon(CHIP_ICON)
	var card_name := CardText.NAMES[_card]
	_draw_line(_get_poster_font(), card_name, CHIP_NAME, CHIP_NAME_SIZE_PX, Color.WHITE)
	if _is_sealed:
		_draw_piece(PLATE_REGION, Rect2(Vector2.ZERO, size), SEALED_SHADE_COLOR)
		_draw_line(_get_poster_font(), SEALED_TEXT, CHIP_ICON, SEALED_SIZE_PX, SEALED_COLOR)


# 效果幾行都對齊紙的正中間；一行太長就整段一起縮小，字才會一樣大。
func _draw_effect() -> void:
	var font := get_theme_default_font()
	var effect_lines := CardText.EFFECTS[_card].split("\n")
	var inner_px := FULL_PAPER.size.x - PAPER_EDGE_PX * 2
	var size_px := EFFECT_SIZE_PX
	for effect_line in effect_lines:
		size_px = mini(size_px, _fit_size_px(font, effect_line, inner_px, EFFECT_SIZE_PX))
	var line_height_px := size_px * LINE_EM
	var top_px := FULL_PAPER.get_center().y - line_height_px * effect_lines.size() * 0.5
	for line_index in effect_lines.size():
		var effect_line := effect_lines[line_index]
		var width_px := _get_width_px(font, effect_line, size_px)
		var middle_px := top_px + line_height_px * (line_index + 0.5)
		var start_px := Vector2(
			FULL_PAPER.get_center().x - width_px * 0.5, middle_px + size_px * TEXT_MIDDLE_EM
		)
		draw_string(
			font, start_px, effect_line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, INK_COLOR
		)


# 一行字擺在框的正中間：黑色厚邊，往下多疊一層當厚度。太寬就縮小。
func _draw_line(
	font: Font, line_text: String, box: Rect2, max_size_px: int, text_color: Color
) -> void:
	var size_px := _fit_size_px(font, line_text, box.size.x, max_size_px)
	var width_px := _get_width_px(font, line_text, size_px)
	var start_px := box.get_center() + Vector2(-width_px * 0.5, size_px * TEXT_MIDDLE_EM)
	var is_small := size_px < SMALL_SIZE_PX
	var outline_px := roundi(size_px * (SMALL_OUTLINE_EM if is_small else OUTLINE_EM))
	var align := HORIZONTAL_ALIGNMENT_LEFT
	for offset_px: Vector2 in [Vector2(0.0, size_px * DROP_EM), Vector2.ZERO]:
		draw_string_outline(
			font, start_px + offset_px, line_text, align, -1.0, size_px, outline_px, INK_COLOR
		)
	draw_string(font, start_px, line_text, align, -1.0, size_px, text_color)


func _fit_size_px(font: Font, line_text: String, box_width_px: float, max_size_px: int) -> int:
	var width_px := _get_width_px(font, line_text, max_size_px)
	return floori(max_size_px * minf(1.0, box_width_px / maxf(width_px, 1.0)))


func _get_width_px(font: Font, line_text: String, size_px: int) -> float:
	return font.get_string_size(line_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px).x


func _draw_piece(region: Rect2, box: Rect2, tint: Color) -> void:
	var piece := StyleBoxTexture.new()
	piece.texture = SKIN
	piece.region_rect = region
	piece.set_texture_margin_all(FRAME_MARGIN_PX)
	piece.modulate_color = tint
	draw_style_box(piece, box)


# 底紋從一格的正中間切出跟框一樣的比例，才不會被拉扁。
func _draw_pattern(box: Rect2) -> void:
	var share := box.size / maxf(box.size.x, box.size.y)
	var region_size := share * CELL_PX
	var cell_start := Vector2(CardTable.CARD_KINDS[_card], PATTERN_ROW) * CELL_PX
	var region := Rect2(cell_start + (Vector2.ONE * CELL_PX - region_size) * 0.5, region_size)
	draw_texture_rect_region(ICONS, box, region, _get_kind_color())


func _draw_icon(box: Rect2) -> void:
	var cell := Vector2(_card % ICON_COLUMNS, floori(float(_card) / ICON_COLUMNS))
	draw_texture_rect_region(ICONS, box, Rect2(cell * CELL_PX, Vector2.ONE * CELL_PX))


func _get_kind_color() -> Color:
	return KIND_COLORS[CardTable.CARD_KINDS[_card]]


func _get_poster_font() -> Font:
	return get_theme_font("font", "PosterLabel")
