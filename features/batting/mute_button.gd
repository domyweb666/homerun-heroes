class_name MuteButton
extends Button
## 商店右下角的靜音鈕：按一下全部的聲音關掉，再按一下打開。放在商店，打擊時畫面不會多東西。

const ICON_CELL_PX: float = 128.0
const MASTER_BUS_INDEX: int = 0

var _sound_setting: SoundSetting = SoundSetting.new()

@onready var _sound_icon: TextureRect = $SoundIcon


# 開遊戲第一個畫面就是商店，所以上次關掉聲音的人，這次一開始就沒聲音。
func _ready() -> void:
	set_pressed_no_signal(_sound_setting.is_muted())
	_apply_mute(button_pressed)
	toggled.connect(_on_toggled)


func _on_toggled(is_muted: bool) -> void:
	_apply_mute(is_muted)
	_sound_setting.keep_muted(is_muted)


func _apply_mute(is_muted: bool) -> void:
	AudioServer.set_bus_mute(MASTER_BUS_INDEX, is_muted)
	(_sound_icon.texture as AtlasTexture).region.position.x = ICON_CELL_PX if is_muted else 0.0
