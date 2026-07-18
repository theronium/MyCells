extends Node

## TODO.md「イベント実装（ウィンドウ表示）」のうち、まず条件達成型をチュートリアル用の
## 一本道チェーンとして実装したもの。events.mdの突発型・条件達成後突発型はまだ含まない
## （将来、CHAINとは別のプールとして追加する想定）。
##
## 各イベントは {id, title, body, requires, check} を持つ。requires=""は開始条件なし
## （自動開始）、それ以外は指定idのイベントが完了済みであることが開始条件になる。
## checkはCallable（引数無し・bool返し）で、現在の達成条件を毎回評価する。

signal event_started(event: Dictionary)
signal event_completed(event_id: String)
signal chain_completed()

## constにできない：checkのラムダ（func():...）はコンパイル時定数式として扱われないため
## （GDScriptの制約）。読み取り専用として使うだけなのでstatic varで代用する。
static var CHAIN := [
	{
		"id": "tutorial_01_survey_trojans",
		"title": "チュートリアル：最初の調査",
		"body": "地球圏トロヤ群を調べてみましょう。トロヤ群の点を選択し、詳細パネルから「調査船を送る・新規発見」を実行してください。",
		"requires": "",
		"check": func() -> bool:
			return Bodies.find_body("earth_trojans").get("discovered", []).size() > 0,
	},
	{
		"id": "tutorial_02_dispatch_trojans",
		"title": "チュートリアル：菌を送る",
		"body": "調査で見つかった天体に菌を送ってみましょう。発見済み天体を1つ選び、「菌を送る」を実行してください。",
		"requires": "tutorial_01_survey_trojans",
		"check": func() -> bool:
			for d in Bodies.find_body("earth_trojans").get("discovered", []):
				if Colonies.has_colony(d.id):
					return true
			return false,
	},
	{
		"id": "tutorial_03_metal_production",
		"title": "チュートリアル：資源を掘る",
		"body": "菌はエネルギーだけでなく、金属・レアメタルも産出できます。株ごとの得意分野が影響し、代謝株は資源採取が得意です。地球圏（起点）を選び、「増援を送る」で代謝株を送ってみましょう。",
		"requires": "tutorial_02_dispatch_trojans",
		"check": func() -> bool:
			for entry in Colonies.get_colony("chronos").get("species", []):
				if entry.key == "metabolism":
					return true
			return false,
	},
]

var _completed: Dictionary = {}
var _active_id: String = ""
var _finished: bool = false

func _ready() -> void:
	_try_start_next()

func current_objective_text() -> String:
	if _active_id == "":
		return ""
	return _find(_active_id).get("title", "")

## overlay_panel.gd「未完了のイベント一覧」用。idを渡さず外部から参照できる公開版の_find()。
func get_event(id: String) -> Dictionary:
	return _find(id)

## event_panel.gd起動時の同期用。Eventsはオートロードなのでシーンより先に_ready()が走り、
## 最初のevent_startedは誰も聞いていない状態で発火済みになる。event_panel.gdは接続後に
## これを呼んで、聞き逃した分を追いつく。
func get_active_event() -> Dictionary:
	if _active_id == "":
		return {}
	return _find(_active_id)

## UI表示用：チェーン全体の状態を返す（[{title, state, requires_title}]）。
## stateは"完了"/"進行中"/"未開始"。requires_titleは未開始の場合に「何を終えれば
## 始まるか」を示すため（空なら前提無し＝順番待ちしているだけ）。
func chain_status() -> Array:
	var result: Array = []
	for event in CHAIN:
		var state: String
		if _completed.has(event.id):
			state = "完了"
		elif event.id == _active_id:
			state = "進行中"
		else:
			state = "未開始"
		result.append({
			"title": event.title, "state": state,
			"requires_title": _find(event.requires).get("title", ""),
		})
	return result

## save_system.gd用。
func get_save_state() -> Dictionary:
	return {"completed": _completed, "active_id": _active_id, "finished": _finished}

## save_system.gd用。読み込んだアクティブイベントをevent_startedとして再発火することで、
## event_panel.gd（ポップアップ）とmain.gd（HUD目標ラベル）は既存の配線のまま同期される。
func load_save_state(data: Dictionary) -> void:
	_completed = data.get("completed", {})
	_active_id = data.get("active_id", "")
	_finished = data.get("finished", false)
	if _active_id != "":
		event_started.emit(_find(_active_id))

## Missions完了などゲーム状態が変わった後に呼ぶ。進行中イベントの達成条件を満たしていれば
## 完了扱いにし、次のイベントを（あれば）開始する。
func check_progress() -> void:
	if _active_id == "":
		return
	var event: Dictionary = _find(_active_id)
	if event.is_empty() or not event.check.call():
		return
	_completed[_active_id] = true
	event_completed.emit(_active_id)
	_try_start_next()

func _find(id: String) -> Dictionary:
	for event in CHAIN:
		if event.id == id:
			return event
	return {}

func _try_start_next() -> void:
	for event in CHAIN:
		if _completed.has(event.id):
			continue
		if event.requires != "" and not _completed.has(event.requires):
			continue
		_active_id = event.id
		event_started.emit(event)
		return
	_active_id = ""
	if not _finished and _completed.size() > 0:
		_finished = true
		chain_completed.emit()
