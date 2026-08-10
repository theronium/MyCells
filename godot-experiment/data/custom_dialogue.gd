extends Node

## TODO.md「案b着手前の検討事項」②カスタム会話ファイル。デフォルトの会話データ
## （events.gd）は書き換えず、user://custom_dialogue/配下に置かれたテキストファイルで
## イベントごとの会話を上書きできるようにする。ファイルを削除すればデフォルトへ
## 自動的にフォールバックする（専用の「元に戻す」UIは持たない）。
##
## フォーマット（独自の簡易スクリプト形式。JSONは改行が\nエスケープ必須で手書き
## しづらいため見送った──TODO.md参照）：
##   @event_id
##   speaker: 本文（1行＝1ターン）
##   speaker@side: 配置サイドを明示する場合（side="left"/"right"）
##       行頭に空白を入れた続き行は、直前のターン本文への改行付き追記になる
##   @speaker id name=表示名 portrait=画像パス side=デフォルト配置
##   # コメント行
##
## speaker id（"master"/"navi"は予約済みビルトイン）は英数字スラッグを想定し、
## 表示名（日本語、変更されうる）とは分離する。@speaker宣言はフォルダ内の全ファイルを
## またいで共有される単一のレジストリに登録されるため、一度どこかのファイルで
## 宣言したキャラクターは他の会話ファイルからもidだけで参照できる（同idの再宣言は
## 後から読んだファイルが勝つ）。

const CUSTOM_DIALOGUE_DIR := "user://custom_dialogue/"

## ビルトインの話者。event_panel.gdのMasterPortrait/NaviPortraitに対応するデフォルトの
## 2人。@speaker宣言で同idを使えば上書きできる（TODO.md「ユーザー追加キャラクターの
## キー」参照：入れ替えるか追加キャラクターにするかは、同じ宣言の仕組みで両立する）。
const BUILTIN_SPEAKERS := {
	"master": {"name": "主人", "portrait": "res://images/master_portrait.png", "side": "left"},
	"navi": {"name": "ナビ", "portrait": "res://images/navi_portrait.png", "side": "right"},
}

var _overrides: Dictionary = {}  # event_id -> Array[{speaker, text, side?}]
var _speakers: Dictionary = {}   # speaker_id -> {name, portrait, side}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CUSTOM_DIALOGUE_DIR)
	_scan()

## event_panel.gd用。上書きが無ければ空配列を返す（呼び出し側は空配列を「デフォルトの
## 本文を使う」フォールバック判定に使う）。
func get_dialogue(event_id: String) -> Array:
	return _overrides.get(event_id, [])

## 未知のidが参照された場合はナビの見た目にフォールバックする。会話ファイルの
## 誤字で顔無し・名前無しの吹き出しになるより、見た目が多少ずれて気付ける方が
## デバッグしやすい。
func get_speaker(id: String) -> Dictionary:
	return _speakers.get(id, _speakers["navi"])

func _scan() -> void:
	_speakers = BUILTIN_SPEAKERS.duplicate(true)
	_overrides.clear()
	var dir := DirAccess.open(CUSTOM_DIALOGUE_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.ends_with(".txt"):
			_parse_file(CUSTOM_DIALOGUE_DIR + fname)
		fname = dir.get_next()
	dir.list_dir_end()

func _parse_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var current_event := ""
	while not file.eof_reached():
		var raw: String = file.get_line()
		var trimmed: String = raw.strip_edges()
		if trimmed == "" or trimmed.begins_with("#"):
			continue
		## 行頭に空白があり、かつ直前に既にターンがある場合は続き行（改行付き追記）
		## として扱う。TODO.md記載の例（navi:本文が2物理行に渡る）と同じ書き方。
		var has_active_turn: bool = current_event != "" and not _overrides.get(current_event, []).is_empty()
		if (raw.begins_with(" ") or raw.begins_with("\t")) and has_active_turn:
			var turns: Array = _overrides[current_event]
			turns[turns.size() - 1]["text"] += "\n" + trimmed
			continue
		if trimmed.begins_with("@speaker "):
			_parse_speaker_line(trimmed)
		elif trimmed.begins_with("@"):
			current_event = trimmed.substr(1).strip_edges()
			if not _overrides.has(current_event):
				_overrides[current_event] = []
		else:
			_parse_turn_line(trimmed, current_event)
	file.close()

## `@speaker id name=表示名 portrait=パス side=left|right` を解釈する。name/portrait/side
## はキー=値のトークン（空白区切り、順不同・省略可）。既に登録済みのidを再宣言した
## 場合は既存エントリに上書きマージする（一部のフィールドだけ更新することも可能）。
func _parse_speaker_line(line: String) -> void:
	var tokens: PackedStringArray = line.substr(len("@speaker ")).split(" ", false)
	if tokens.is_empty():
		return
	var id: String = tokens[0]
	var entry: Dictionary = _speakers.get(id, {}).duplicate(true)
	for i in range(1, tokens.size()):
		var token: String = tokens[i]
		var eq: int = token.find("=")
		if eq == -1:
			continue
		var key: String = token.substr(0, eq)
		var value: String = token.substr(eq + 1)
		match key:
			"name":
				entry["name"] = value
			"portrait":
				entry["portrait"] = value
			"side":
				entry["side"] = value
	_speakers[id] = entry

## `speaker[@side]: text` を解釈し、current_eventのターン配列へ1件追加する。
## current_eventが空（@event_idヘッダーより前に本文行が来た）場合は無視する
## （不正なファイルで意図しないイベントに紛れ込むのを防ぐ）。
func _parse_turn_line(line: String, current_event: String) -> void:
	if current_event == "":
		return
	var colon: int = line.find(":")
	if colon == -1:
		return
	var head: String = line.substr(0, colon).strip_edges()
	var text: String = line.substr(colon + 1).strip_edges()
	var speaker: String = head
	var side: String = ""
	var at: int = head.find("@")
	if at != -1:
		speaker = head.substr(0, at)
		side = head.substr(at + 1)
	var turn: Dictionary = {"speaker": speaker, "text": text}
	if side != "":
		turn["side"] = side
	_overrides[current_event].append(turn)
