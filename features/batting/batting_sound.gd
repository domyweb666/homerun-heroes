class_name BattingSound
extends Node
## 打擊畫面、慶祝動畫、結算頁的音樂和音效。哪個時刻放哪個音檔、多大聲，都寫在下面的表，一個時刻一列。
## 換音檔只改 CUE_STREAMS 那一列（新的檔先放進 features/batting/），每個檔從哪裡來記在 sound_credits.txt。
## 什麼時候放由打擊畫面、慶祝動畫、結算頁呼叫，這裡不判定、不記帳，只照它們給的結果挑聲音。
## 三個畫面各放一份這個場景：節點只准抓自己場景底下的，所以不共用。音樂只有被叫到的那一份會放。

# 一個時刻一種聲音。
enum Cue {
	PITCH,
	SWING,
	HIT_SINGLE,
	HIT_DOUBLE,
	HIT_HOME_RUN,
	FOUL,
	MITT,
	MISS,
	STRIKEOUT,
	RUN,
	COMBO,
	CHEER_HIT,
	FIREWORK,
	MEDAL,
	UI_TAP,
	NEW_BEST,
	ROUND_OVER,
}

# 多米 2026-12-22 嫌素材包的聲音不適合，音樂和音效全部換成自己用程式合成的。每一球都會響的聲音放三個變化輪流播，連著聽才不像同一聲在重播。
const CUE_STREAMS: Dictionary[Cue, Array] = {
	Cue.PITCH:
	[
		preload("res://features/batting/sfx_pitch_1.wav"),
		preload("res://features/batting/sfx_pitch_2.wav"),
		preload("res://features/batting/sfx_pitch_3.wav"),
	],
	Cue.SWING:
	[
		preload("res://features/batting/sfx_swing_1.wav"),
		preload("res://features/batting/sfx_swing_2.wav"),
		preload("res://features/batting/sfx_swing_3.wav"),
	],
	Cue.HIT_SINGLE:
	[
		preload("res://features/batting/sfx_hit_single_1.wav"),
		preload("res://features/batting/sfx_hit_single_2.wav"),
		preload("res://features/batting/sfx_hit_single_3.wav"),
	],
	Cue.HIT_DOUBLE:
	[
		preload("res://features/batting/sfx_hit_double_1.wav"),
		preload("res://features/batting/sfx_hit_double_2.wav"),
		preload("res://features/batting/sfx_hit_double_3.wav"),
	],
	Cue.HIT_HOME_RUN: [preload("res://features/batting/sfx_hit_homerun.wav")],
	Cue.FOUL:
	[
		preload("res://features/batting/sfx_foul_1.wav"),
		preload("res://features/batting/sfx_foul_2.wav"),
		preload("res://features/batting/sfx_foul_3.wav"),
	],
	Cue.MITT:
	[
		preload("res://features/batting/sfx_mitt_1.wav"),
		preload("res://features/batting/sfx_mitt_2.wav"),
		preload("res://features/batting/sfx_mitt_3.wav"),
	],
	Cue.MISS:
	[
		preload("res://features/batting/sfx_miss_1.wav"),
		preload("res://features/batting/sfx_miss_2.wav"),
		preload("res://features/batting/sfx_miss_3.wav"),
	],
	Cue.STRIKEOUT: [preload("res://features/batting/sfx_strikeout.wav")],
	Cue.RUN: [preload("res://features/batting/sfx_run.wav")],
	Cue.COMBO: [preload("res://features/batting/sfx_combo.wav")],
	Cue.CHEER_HIT: [preload("res://features/batting/sfx_cheer_hit.wav")],
	Cue.FIREWORK:
	[
		preload("res://features/batting/sfx_firework_1.wav"),
		preload("res://features/batting/sfx_firework_2.wav"),
		preload("res://features/batting/sfx_firework_3.wav"),
	],
	Cue.MEDAL: [preload("res://features/batting/sfx_medal.wav")],
	Cue.UI_TAP: [preload("res://features/batting/sfx_ui_tap.wav")],
	Cue.NEW_BEST: [preload("res://features/batting/jingle_new_best.ogg")],
	Cue.ROUND_OVER: [preload("res://features/batting/jingle_round_over.ogg")],
}
# 0 是音檔本來的大小。音效的峰值都先對齊過，這裡照「多常聽到、多重要」分大小：
# 打中最大聲，每一球都有的出手聲和沒打到的提示壓低，一輪聽幾十次才不會煩。
# 多米還沒聽過，這一張表是照合成檔量到的響度（250 Hz 以上，手機喇叭放得出來的部分）先訂的。換檔時那一列要重新量過再調。
const CUE_VOLUME_DB: Dictionary[Cue, float] = {
	Cue.PITCH: -11.0,
	Cue.SWING: -5.0,
	Cue.HIT_SINGLE: -4.5,
	Cue.HIT_DOUBLE: -4.5,
	Cue.HIT_HOME_RUN: -4.0,
	Cue.FOUL: -5.0,
	Cue.MITT: -7.0,
	Cue.MISS: -13.0,
	Cue.STRIKEOUT: -7.5,
	Cue.RUN: -10.0,
	Cue.COMBO: -11.0,
	Cue.CHEER_HIT: -10.5,
	Cue.FIREWORK: -13.5,
	Cue.MEDAL: -7.5,
	Cue.UI_TAP: -6.0,
	Cue.NEW_BEST: -3.0,
	Cue.ROUND_OVER: -5.0,
}
# 球碰到棒的那一聲。沒列在這裡的結果（太早、太晚）只有揮棒的風聲。
const CONTACT_CUES: Dictionary[TimingJudge.SwingResult, Cue] = {
	TimingJudge.SwingResult.SINGLE: Cue.HIT_SINGLE,
	TimingJudge.SwingResult.DOUBLE: Cue.HIT_DOUBLE,
	TimingJudge.SwingResult.HOME_RUN: Cue.HIT_HOME_RUN,
	TimingJudge.SwingResult.FOUL: Cue.FOUL,
}
# 安打的慶祝聲。全壘打不放這一聲，它有煙火。
const CHEER_RESULTS: Array[TimingJudge.SwingResult] = [
	TimingJudge.SwingResult.SINGLE,
	TimingJudge.SwingResult.DOUBLE,
]
const BATTING_MUSIC: AudioStreamOggVorbis = preload("res://features/batting/bgm_batting_rock.ogg")
const RESULT_MUSIC: AudioStreamOggVorbis = preload("res://features/batting/bgm_result.ogg")
# 音樂原檔比音效大聲，壓到退在音效後面。
const MUSIC_VOLUME_DB: float = -14.0
# 這一輪結束時打擊音樂用這麼久淡掉，要比結算頁開始放音樂（RoundOver.COUNT_UP_SEC）早一點淡完。
const MUSIC_FADE_OUT_SEC: float = 0.6
# 補間淡到這麼小聲就當作沒聲音，再停掉。
const SILENT_DB: float = -60.0
# 全壘打連到第幾支放哪一段升級音效，8 是 8 支以上。原本是人聲，檔名沿用。換聲音只換檔案；少了哪一列，那一支就安靜略過。
const COMBO_VOICES: Dictionary[int, AudioStream] = {
	2: preload("res://features/batting/voice_combo_2.wav"),
	3: preload("res://features/batting/voice_combo_3.wav"),
	4: preload("res://features/batting/voice_combo_4.wav"),
	5: preload("res://features/batting/voice_combo_5.wav"),
	6: preload("res://features/batting/voice_combo_6.wav"),
	7: preload("res://features/batting/voice_combo_7.wav"),
	8: preload("res://features/batting/voice_combo_8.wav"),
}
# 這樣放出來比煙火和連轟的「唰」都大 5 dB 以上，跟全壘打那一聲差不多大，又不會爆音。
const VOICE_VOLUME_DB: float = -3.0
# 放升級音效的時候音樂從 MUSIC_VOLUME_DB 壓到這麼小聲，放完再回來。
const DUCKED_MUSIC_DB: float = -24.0
const DUCK_FADE_SEC: float = 0.15
# 連轟那一聲每多一支高這麼多，越打越高昂。到上限就不再高，再高像卡通。
const COMBO_PITCH_STEP: float = 0.07
const MAX_COMBO_PITCH_SCALE: float = 1.5
# 同一個音檔最多疊幾個：上一聲還沒放完下一聲又來時，不會把前一聲切掉。
const MAX_POLYPHONY: int = 3

# 每個時刻的播放器，一個音檔一個。
var _players: Dictionary[Cue, Array] = {}
# 每個時刻下一次輪到第幾個變化。用輪的不用亂數：不動球路用的那一組亂數，同一個種子投出來的球才會一樣。
var _next_variants: Dictionary[Cue, int] = {}
var _music_player: AudioStreamPlayer = null
var _voice_player: AudioStreamPlayer = null
var _music_tween: Tween = null


func _ready() -> void:
	if not is_scene_complete():
		return
	for cue: Cue in CUE_STREAMS:
		_players[cue] = []
		_next_variants[cue] = 0
		for stream: AudioStream in CUE_STREAMS[cue]:
			_players[cue].append(_add_player(stream, CUE_VOLUME_DB[cue]))
	_music_player = _add_player(null, MUSIC_VOLUME_DB)
	_voice_player = _add_player(null, VOICE_VOLUME_DB)


# 表少了一列，要放的時候才會沒聲音，所以開場就查。
func is_scene_complete() -> bool:
	for cue: int in Cue.values():
		if not CUE_VOLUME_DB.has(cue) or (CUE_STREAMS.get(cue, []) as Array).is_empty():
			push_error("聲音：表裡少了「%s」的音檔或音量" % Cue.keys()[cue])
			return false
	for music: AudioStreamOggVorbis in [BATTING_MUSIC, RESULT_MUSIC]:
		if not music.loop:
			push_error("聲音：音樂 %s 沒有開循環（.import 的 loop），放完就會停" % music.resource_path)
			return false
	return true


func play(cue: Cue, pitch_scale: float = 1.0) -> void:
	var cue_players: Array = _players.get(cue, [])
	if cue_players.is_empty():
		push_error("聲音：第 %d 種聲音沒有播放器，這一聲不放" % cue)
		return
	var player := cue_players[_next_variants[cue]] as AudioStreamPlayer
	_next_variants[cue] = (_next_variants[cue] + 1) % cue_players.size()
	player.pitch_scale = pitch_scale
	player.play()


# 開始畫面就放打擊音樂，按了開始接著放，不從頭來。輸了再來一次時音樂早就停了，才會從頭放。
func play_round_start() -> void:
	var is_playing := _music_player != null and _music_player.playing
	if is_playing and _music_player.stream == BATTING_MUSIC:
		# 可能正在淡掉或被連轟壓小聲，拉回原本的大小，不然會淡到沒聲音。
		_kill_music_tween()
		_music_player.volume_db = MUSIC_VOLUME_DB
		return
	_play_music(BATTING_MUSIC)


# 手指按下那一格：揮棒的風聲，碰到球再加打中的那一聲，有得分再加得分聲。
func play_swing(result: TimingJudge.SwingResult, gained_score: int) -> void:
	play(Cue.SWING)
	if CONTACT_CUES.has(result):
		play(CONTACT_CUES[result])
	if gained_score > 0:
		play(Cue.RUN)


# 沒打到的球飛完：球進捕手手套。最後一球還漏掉就沒過關，放嘆氣聲、打擊音樂淡掉。
func play_pitch_end(is_round_over: bool) -> void:
	play(Cue.MITT)
	if not is_round_over:
		play(Cue.MISS)
		return
	play(Cue.STRIKEOUT)
	fade_music_out()


# 球飛出去那一刻的慶祝聲。combo_count 是全壘打連到第幾支，沒連起來是 0。
func play_celebration(result: TimingJudge.SwingResult, combo_count: int) -> void:
	if combo_count > 0:
		play(Cue.COMBO, calc_combo_pitch_scale(combo_count))
	elif result in CHEER_RESULTS:
		play(Cue.CHEER_HIT)


static func calc_combo_pitch_scale(combo_count: int) -> float:
	return minf(1.0 + COMBO_PITCH_STEP * (combo_count - 2), MAX_COMBO_PITCH_SCALE)


# 放連到第幾支的升級音效，音樂先讓開。只有正在放音樂的那一份壓得到音樂，所以接在打擊畫面自己的聲音上。
func play_combo_voice(combo_count: int, _streak_score: int) -> void:
	var voice: AudioStream = COMBO_VOICES.get(mini(combo_count, ComboShow.MAX_COMBO), null)
	if voice == null or _voice_player == null:
		return
	_voice_player.stream = voice
	_voice_player.play()
	_kill_music_tween()
	_music_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_music_tween.tween_property(_music_player, "volume_db", DUCKED_MUSIC_DB, DUCK_FADE_SEC)
	_music_tween.tween_interval(voice.get_length())
	_music_tween.tween_property(_music_player, "volume_db", MUSIC_VOLUME_DB, DUCK_FADE_SEC)


# 結算頁揭曉有沒有破紀錄的那一刻：放一段短曲，結算頁的音樂接著循環。
func play_round_result(is_new_best: bool) -> void:
	play(Cue.NEW_BEST if is_new_best else Cue.ROUND_OVER)
	_play_music(RESULT_MUSIC)


# 離開結算頁：音樂和還沒放完的短曲一起停，不然會疊到下一輪。
func stop_round_result() -> void:
	_kill_music_tween()
	if _music_player != null:
		_music_player.stop()
	for cue: Cue in [Cue.NEW_BEST, Cue.ROUND_OVER]:
		for player: AudioStreamPlayer in _players.get(cue, []):
			player.stop()


func _add_player(stream: AudioStream, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.max_polyphony = MAX_POLYPHONY
	add_child(player)
	return player


func _play_music(music: AudioStreamOggVorbis) -> void:
	if _music_player == null:
		push_error("聲音：場景沒備齊，音樂不放")
		return
	_kill_music_tween()
	_music_player.stream = music
	_music_player.volume_db = MUSIC_VOLUME_DB
	_music_player.play()


# 音量用補間慢慢變，一下子切掉會聽得出斷層。補間跟著 physics 走，跟投球的秒數同一個步調。
func fade_music_out() -> void:
	if _music_player == null:
		return
	_kill_music_tween()
	_music_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_music_tween.tween_property(_music_player, "volume_db", SILENT_DB, MUSIC_FADE_OUT_SEC)
	_music_tween.tween_callback(_music_player.stop)


func _kill_music_tween() -> void:
	if _music_tween != null:
		_music_tween.kill()
