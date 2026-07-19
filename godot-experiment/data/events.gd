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
		"requires": "", "target_id": "earth_trojans",
		"check": func() -> bool:
			return Bodies.find_body("earth_trojans").get("discovered", []).size() > 0,
	},
	{
		"id": "tutorial_02_dispatch_trojans",
		"title": "チュートリアル：菌を送る",
		"body": "調査で見つかった天体に菌を送ってみましょう。発見済み天体を1つ選び、「菌を送る」を実行してください。",
		"requires": "tutorial_01_survey_trojans", "target_id": "earth_trojans",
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
		"requires": "tutorial_02_dispatch_trojans", "target_id": "chronos",
		## chronos限定にすると、プレイヤーが（先の派遣を見越して）代謝株を先に金星・火星へ
		## 直接送った場合にこのイベントだけ永久に未達成のまま残り、check_progress()が
		## _active_idしか見ない実装と組み合わさって以降のチェーン全体が進まなくなる
		## 不具合があった。「任意の天体」まで緩めるとeuropa（最初から代謝株コロニーが
		## 稼働中）で即達成になりチュートリアルとして機能しなくなるため、chronos（指示通り）と
		## venus・mars（後続イベントを見越して先に送った場合）だけを見る。
		"check": func() -> bool:
			for target in ["chronos", "venus", "mars"]:
				for entry in Colonies.get_colony(target).get("species", []):
					if entry.key == "metabolism":
						return true
			return false,
	},
	{
		"id": "mars_04_survey",
		"title": "火星テラフォーミング：調査",
		"body": "火星（希薄なCO2大気）からテラフォーミングを始めましょう。金星より軸影響値が全体的に低く、扱いやすい入門向けの天体です。火星を選び、「調査船を送る」を実行してください。",
		"requires": "tutorial_03_metal_production", "target_id": "mars",
		"check": func() -> bool:
			return Bodies.find_body("mars").get("explored", false),
	},
	{
		"id": "mars_05_dispatch",
		"title": "火星テラフォーミング：菌を送り込む",
		"body": "火星に光合成株・胞子株・耐久株・代謝株の4株を送ってください（複合適応が無いと個体数が増えても頭打ちになります）。",
		"requires": "mars_04_survey", "target_id": "mars",
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("mars").get("species", []):
				keys.append(entry.key)
			return "photo" in keys and "spore" in keys and "armor" in keys and "metabolism" in keys,
	},
	{
		"id": "mars_06_terraform_complete",
		"title": "火星テラフォーミング：完了",
		"body": "火星が地球型大気になりました。",
		"requires": "mars_05_dispatch", "target_id": "mars",
		"check": func() -> bool:
			return Bodies.find_body("mars").get("atmosphere_type", "") == "earth_like",
	},
	{
		"id": "venus_07_metabolism_dispatch",
		"title": "金星テラフォーミング：菌を送り込む",
		"body": "火星の次は金星（高温・高圧・強酸性の3軸フル環境）です。金星を選び、「増援を送る」で【必須】光合成株・代謝株・胞子株の3つを送ってください（適合率で見ると低く出ますが問題ありません）。既に定着している耐久株と合わせて胞子＋耐久＋代謝が揃うことで、高温・高圧・酸性への適応が始まります──胞子株が欠けると適応が一切始まらず、大気産生種・硫黄代謝種はどれだけ待っても発現しません。",
		"requires": "mars_06_terraform_complete", "target_id": "venus",
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("venus").get("species", []):
				keys.append(entry.key)
			return "photo" in keys and "metabolism" in keys and "spore" in keys,
	},
	{
		"id": "venus_08_species_emerged",
		"title": "金星テラフォーミング：新種の発現を待つ",
		"body": "定着を維持し続けると、条件が整った株から大気産生種（気温・気圧担当）と硫黄代謝種（酸性担当・EU/金属副収入）が発現します。時間経過（速度倍率を上げると早く進みます）で待ちましょう。",
		"requires": "venus_07_metabolism_dispatch", "target_id": "venus",
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("venus").get("species", []):
				keys.append(entry.key)
			return "atmo_producer" in keys and "sulfur_metabolizer" in keys,
	},
	{
		"id": "venus_09_terraform_complete",
		"title": "金星テラフォーミング：完了",
		"body": "気温・気圧・酸性が地球圏水準に収束し、金星が地球型大気になりました。",
		"requires": "venus_08_species_emerged", "target_id": "venus",
		"check": func() -> bool:
			return Bodies.find_body("venus").get("atmosphere_type", "") == "earth_like",
	},
]

var _completed: Dictionary = {}
var _active_id: String = ""
var _finished: bool = false

func _ready() -> void:
	_try_start_next()

## 「ニューゲーム」用。
func reset() -> void:
	_completed = {}
	_active_id = ""
	_finished = false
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
			"title": event.title, "body": event.body, "state": state,
			"requires_title": _find(event.requires).get("title", ""),
		})
	return result

## save_system.gd用。
func get_save_state() -> Dictionary:
	return {"completed": _completed, "active_id": _active_id, "finished": _finished}

## save_system.gd用。_active_id・_finishedはセーブから復元せず、_completedだけを
## 復元してから_try_start_next()で毎回組み直す。CHAINにこのセーブ後に新しいイベントが
## 追加されている場合（開発中にイベントを継ぎ足した等）、旧セーブの_active_id/_finishedが
## 空／trueのまま固定化されて新しいイベントが二度と始まらない、という不整合を防ぐため
## （_try_start_next()は_completedにあるIDだけを見て次のイベントを探すので、CHAIN側が
## 伸びていれば自然に拾い直せる）。event_startedの再発火はevent_panel.gd・main.gdの
## 同期のため_try_start_next()内で行われる。
func load_save_state(data: Dictionary) -> void:
	_completed = data.get("completed", {})
	_active_id = ""
	_finished = false
	_try_start_next()

## Missions完了などゲーム状態が変わった後に呼ぶ。_active_idだけでなくCHAIN全体を毎回
## 先頭から見直し、requiresを満たし・check()も真になっているイベントを連鎖的に完了させる。
## 「_active_idの1件だけを見る」実装だと、プレイヤーがガイドの順番通りに進めず先の操作を
## 済ませてしまった場合（例：tutorial_03の指示通りchronosへ送らず、venus_04を見越して
## 金星へ直接代謝株を送った等）、手前のイベントが未達成のまま残り続け、後ろの状態が
## 実際には完了していても永久に気付けなかった（金星テラフォーミングが完了しているのに
## イベント一覧に残り続け、火星のイベントへ進まない不具合の原因）。
func check_progress() -> void:
	var advanced := false
	var completed_one := true
	while completed_one:
		completed_one = false
		for event in CHAIN:
			if _completed.has(event.id):
				continue
			if event.requires != "" and not _completed.has(event.requires):
				break
			if not event.check.call():
				break
			_completed[event.id] = true
			event_completed.emit(event.id)
			completed_one = true
			advanced = true
			break
	if advanced:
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
