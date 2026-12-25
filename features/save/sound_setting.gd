class_name SoundSetting
extends RefCounted
## 有沒有靜音，關掉遊戲再開也記得。只有這一個設定，跟進度分開放。
## 檔案壞掉就當成沒靜音，按鈕看得出來現在有沒有聲音，再按一次就會寫一份好的。

const SAVE_PATH: String = "user://sound.json"
const KEY_MUTED: String = "is_muted"

var _save_path: String = SAVE_PATH


# 測試會給別的路徑，才不會動到真的設定。
func _init(save_path: String = SAVE_PATH) -> void:
	_save_path = save_path


func is_muted() -> bool:
	if not FileAccess.file_exists(_save_path):
		return false
	var saved := JsonFile.read_dictionary(_save_path)
	if not saved.get(KEY_MUTED) is bool:
		push_error("聲音設定：內容不對，當成沒靜音")
		return false
	return saved[KEY_MUTED]


# 寫不進去時這次照樣靜音，JsonFile 會報錯，下次開遊戲才會變回有聲音。
func keep_muted(is_sound_muted: bool) -> void:
	JsonFile.write_dictionary(_save_path, {KEY_MUTED: is_sound_muted})
