extends Node

## ゲーム全体で流すBGM。オートロードなのでシーン遷移をまたいで再生し続ける。
## oggを使う理由：Godot内蔵のmp3デコーダで一部の高ビットレートmp3に音割れ気味の
## アーティファクトが出る既知の問題を避けるため（コミュニティで広く報告されている）。
## ffmpegでの解析ではソースファイル自体はTrue Peak -1.0dBFSでクリップしておらず、
## デコード側の問題である可能性が高いと判断した。
##
## 選曲機能：sandbox/BGM/BGM.txt記載の3曲（いずれもDOVA-SYNDROME、ループ音源）を選択式にした。
## 全曲プリロードなので追加するたびにビルドサイズが増える点は将来の課題（ユーザー提供曲を
## user://から動的に読み込む方式にする場合は別途Mining.gd相当の「追加専用フォルダ」設計が要る）。
const TRACKS := [
	{
		"id": "eclipse_reborn", "title": "Eclipse Reborn",
		"stream": preload("res://audio/eclipse_reborn_3.ogg"),
		"credit": "作曲：MFP【Marron Fields Production】、DOVA-SYNDROME",
	},
	{
		"id": "hirusagari_kibun", "title": "昼下がり気分",
		"stream": preload("res://audio/hirusagari_kibun.ogg"),
		"credit": "作曲：KK、DOVA-SYNDROME",
	},
	{
		"id": "noraneko", "title": "野良猫は宇宙を目指した",
		"stream": preload("res://audio/noraneko_wa_uchuu_wo_mezashita.ogg"),
		"credit": "作曲：しゃろう、DOVA-SYNDROME",
	},
]
const DEFAULT_TRACK_ID := "eclipse_reborn"

const CONFIG_PATH := "user://settings.cfg"
const DEFAULT_VOLUME := 0.6
const BUS_NAME := "Music"

## 設定画面(overlay_panel.gd show_settings())のスライダーが扱う0.0〜1.0の線形値。
var volume: float = DEFAULT_VOLUME
## 現在選択中の曲id（TRACKS内のid）。user://settings.cfgに永続化されるため、
## セーブデータ（save_system.gd）とは独立にニューゲームを跨いで引き継がれる。
var track_id: String = DEFAULT_TRACK_ID

var _player: AudioStreamPlayer

func _ready() -> void:
	_setup_bus()
	_player = AudioStreamPlayer.new()
	_player.bus = BUS_NAME
	add_child(_player)
	## AudioStreamOggVorbis.loopに頼らず finished シグナルで繋ぎ直す（バージョン依存を避けるため）。
	## 曲を切り替えてもstreamを差し替えるだけで同じ接続を使い回せる。
	_player.finished.connect(_player.play)
	_load_settings()
	_player.stream = _stream_for(track_id)
	_apply_volume()
	_player.play()

## 専用バスを経由させ、リミッターを掛けておく理由はset_volume()と同じ
## （音量スライダーや将来追加されうる他の音との組み合わせでの0dBFS超えをソフトに制限する）。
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
	_save_settings()

## overlay_panel.gd「設定」画面の選曲ドロップダウン用。存在しないidが来ても無視する
## （設定ファイル改変等での不正値を静かに無視するため）。
func set_track(id: String) -> void:
	if not _track_exists(id):
		return
	if id == track_id:
		return
	track_id = id
	_player.stream = _stream_for(id)
	_player.play()
	_save_settings()

func current_track() -> Dictionary:
	return _find_track(track_id)

func _track_exists(id: String) -> bool:
	return not _find_track(id).is_empty()

func _find_track(id: String) -> Dictionary:
	for t in TRACKS:
		if t.id == id:
			return t
	return {}

func _stream_for(id: String) -> AudioStream:
	var t: Dictionary = _find_track(id)
	if t.is_empty():
		return TRACKS[0].stream
	return t.stream

func _apply_volume() -> void:
	_player.volume_db = linear_to_db(volume) if volume > 0.0 else -80.0

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		volume = config.get_value("audio", "bgm_volume", DEFAULT_VOLUME)
		var loaded_id: String = config.get_value("audio", "bgm_track", DEFAULT_TRACK_ID)
		track_id = loaded_id if _track_exists(loaded_id) else DEFAULT_TRACK_ID

## 他の設定項目を消さないよう、保存前に既存ファイルを読み直してから上書きする。
func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(CONFIG_PATH)
	config.set_value("audio", "bgm_volume", volume)
	config.set_value("audio", "bgm_track", track_id)
	config.save(CONFIG_PATH)
