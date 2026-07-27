extends Node

## ゲーム全体で流すBGM。オートロードなのでシーン遷移をまたいで再生し続ける。
## oggを使う理由：Godot内蔵のmp3デコーダで一部の高ビットレートmp3に音割れ気味の
## アーティファクトが出る既知の問題を避けるため（コミュニティで広く報告されている）。
## ffmpegでの解析ではソースファイル自体はTrue Peak -1.0dBFSでクリップしておらず、
## デコード側の問題である可能性が高いと判断した。
const BGM := preload("res://audio/eclipse_reborn_3.ogg")

const CONFIG_PATH := "user://settings.cfg"
const DEFAULT_VOLUME := 0.6
const BUS_NAME := "Music"

## 設定画面(overlay_panel.gd show_settings())のスライダーが扱う0.0〜1.0の線形値。
var volume: float = DEFAULT_VOLUME

var _player: AudioStreamPlayer

func _ready() -> void:
	_setup_bus()
	_player = AudioStreamPlayer.new()
	_player.stream = BGM
	_player.bus = BUS_NAME
	add_child(_player)
	## AudioStreamOggVorbis.loopに頼らず finished シグナルで繋ぎ直す（バージョン依存を避けるため）。
	_player.finished.connect(_player.play)
	_load_volume()
	_apply_volume()
	_player.play()

## Master直下ではなく専用バスを経由させ、リミッターを掛けておく。音量スライダーや
## 将来追加されうる他の音（効果音等）との組み合わせで万一0dBFSを超えても、
## 単純なデジタルクリップ（＝音割れ）ではなくソフトに制限がかかるようにするため。
func _setup_bus() -> void:
	if AudioServer.get_bus_index(BUS_NAME) != -1:
		return
	var idx: int = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, BUS_NAME)
	AudioServer.set_bus_send(idx, "Master")
	AudioServer.add_bus_effect(idx, AudioEffectLimiter.new())

func set_volume(v: float) -> void:
	volume = clamp(v, 0.0, 1.0)
	_apply_volume()
	_save_volume()

func _apply_volume() -> void:
	_player.volume_db = linear_to_db(volume) if volume > 0.0 else -80.0

func _load_volume() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		volume = config.get_value("audio", "bgm_volume", DEFAULT_VOLUME)

func _save_volume() -> void:
	## 他の設定項目を消さないよう、保存前に既存ファイルを読み直してから上書きする。
	var config := ConfigFile.new()
	config.load(CONFIG_PATH)
	config.set_value("audio", "bgm_volume", volume)
	config.save(CONFIG_PATH)
