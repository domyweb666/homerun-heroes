class_name JsonFile
extends RefCounted
## 手機上讀寫一個 JSON 檔。SaveStore、RunSave、SoundSetting 都用這一份，內容對不對由它們自己檢查。
## 讀不到、讀不懂、寫不進去都會大聲報錯，不會當機。

# 先寫到暫存檔再換名字：寫到一半當機時，舊的存檔還完整，不會留下半個檔案。
const TEMP_SUFFIX: String = ".tmp"


# 打不開或讀不懂就回空的對照表，檢查內容的人會當成壞檔。
static func read_dictionary(file_path: String) -> Dictionary:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		push_error("存檔：%s 打不開（錯誤碼 %d）" % [file_path, FileAccess.get_open_error()])
		return {}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		push_error("存檔：%s 不是正確的 JSON" % file_path)
		return {}
	return json.data


static func write_dictionary(file_path: String, saved: Dictionary) -> bool:
	var temp_path := file_path + TEMP_SUFFIX
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("存檔：開不了暫存檔（錯誤碼 %d）" % FileAccess.get_open_error())
		return false
	file.store_string(JSON.stringify(saved))
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		push_error("存檔：寫暫存檔失敗（錯誤碼 %d）" % write_error)
		return false
	var rename_error := DirAccess.rename_absolute(temp_path, file_path)
	if rename_error != OK:
		push_error("存檔：暫存檔換成正式存檔失敗（錯誤碼 %d）" % rename_error)
		return false
	return true


# 0 到上限之間的整數。Godot 把 JSON 的數字一律讀成 float。
static func is_count(number: float, max_count: int) -> bool:
	return number >= 0.0 and number <= max_count and number == floorf(number)


static func has_count(saved: Dictionary, key: String, max_count: int) -> bool:
	return saved.get(key) is float and is_count(saved[key], max_count)
