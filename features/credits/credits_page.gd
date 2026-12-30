class_name CreditsPage
extends Control
## 製作名單：素材從哪裡來、用了誰的字型和引擎，最底下是授權原文。內容寫在場景裡，從結算頁右下角的小字鈕打開。
## Godot 自己的授權和它用到的元件直接跟引擎要，換引擎版本時才不會寫錯。
## 查不到出處的東西不准寫上來，要先問多米。

signal closed

# App Store 規定遊戲裡要找得到隱私權政策。
const PRIVACY_URL: String = "https://domyweb.org/tools/homerun/privacy/"
const ENGINE_FORMAT: String = "\nGodot Engine\n\n%s"
const PART_FORMAT: String = "%s\n(c) %s\nLicense: %s"
const PARTS_TITLE: String = "\nThird-party parts used by Godot Engine"
# 幾個元件或幾段授權放在同一塊字裡。太少會有幾百塊，太多一塊要排很久。
const PARTS_PER_TEXT: int = 8
# 標題離瀏海或廣告橫幅這麼遠。
const TOP_GAP_PX: float = 40.0

var _has_engine_text: bool = false

@onready var _frame: Control = %Frame
@onready var _scroll: ScrollContainer = %Scroll
@onready var _entries: Control = %Entries
@onready var _engine_license: Label = %EngineLicense
@onready var _privacy_button: Button = %PrivacyButton
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	if is_scene_complete():
		_privacy_button.pressed.connect(_on_privacy_pressed)
		_close_button.pressed.connect(_on_close_pressed)


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [
		_frame, _scroll, _entries, _engine_license, _privacy_button, _close_button
	]
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("製作名單：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return true


# covered_top_px 是畫面最上面被瀏海或廣告橫幅蓋掉多高。
func open(covered_top_px: float) -> void:
	_frame.offset_top = covered_top_px + TOP_GAP_PX
	_show_engine_text()
	_scroll.scroll_vertical = 0
	visible = true


# 引擎的授權很長，打開過名單才準備，而且一格只放一段：一次全放手機會停住好幾秒。玩家在看上面的時候，底下就補齊了。
func _show_engine_text() -> void:
	if _has_engine_text:
		return
	_has_engine_text = true
	_engine_license.text = ENGINE_FORMAT % _join_lines(Engine.get_license_text())
	for text in _list_engine_texts():
		await get_tree().process_frame
		_add_text(text)


func _list_engine_texts() -> Array[String]:
	var texts: Array[String] = [PARTS_TITLE]
	var part_texts := list_engine_parts()
	for part_index in range(0, part_texts.size(), PARTS_PER_TEXT):
		texts.append("\n\n".join(part_texts.slice(part_index, part_index + PARTS_PER_TEXT)))
	var licenses := Engine.get_license_info()
	for license_name: String in licenses:
		var paragraphs := _join_lines(licenses[license_name]).split("\n\n")
		texts.append("\n" + license_name)
		for paragraph_index in range(0, paragraphs.size(), PARTS_PER_TEXT):
			var few_paragraphs := paragraphs.slice(
				paragraph_index, paragraph_index + PARTS_PER_TEXT
			)
			texts.append("\n\n".join(few_paragraphs))
	return texts


# 一個元件一段：名字、作者、哪一種授權。
static func list_engine_parts() -> Array[String]:
	var part_texts: Array[String] = []
	for component: Dictionary in Engine.get_copyright_info():
		for part: Dictionary in component["parts"]:
			var owners := "\n(c) ".join(part["copyright"])
			part_texts.append(PART_FORMAT % [component["name"], owners, part["license"]])
	return part_texts


# 分成很多段，捲到的那幾段才要畫。
func _add_text(text: String) -> void:
	var label := _engine_license.duplicate() as Label
	label.unique_name_in_owner = false
	label.text = text
	_entries.add_child(label)


# 原文每行只有八十個字母，手機比較窄，照原本的行會斷得很碎，所以同一段接成一行再自動換行。
static func _join_lines(license_text: String) -> String:
	var paragraphs: Array[String] = [""]
	for line in license_text.split("\n"):
		if line.strip_edges().is_empty():
			paragraphs.append("")
			continue
		paragraphs[-1] = (paragraphs[-1] + " " + line.strip_edges()).strip_edges()
	return "\n\n".join(paragraphs.filter(func(text: String) -> bool: return not text.is_empty()))


func _on_privacy_pressed() -> void:
	var error := OS.shell_open(PRIVACY_URL)
	if error != OK:
		push_error("製作名單：隱私權政策打不開（%s）" % error_string(error))


func _on_close_pressed() -> void:
	visible = false
	closed.emit()
