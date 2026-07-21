extends Node

## TODO.md「イベント実装（ウィンドウ表示）」のうち、まず条件達成型をチュートリアル用の
## チェーンとして実装したもの。events.mdの突発型・条件達成後突発型はまだ含まない
## （将来、CHAINとは別のプールとして追加する想定）。
##
## 各イベントは {id, title, body, requires, check} を持つ。requires=""は開始条件なし
## （自動開始）、それ以外は指定idのイベントが完了済みであることが開始条件になる。
## checkはCallable（引数無し・bool返し）で、現在の達成条件を毎回評価する。
##
## 完全な一本道ではなく、同じrequiresを共有する分岐を許容する（例：mars_06は
## mars_05と同じrequiresのvenus_07とは独立に、プレイヤー操作を待たず自動収束する）。
## _active_id（HUD等が表示する「今の目標」）は分岐が複数同時に成立可能な間、CHAIN内で
## 先に出てくる方だけが選ばれる（_try_start_next()参照）。プレイヤー操作を必要としない
## 背景イベント（mars_06等）は、プレイヤー操作が必要な分岐（venus_07等）より後ろに置くことで
## 「今すぐ何をすればいいか」の表示を占有しないようにする。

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
		"id": "venus_07_metabolism_dispatch",
		"title": "金星テラフォーミング：菌を送り込む",
		## requiresはmars_06_terraform_complete（火星の大気収束＝プレイヤー操作不要で
		## 完了まで100+ヶ月かかりうる）ではなく、あえてmars_05_dispatch（火星に菌を
		## 送り終えた時点）にしている。火星の完了待ちで金星の着手までブロックすると、
		## 待機中プレイヤーがその間ずっと何もできない無駄な待ち時間になっていた
		## （火星は以後CHAIN後方のmars_06として、プレイヤー操作を挟まず背景で自動完了する）。
		"body": "火星の次は金星（高温・高圧・強酸性の3軸フル環境）です。金星を選び、「増援を送る」で【必須】光合成株・代謝株・胞子株の3つを送ってください（適合率で見ると低く出ますが問題ありません）。既に定着している耐久株と合わせて胞子＋耐久＋代謝が揃うことで、高温・高圧・酸性への適応が始まります──胞子株が欠けると適応が一切始まらず、大気産生種・硫黄代謝種はどれだけ待っても発現しません。火星の大気収束は菌を送り終えていれば背景で並行して進むので、待たずに着手できます。",
		"requires": "mars_05_dispatch", "target_id": "venus",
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
		"title": "金星テラフォーミング：大気収束を待つ",
		## mars_06_terraform_complete同様、「完了」ではなく「待つ」にしている理由は
		## そちらのコメント参照（進行中の間もこのtitleがそのまま表示されるため）。
		"body": "大気産生種・硫黄代謝種の働きで、気温・気圧・酸性が少しずつ地球圏水準へ収束していきます。完了まで、時間経過（速度倍率を上げると早く進みます）で待ちましょう。",
		"requires": "venus_08_species_emerged", "target_id": "venus",
		"check": func() -> bool:
			return Bodies.find_body("venus").get("atmosphere_type", "") == "earth_like",
	},
	{
		"id": "mars_10_migration_tech",
		"title": "火星移民：技術開発",
		## requiresはmars_05_dispatch（venus_07・mars_06と同じ分岐点）にする。ジオデシックドームは
		## 天体の大気組成（atmosphere_type）とは無関係に、調査済み・菌の定着済みでさえあれば
		## 建設できる（habitation.gd can_build_geodesic_at参照）。菌の定着はmars_05_dispatchの
		## 時点で既に満たされているため、火星のテラフォーミング完了（mars_06）や金星編
		## （venus_07〜09）の完了を待たせる必然性が無い。venus_07のコメントと同じ理由で、
		## 完了までに時間のかかる他分岐の待機中もプレイヤーが手を動かせるようにする。
		##
		## CHAIN内の配置はvenus_09の後・mars_06（プレイヤー操作不要の背景イベント）の前にする。
		## _try_start_next()は配列先頭から見て最初に条件を満たした未完了イベントを_active_idに
		## 選ぶため、この配置により①金星編が最優先で表示され、②金星編完了後は火星移民編が
		## 表示され、③mars_06はどちらの操作も要らない背景イベントとして最後に回る。
		## ただしcheck_progress()はCHAIN全体を毎月スキャンするため（ファイル冒頭コメント参照）、
		## _active_idが金星編を指している間にプレイヤーが先んじて火星移民の技術開発を終えていれば、
		## 表示を待たずに静かに達成扱いになる（mars_06と同じ挙動）。
		"body": "火星への人類移民には3つの技術が必要です。技術ツリーを開き、重力順応技術・ジオデシックドーム・移民船建造を開発してください（ジオデシックドームは重力順応技術を先に開発しないと選べません）。",
		"requires": "mars_05_dispatch", "target_id": "mars",
		"check": func() -> bool:
			return Research.level_of("gravity_adaptation") > 0 \
				and Research.level_of("geodesic_dome") > 0 \
				and Research.level_of("migrant_ship") > 0,
	},
	{
		"id": "mars_11_build_dome_and_habitat",
		"title": "火星移民：ドームと居住区を建設",
		"body": "火星を選び、管理区域欄のエリアグリッドから空きエリアを1つ選んでください。「ジオデシックドームを建設」を実行し、完成を待ってから同じエリアで「居住区を建設」を実行します（どちらも建設には数十日かかります）。",
		"requires": "mars_10_migration_tech", "target_id": "mars",
		"check": func() -> bool:
			for a in Habitation.get_zone("mars").areas:
				if a.facility == "habitat":
					return true
			return false,
	},
	{
		"id": "mars_12_send_migrants",
		"title": "火星移民：移民船を送る",
		"body": "居住区の準備が整いました。管理区域欄の「移民船を送る」を実行してください。到着すると火星に人類の人口が発生します。",
		"requires": "mars_11_build_dome_and_habitat", "target_id": "mars",
		"check": func() -> bool:
			return Habitation.get_zone("mars").population > 0.0,
	},
	{
		"id": "snow_01_mars_shipyard",
		"title": "スノーライン超え：火星に造船所を建設",
		"body": "火星の管理区域に造船所を建設してください。造船所を持つ天体は、目的地に近ければ地球圏の代わりに出発点として自動的に選ばれます──火星は地球圏より木星圏に近いため、以後の遠征日数が短縮されます。",
		"requires": "mars_12_send_migrants", "target_id": "mars",
		"check": func() -> bool:
			for a in Habitation.get_zone("mars").areas:
				if a.facility == "shipyard":
					return true
			return false,
	},
	{
		"id": "snow_02_fungal_reinforce",
		"title": "スノーライン超え：菌強化Lv3",
		## target_idは特定の天体に紐付かない（技術ツリーでの開発のみが必要な行動のため）ので
		## 空のままにする。mars_10_migration_techのようにtarget_idを流用して天体を光らせる
		## 手も検討したが、この技術はスノーライン以遠の全天体に効くため特定の1天体を選ぶと
		## かえって誤解を招くと判断した。
		"body": "技術ツリーで「菌強化」をLv3まで開発してください。Lv3になるとスノーライン（火星と小惑星帯の間）以遠の天体でも追加の耐性ボーナスが働くようになり、実用的な生息が可能になります。",
		"requires": "snow_01_mars_shipyard", "target_id": "",
		"check": func() -> bool:
			return Research.level_of("fungal_reinforce") >= 3,
	},
	{
		"id": "snow_03_survey_ceres",
		"title": "スノーライン超え：ケレスを調査",
		"body": "小惑星帯唯一の準惑星、ケレスを調査しましょう。ケレスを選び、「調査船を送る」を実行してください。",
		"requires": "snow_02_fungal_reinforce", "target_id": "ceres",
		"check": func() -> bool:
			return Bodies.find_body("ceres").get("explored", false),
	},
	{
		"id": "snow_04_jupiter_colonize",
		"title": "スノーライン超え：木星へ定着",
		"body": "木星へ菌を送りましょう。菌強化Lv3の耐性ボーナスがあれば、スノーライン以遠でも十分な適合率を確保できます。木星を選び、「菌を送る」を実行してください。",
		"requires": "snow_03_survey_ceres", "target_id": "jupiter",
		"check": func() -> bool:
			return Colonies.has_colony("jupiter"),
	},
	{
		"id": "mars_06_terraform_complete",
		"title": "火星テラフォーミング：大気収束を待つ",
		## この文言はevent_panel.gdの達成ポップアップ（"達成：%s"）でも使い回されるため、
		## 完了前は「待つ」、達成後は「達成：〜大気収束を待つ」となる。以前はここに
		## 「火星テラフォーミング：完了」を置いていたが、進行中（未達成）の間もこの
		## titleがHUDの「目標：」・detail_panel.gdの🎯ヒント・イベント一覧にそのまま
		## 表示されるため、「まだ終わっていないのに完了と表示される」誤解の原因になっていた
		## （実際にはBodies.apply_terraform_progress()が月0.6%ずつ軸を収束させ、進捗100%で
		## atmosphere_typeがearth_likeになった時点で初めてcheck()がtrueになる）。
		##
		## requiresはmars_05_dispatchのまま（venus_07と同じ）だが、CHAINの末尾に置くことで
		## _try_start_next()がvenus_07側を優先して_active_idに選ぶ（ファイル冒頭コメント
		## 参照）。プレイヤー操作は要らないので、HUDの「今の目標」表示を占有しなくてよい。
		"body": "定着を維持し続けると、光合成株から大気産生種が発現し、火星の大気組成が少しずつ地球型へ収束していきます──大気産生種が発現するまでは進捗が動きません。時間経過（速度倍率を上げると早く進みます）で待ちましょう。金星の作業と並行して進みます。",
		"requires": "mars_05_dispatch", "target_id": "mars",
		"check": func() -> bool:
			return Bodies.find_body("mars").get("atmosphere_type", "") == "earth_like",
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
##
## "進行中"はevent.id == _active_idではなく、requiresが満たされているかどうかで判定する。
## 分岐（ファイル冒頭コメント参照）がある場合、_active_idはCHAIN内で先に出てくる方
## （プレイヤー操作が要る方）にしか付かないため、_active_id一致だけで判定すると
## 背景で並行進行中の方（mars_06等）が実際には進行中なのに「未開始・要：（既に完了済の
## イベント）達成」と表示されてしまう（要求は満たしているのに、という誤解の元になる）。
func chain_status() -> Array:
	var result: Array = []
	for event in CHAIN:
		var state: String
		if _completed.has(event.id):
			state = "完了"
		elif event.requires == "" or _completed.has(event.requires):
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
##
## ブロックされている（requires未達 or check()がまだfalse）イベントは、以前はそこで
## for文全体をbreakしてスキャンを打ち切っていたが、これだとCHAIN内の分岐（ファイル冒頭
## コメント参照）で、片方が長時間ブロックされている間もう片方が既に完了していても
## 検出できなかった（例：mars_06が収束待ちの間、先に済んだvenus_07が拾われない）。
## continueでその項目だけ読み飛ばし、残り全項目を毎回スキャンすることで、分岐を
## 独立に進行させる。
func check_progress() -> void:
	var advanced := false
	var completed_one := true
	while completed_one:
		completed_one = false
		for event in CHAIN:
			if _completed.has(event.id):
				continue
			if event.requires != "" and not _completed.has(event.requires):
				continue
			if not event.check.call():
				continue
			_completed[event.id] = true
			event_completed.emit(event.id)
			completed_one = true
			advanced = true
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
