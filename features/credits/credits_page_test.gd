extends SceneTree
## 製作名單的測試：該列的都有列、授權原文每個字都有字型可以畫、打開和關掉都正常。
##
## 執行：Godot --headless --path . --script res://features/credits/credits_page_test.gd
## 有任何一條沒過，結束碼是 1。

const CREDITS_SCENE: PackedScene = preload("res://features/credits/credits_page.tscn")
const TEXT_FONT: Font = preload("res://features/batting/game_font.ttf")
const LICENSE_FONT: Font = preload("res://features/credits/license_font.ttf")
# 少了任何一個就不能上架。
const REQUIRED_TEXTS: Array[String] = [
	"AI 生成",
	"Adobe Mixamo",
	"ElevenLabs Music",
	"ElevenLabs Sound Effects",
	"Noto Sans TC",
	"Dela Gothic One",
	"Godot Engine",
	"Google Mobile Ads SDK",
	"Copyright (c) 2014-present Godot Engine contributors",
	"Copyright (c) 2020-present Poing Studios",
	"Copyright 2020 The Dela Gothic Project Authors",
	"Copyright 2014-2021 Adobe",
	"SIL OPEN FONT LICENSE Version 1.1",
	"FreeType",
]
# 引擎的授權一格放一段，等它放完。
const FILL_FRAMES: int = 200
const COVERED_TOP_PX: float = 200.0

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	var page: CreditsPage = CREDITS_SCENE.instantiate()
	root.add_child(page)
	await process_frame
	_check(page.is_scene_complete(), "場景裡的節點一個不少")
	_check(not page.visible, "還沒打開時看不到")
	var privacy_button := page.get_node("%PrivacyButton") as Button
	_check(privacy_button.pressed.get_connections().size() == 1, "隱私權政策的按鈕有接上")
	_check(_find_missing(privacy_button.text, TEXT_FONT).is_empty(), "隱私權政策的按鈕畫得出來")
	_check(CreditsPage.PRIVACY_URL.begins_with("https://"), "隱私權政策用 HTTPS 開")
	page.open(COVERED_TOP_PX)
	_check(page.visible, "打開就看得到")
	var frame := page.get_node("%Frame") as Control
	_check(frame.offset_top > COVERED_TOP_PX, "標題在廣告橫幅下面")
	var entries := page.get_node("%Entries")
	for frame_index in FILL_FRAMES:
		await process_frame
	var entry_count := entries.get_child_count()
	_check_texts(entries)
	var closed_count: Array[int] = [0]
	page.closed.connect(func() -> void: closed_count[0] += 1)
	(page.get_node("%CloseButton") as Button).pressed.emit()
	_check(not page.visible and closed_count[0] == 1, "按關閉就收起來，通知結算頁一次")
	page.open(0.0)
	await process_frame
	await process_frame
	_check(entries.get_child_count() == entry_count, "打開第二次，授權不會再多一份")
	page.free()
	print("製作名單測試：通過 %d 條，沒過 %d 條" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_passed_count += 1
		return
	_failed_count += 1
	print("沒過：%s" % description)


func _check_texts(entries: Node) -> void:
	var all_text := ""
	for entry in entries.get_children():
		if not entry is Label:
			continue
		var label := entry as Label
		all_text += label.text + "\n"
		var is_license := label.has_theme_font_override("font")
		var missing := _find_missing(label.text, LICENSE_FONT if is_license else TEXT_FONT)
		_check(missing.is_empty(), "%s 畫不出來：%s" % [label.name, missing])
	for required_text in REQUIRED_TEXTS:
		_check(all_text.contains(required_text), "名單上少了 %s" % required_text)


func _find_missing(text: String, font: Font) -> String:
	var missing := ""
	for char_index in text.length():
		var is_visible_char := not text[char_index] in ["\n", "\t", "\r"]
		if is_visible_char and not font.has_char(text.unicode_at(char_index)):
			missing += text[char_index]
	return missing
