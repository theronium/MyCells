extends Control

@onready var orbit_map: Node2D = $VBoxRoot/Stage/OrbitMap
@onready var detail_panel: PanelContainer = $DetailPanel
@onready var month_label: Label = $VBoxRoot/HUD/VBox/HBox/MonthLabel
## 目標イベント文言は長くなりうる（例：「金星テラフォーミング：菌を送り込む」）ため、
## HBoxの他要素と横に並べるとSpeedOptionが画面外へ押し出されてしまっていた。HUD/VBoxで
## 縦に段を分け、ObjectiveLabelだけ独立した行にすることで幅の取り合いを避けている。
@onready var objective_label: Label = $VBoxRoot/HUD/VBox/ObjectiveLabel
@onready var eu_label: Label = $VBoxRoot/HUD/VBox/HBox/EuLabel
@onready var metal_label: Label = $VBoxRoot/HUD/VBox/HBox/MetalLabel
@onready var rare_metal_label: Label = $VBoxRoot/HUD/VBox/HBox/RareMetalLabel
@onready var federation_label: Label = $VBoxRoot/HUD/VBox/HBox/FederationLabel
@onready var overlay = $Overlay
@onready var event_panel = $EventPanel
@onready var _quit_confirm_dialog: ConfirmationDialog = $QuitConfirmDialog

@onready var _speed_option: OptionButton = $VBoxRoot/HUD/VBox/HBox/SpeedOption
@onready var _speed_hint_label: Label = $VBoxRoot/HUD/VBox/HBox/SpeedHintLabel

## 1000/5000はデバッグ用の高速倍率。orbit_map.gd「高速倍率では1フレームで複数日経過
## しうるため、取りこぼさないよう1日ずつ処理する」の通り日次処理自体は正確だが、
## コロニー数が多い終盤ほど1フレームの計算量が増えるため描画がカクつく場合がある。
const SPEED_OPTIONS := [1.0, 10.0, 50.0, 100.0, 200.0, 1000.0, 5000.0]

## ユーザー提案（2026-08-11）：ウィンドウタイトルの「(DEBUG)」表記にビルド識別用の文字列を
## 添える。コード変更後にゲームを再起動したつもりが実は古いプロセスのままだった、という
## 事故（GDScriptの変更はホットリロードされない場合がある）に気付けるようにするための
## 目印。値を変えるたびにウィンドウタイトルが変わるので、変更ごとに手で更新する。
const DEBUG_BUILD_TAG := "build-2026-08-12b"

@onready var _tech_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/TechButton
@onready var _survey_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/SurveyButton
@onready var _economy_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/EconomyButton
@onready var _events_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/EventsButton
@onready var _history_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/HistoryButton
@onready var _save_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/SaveButton
@onready var _load_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/LoadButton
## 以前はLinkButton（ヘルプ本文を直接開くだけ）だったが、菌種一覧との内容重複と
## ヘッダーの過密（ユーザー指摘2026-08-12）を解消するため、MenuButton（プルダウン）に
## 変更し「菌種図鑑」もここへ統合した（_setup_help_menu()参照）。
@onready var _help_button: MenuButton = $VBoxRoot/MenuBar/MenuHBox/HelpButton
@onready var _credits_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/CreditsButton
@onready var _settings_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/SettingsButton
@onready var _view_label: Label = $VBoxRoot/MenuBar/MenuHBox/ViewLabel
@onready var _back_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/BackButton

var _pending_dispatch_body: Dictionary = {}
var _pending_mining_body: Dictionary = {}

## イベントウィンドウ（会話）が開いている間、時間経過を止める。orbit_map.gdの
## speed_multiplierは_process()内でdeltaに掛かるだけの値なので、0.0を渡せば
## Missions/Research/Habitation/Colonies等の日次処理も含めて完全に止まる
## （get_tree().paused方式と違い、UI自体の入力処理は止めずに済む）。
## -1.0は「現在ポーズ中ではない」を表す番兵値（速度0.0自体が正当な値であるため
## 「0以上なら記録済み」のような判定にはできない）。
var _speed_before_event_pause: float = -1.0

## 詳細パネルの裏更新（refresh()）の間隔（実時間・秒）。速度倍率に関わらず一定間隔にする。
## date_changed（シミュレーション上の1日経過）に直結させると、高速倍率時は1秒間に
## 何十回もパネルを作り直すことになり、中のボタン/リンクがクリックのたびに差し替わって
## 反応しなくなる（押した瞬間に古いノードが消えるため）。実時間ベースに切り離して解決する。
const DETAIL_REFRESH_INTERVAL := 0.3
var _detail_refresh_timer := 0.0

## ミッション進行中は待つだけの時間が発生するため、速度倍率を上げられることに
## 気付かないまま(x1で)ずっと待っている可能性がある。一度も速度を変えたことが
## 無ければ、進行中ミッションがある間だけ右上の速度セレクタを光らせて誘導する
## （1度でも変えれば以後のセッションでは出さない）。
var _speed_hint_dismissed := false
var _speed_glow_tween: Tween

## ユーザー指摘（2026-08-10）：上記の光らせるだけの誘導では気付かないプレイヤーが
## いるため、最初のミッション（tutorial_01の代謝株派遣、10日）の3日目（残り7日）に
## なってもまだ速度を変えていない場合、event_panel.gdのウィンドウで明示的に
## 一度だけ案内する。_speed_hint_dismissedと同じ「一度でも変えたら以後出さない」
## 判定を共有する。
var _speed_nudge_shown := false

## event_panel.gdのキューに未確認（未クローズ）のポップアップが溜まっている間、
## メニューの「イベント」ボタンに件数を表示して光らせる（_update_speed_hint()と同じ
## Tween方式）。「イベント一覧に未確認数を表示させて光らせる」という要望への対応。
const _EVENTS_BUTTON_LABEL := "イベント"
var _events_glow_tween: Tween

func _ready() -> void:
	## OSウィンドウはreload_current_scene()（New Game）をまたいで生き続けるため、
	## タイトルに既に付いていれば付け直さない（連打すると際限なく積み重なるのを防ぐ）。
	if OS.is_debug_build() and not get_window().title.ends_with("[%s]" % DEBUG_BUILD_TAG):
		get_window().title = "%s [%s]" % [get_window().title, DEBUG_BUILD_TAG]

	for link in [_tech_button, _survey_button, _economy_button, _events_button,
			_history_button, _save_button, _load_button, _credits_button,
			_settings_button, _back_button]:
		UiStyle.style_link(link)
	_setup_help_menu()

	## ユーザー指摘（2026-08-10）：HUDのSpeedOptionが右上（HBoxのSpacerで押し出された
	## 最右）に置かれているため、OSウィンドウの✕（閉じる）ボタンと近く、誤って
	## アプリを終了してしまうことがある。デフォルトの「閉じるボタン即終了」を止め、
	## 確認ダイアログを経由させる（_notification()のNOTIFICATION_WM_CLOSE_REQUEST参照）。
	get_tree().set_auto_accept_quit(false)
	_quit_confirm_dialog.confirmed.connect(get_tree().quit)

	orbit_map.body_selected.connect(_on_body_selected)
	orbit_map.date_changed.connect(_on_date_changed)
	orbit_map.view_changed.connect(_on_view_changed)
	# 起動直後は何も選択しない（orbit_map.gd show_system_view()参照）。detail_panelは
	# tscn側の初期文言「天体を選択してください」のまま出しておけばよいので、ここで
	# select_first()を呼んで強制選択させる必要はない。

	_seed_initial_colonies()
	_seed_initial_habitation()

	for i in range(SPEED_OPTIONS.size()):
		_speed_option.add_item("x%d" % int(SPEED_OPTIONS[i]), i)
	_speed_option.select(0)
	_speed_option.item_selected.connect(_on_speed_selected)

	Missions.missions_changed.connect(_update_speed_hint)
	_update_speed_hint()

	_tech_button.pressed.connect(overlay.show_tech_tree)
	_survey_button.pressed.connect(overlay.show_survey)
	_economy_button.pressed.connect(overlay.show_economy)
	_events_button.pressed.connect(overlay.show_events)
	_history_button.pressed.connect(overlay.show_history)
	_save_button.pressed.connect(overlay.show_save)
	_load_button.pressed.connect(overlay.show_load)
	_credits_button.pressed.connect(overlay.show_credits)
	_settings_button.pressed.connect(overlay.show_settings)
	## 衛星ビューで開いていた詳細パネルを引き継いで太陽系マップに戻ると、戻り先とは
	## 無関係な内容が残ったまま表示され続ける（ユーザー指摘、orbit_map.gd
	## _moon_view_parent_idのコメント参照）。ここで明示的に閉じる。
	_back_button.pressed.connect(func():
		detail_panel.visible = false
		orbit_map.show_system_view()
	)

	detail_panel.request_survey.connect(_on_request_survey)
	detail_panel.request_dispatch.connect(_on_request_dispatch)
	detail_panel.request_moon_view.connect(_on_request_moon_view)
	detail_panel.request_mining.connect(_on_request_mining)
	overlay.species_picked.connect(_on_species_picked)
	overlay.resource_picked.connect(_on_resource_picked)
	overlay.save_requested.connect(_on_save_requested)
	overlay.overwrite_requested.connect(_on_overwrite_requested)
	overlay.load_requested.connect(_on_load_requested)
	overlay.delete_save_requested.connect(_on_delete_save_requested)
	overlay.new_game_requested.connect(_on_new_game_requested)
	overlay.event_reopen_requested.connect(event_panel.show_event)
	event_panel.queue_changed.connect(_on_event_queue_changed)
	event_panel.event_shown.connect(func(): detail_panel.visible = false)

	Missions.mission_completed.connect(_on_mission_completed)
	# _on_mission_completed()末尾のEvents.check_progress()はミッション完了駆動のイベント用。
	# 進化種の発現・テラフォーミング完了（evolved_species.gd／Colonies.monthly_tick()）は
	# ミッションを経由せず毎月自動で起きるため、これが無いと条件を満たしても
	# イベントが永遠に「進行中」のまま止まる（例：venus_05「新種の発現を待つ」）。
	Colonies.colony_changed.connect(func(_body_id): Events.check_progress())
	# 技術開発（Research.tick_day()）・建設（Habitation.tick_day()）はどちらも日次で
	# 完了するが、どちらの完了シグナルもEvents.check_progress()に繋がっていなかった
	# ため、cruising_range等の技術のみで完了するイベントや、施設・ドームの完成で
	# 完了するイベント（moon_08・snow_08_europa_shipyard等）が、次にColonies.
	# colony_changed／Missions.mission_completedが発火するまで（実際にはColonies.
	# monthly_tick()が月替わりに一括発火するタイミングまで）完了通知されない不具合が
	# あった（ユーザー報告2026-08-11：「技術ツリーを開いたままだと、イベント終了
	# チェックが即座に走らない（月替わりまで待つ事になる）」）。
	Research.tech_developed.connect(func(_tech_id, _new_level): Events.check_progress())
	Habitation.zone_changed.connect(func(_body_id): Events.check_progress())

	# ステラリス風に総資源量をヘッダーへ常時表示する（収支一覧を開かなくても現状が分かるように）
	Economy.eu_changed.connect(_on_eu_changed)
	Economy.resources_changed.connect(_on_resources_changed)
	_on_eu_changed(Economy.total_eu)
	_on_resources_changed(Economy.total_metal, Economy.total_rare_metal)

	Federation.trust_changed.connect(_on_trust_changed)
	_on_trust_changed(Federation.trust, Federation.formed)

	# Eventsはオートロードなのでmain.gdより先に_ready()が走り、最初のevent_startedは
	# 接続前に発火済み。current_objective_text()で現在地を取り直して同期する
	Events.event_started.connect(func(_event): _update_objective_label())
	Events.chain_completed.connect(_update_objective_label)
	_update_objective_label()

## HELPメニュー（❓ HELP、MenuButton）の項目一覧。以前は「菌種」ボタンと「❓ HELP」
## ボタンが別々に並び、HELP側の「基本株の特性」ブロックが菌種一覧と丸ごと重複していた
## （ユーザー指摘2026-08-12：「ヘッダーメニューの菌種とHELPは重複があるのとごちゃごちゃ
## になりがち」）。菌種一覧をHELP側へ統合し、残りの内容も種類ごとに分けてプルダウン化した。
const _HELP_MENU_ITEMS := ["菌種図鑑", "表示アイコンの見方", "プレイのヒント", "建造物図鑑"]

func _setup_help_menu() -> void:
	UiStyle.style_menu_button(_help_button)
	var popup: PopupMenu = _help_button.get_popup()
	for i in range(_HELP_MENU_ITEMS.size()):
		popup.add_item(_HELP_MENU_ITEMS[i], i)
	popup.id_pressed.connect(_on_help_menu_selected)

func _on_help_menu_selected(id: int) -> void:
	match id:
		0: overlay.show_species()
		1: overlay.show_help_icons()
		2: overlay.show_help_tips()
		3: overlay.show_facilities()

## 金星・エウロパ・地球圏（起点）は最初から運用中という設定（bodies.gdのフレーバー文参照）。
## Colonies側は実行時状態のみでセーブされないため、起動のたびにここで復元する。
## （これらの天体はstatus=healthy/originのため詳細パネルの派遣ボタンは出ないが、
## 実際のColonies裏付けが無いとEU・金属・レアメタルが固定フレーバー値のまま一切
## 動かなくなってしまう——地球圏だけ長らくこれを忘れており、金属・レアメタルの
## フィールド自体が存在しないため常に0表示になっていた）。
## 地球圏（起点）はresearch.md「初期ロースター」の3種（光合成株・胞子株・運動株）で構成。
func _seed_initial_colonies() -> void:
	Colonies.start_colony("venus", ["armor"], ["耐久株"])
	Colonies.start_colony("europa", ["metabolism"], ["代謝株"])
	Colonies.start_colony("chronos", ["photo", "spore", "motor"], ["光合成株", "胞子株", "運動株"])
	## 金星の耐久株・エウロパの代謝株は、単独では適合率が20%を大きく割り込む
	## （耐久株@金星は重力軸が無効化されても8%前後、代謝株@エウロパは1%未満）。
	## Compat.growth_modifier()導入前は「増殖がほぼ止まるだけ」で済んでいたが、
	## 導入後は20%未満が個体数の実質的な減少（群崩壊）になるため、フレーバー文
	## （「安定稼働」「外殻強化…継続中」）に反して、プレイヤーが操作する前に
	## 静かに全滅する不具合が実プレイで発生した。両者ともComboの相方（胞子株・
	## 代謝株、あるいは胞子株・耐久株）が揃うまでは適応（entry.adaptations）が
	## 一切発現しないため、待っているだけでは救えない。
	## 「既に長期間運用されてきた」という設定に合わせ、開始時点で一部の適応を
	## 発現済み扱いにして初期適合率を底上げする（適応と同じ+50ボーナス、
	## evolved_species.gd ADAPTATIONS参照）――新規に定着させた場合の緊張感は
	## そのままに、初期配置の既定コロニーだけを底上げする。
	Colonies.get_colony("venus").species[0]["adaptations"] = ["high_temp", "acid"]
	Colonies.get_colony("europa").species[0]["adaptations"] = [
		"high_temp", "high_pressure", "low_gravity", "radiation"
	]

## 地球圏はhabitation.md「エリアに既に施設が建った状態でのスタート」を想定した設定
## （environment.md「テラスフィア」のgravity_adapted・terasphere_pollution_threshold設定と
## 同じ理由）。Research/Economyのコストを経由せず、Habitation.zonesへ直接初期状態を書き込む
## （_seed_initial_coloniesと同じ、初期フレーバーとしての直接注入パターン）。
func _seed_initial_habitation() -> void:
	var zone: Dictionary = Habitation.get_zone("chronos")
	zone.areas[0].facility = "habitat"
	zone.areas[1].facility = "habitat"
	zone.areas[2].facility = "farm"
	zone.areas[3].facility = "power_plant"
	zone.areas[4].facility = "stabilizer"
	zone.areas[5].facility = "purifier"
	## HABITAT_POPULATION_CAPACITYの引き上げ（100→300）に合わせて、地球圏が空き気味に
	## 見えないよう旧来と同じ「ほぼ満員」の比率（180/200=90%）ではなく、起点らしい
	## 余裕を持たせた75%（450/600）に据え置き調整（habitat数はそのまま2つ）。
	zone.population = 450.0
	zone.stability = 100.0

func _process(delta: float) -> void:
	_detail_refresh_timer += delta
	if _detail_refresh_timer >= DETAIL_REFRESH_INTERVAL:
		_detail_refresh_timer = 0.0
		detail_panel.refresh()

func _on_eu_changed(total: float) -> void:
	eu_label.text = "⚡ EU: %d" % int(total)

func _on_resources_changed(total_metal: float, total_rare_metal: float) -> void:
	metal_label.text = "⛏️ 金属: %d" % int(total_metal)
	rare_metal_label.text = "💎 レア: %d" % int(total_rare_metal)

## 惑星連盟発足前（events.gd federation_00_formed未達成）はまだ存在しない値なので
## 非表示のまま。design/habitation.md「惑星連盟と通信ネットワーク」参照。
func _on_trust_changed(trust: float, formed: bool) -> void:
	federation_label.visible = formed
	federation_label.text = "🤝 連盟信頼度: %d" % int(trust)

func _update_objective_label() -> void:
	var text: String = Events.current_objective_text()
	objective_label.visible = text != ""
	objective_label.text = "目標：%s" % text

## set_auto_accept_quit(false)（_ready()参照）により、OSウィンドウの✕やAlt+F4等の
## 終了リクエストはこれ経由になる（即終了せず、確認ダイアログを出す）。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit_confirm_dialog.popup_centered()

func _on_body_selected(body: Dictionary) -> void:
	# 天体を新しく選び直したときだけ、閉じていたパネルを再オープンする
	# （refresh()による日次の裏更新では閉じた状態を維持する）
	detail_panel.visible = true
	detail_panel.show_body(body)

func _on_date_changed(year: int, month: int, day: int) -> void:
	month_label.text = "%d年%d月%d日目" % [year, month, day]
	_check_speed_nudge()
	# 詳細パネルの再描画は_process()側で実時間ベースに間引いて行う（DETAIL_REFRESH_INTERVAL参照）。
	# ここではやらない（速度倍率に比例して呼ばれる頻度が跳ね上がってしまうため）。

func _on_view_changed(view_label: String, is_moon_view: bool) -> void:
	_view_label.text = view_label
	_back_button.visible = is_moon_view

func _on_request_moon_view(planet_id: String) -> void:
	# orbit_map.show_moon_view()はもう何も自動選択しないため、遷移前（惑星本体）の
	# 詳細パネルを開いたままにしておくと、衛星ビューに切り替わった後も内容が
	# 更新されないまま画面を塞ぎ続けてしまう。ここで明示的に閉じる。
	detail_panel.visible = false
	orbit_map.show_moon_view(planet_id)

func _on_speed_selected(index: int) -> void:
	orbit_map.set_speed_multiplier(SPEED_OPTIONS[index])
	if index > 0:
		_dismiss_speed_hint()

func _update_speed_hint() -> void:
	var should_show: bool = not _speed_hint_dismissed and not Missions.active.is_empty()
	if should_show == _speed_hint_label.visible:
		return
	_speed_hint_label.visible = should_show
	if should_show:
		_speed_glow_tween = create_tween().set_loops()
		_speed_glow_tween.tween_property(_speed_option, "modulate", Color(0.890, 0.635, 0.302, 1), 0.6)
		_speed_glow_tween.tween_property(_speed_option, "modulate", Color(1, 1, 1, 1), 0.6)
	else:
		if _speed_glow_tween:
			_speed_glow_tween.kill()
		_speed_option.modulate = Color(1, 1, 1, 1)

func _on_event_queue_changed(count: int) -> void:
	_events_button.text = "%s (%d)" % [_EVENTS_BUTTON_LABEL, count] if count > 0 else _EVENTS_BUTTON_LABEL
	if count > 0:
		if _events_glow_tween == null or not _events_glow_tween.is_valid():
			_events_glow_tween = create_tween().set_loops()
			_events_glow_tween.tween_property(_events_button, "modulate", Color(0.890, 0.635, 0.302, 1), 0.6)
			_events_glow_tween.tween_property(_events_button, "modulate", Color(1, 1, 1, 1), 0.6)
	else:
		if _events_glow_tween:
			_events_glow_tween.kill()
		_events_button.modulate = Color(1, 1, 1, 1)
	_update_event_pause(count > 0)

## count>0（キューに未確認イベントがある＝ウィンドウ表示中）になった瞬間に速度を退避して
## 0へ、count==0（全部読み終えて閉じた）に戻った瞬間に退避しておいた速度へ復元する。
## キュー内で複数件を連続して読み進める間（countが2→1等に変化する場合）は
## _speed_before_event_pauseが既に退避済み（-1.0でない）ため何もしない。
func _update_event_pause(should_pause: bool) -> void:
	if should_pause:
		if _speed_before_event_pause >= 0.0:
			return
		_speed_before_event_pause = orbit_map.speed_multiplier
		orbit_map.set_speed_multiplier(0.0)
		_speed_option.disabled = true
	else:
		if _speed_before_event_pause < 0.0:
			return
		orbit_map.set_speed_multiplier(_speed_before_event_pause)
		_speed_before_event_pause = -1.0
		_speed_option.disabled = false

func _dismiss_speed_hint() -> void:
	if _speed_hint_dismissed:
		return
	_speed_hint_dismissed = true
	_update_speed_hint()

## _on_date_changed()から毎日呼ばれる。tutorial_01の代謝株派遣（chronosへのdispatch、
## 10日）が3日経過（残り7日）してもまだ一度も速度を変えていなければ、
## event_panel.gdのウィンドウで一度だけ明示的に案内する。
func _check_speed_nudge() -> void:
	if _speed_nudge_shown or _speed_hint_dismissed:
		return
	for m in Missions.active:
		if m.kind == "dispatch" and m.target_id == "chronos" and "metabolism" in m.species_keys:
			if m.total_days - m.days_left >= 3:
				_speed_nudge_shown = true
				event_panel.show_speed_hint()
			return

func _on_request_survey(body: Dictionary) -> void:
	if Missions.start_survey(body):
		detail_panel.show_body(body)
	else:
		# detail_panel.gd側でEconomy.can_afford()を見て事前にボタンを無効化しているため
		# 通常はここに来ないが、念のため残す（EU/金属/レアいずれの不足かは問わない）。
		print("[main] 資源不足で調査船を送れませんでした: ", body.name)

func _on_request_dispatch(body: Dictionary) -> void:
	_pending_dispatch_body = body
	overlay.show_species_picker(body)

func _on_species_picked(keys: Array, labels: Array) -> void:
	if _pending_dispatch_body.is_empty():
		return
	if Missions.start_dispatch(_pending_dispatch_body, keys, labels):
		detail_panel.show_body(_pending_dispatch_body)
	else:
		print("[main] EU不足で菌を送れませんでした: ", _pending_dispatch_body.name)
	_pending_dispatch_body = {}

func _on_request_mining(body: Dictionary) -> void:
	_pending_mining_body = body
	overlay.show_resource_picker(body)

func _on_resource_picked(keys: Array) -> void:
	if _pending_mining_body.is_empty():
		return
	if Missions.start_mining(_pending_mining_body, keys):
		detail_panel.show_body(_pending_mining_body)
	else:
		print("[main] 資金不足で採掘船を送れませんでした: ", _pending_mining_body.name)
	_pending_mining_body = {}

## セーブに含める「選択中天体・詳細パネルの開閉」状態。ロード直後に復元する。
func _current_ui_state() -> Dictionary:
	return {
		"selected_id": orbit_map.get_selected_id(),
		"detail_panel_visible": detail_panel.visible,
	}

func _on_save_requested(display_name: String) -> void:
	SaveSystem.save_game(display_name, orbit_map.get_elapsed_days(), _current_ui_state())

func _on_overwrite_requested(filename: String) -> void:
	SaveSystem.overwrite_save(filename, orbit_map.get_elapsed_days(), _current_ui_state())

func _on_load_requested(filename: String) -> void:
	var result: Dictionary = SaveSystem.load_game(filename)
	if result.is_empty():
		print("[main] セーブデータの読み込みに失敗しました: ", filename)
		return
	orbit_map.set_elapsed_days(result.elapsed_days)
	_on_eu_changed(Economy.total_eu)
	_on_resources_changed(Economy.total_metal, Economy.total_rare_metal)
	_on_trust_changed(Federation.trust, Federation.formed)

	var selected_id: String = result.get("selected_id", "")
	if selected_id != "" and not Bodies.find_body(selected_id).is_empty():
		orbit_map.select_body_after_reload(selected_id)
	# 点・ラベル・選択状態を全て読み込んだデータに合わせて作り直す
	# （既存の点は同じ天体dictを参照しているため中身は既に更新済みだが、
	# 発見済み天体の増減や見た目の再計算にはビューの再構築が確実）
	orbit_map.show_system_view()
	# show_system_view()内の選択処理が_on_body_selected()経由で強制的にdetail_panelを
	# 開くため、保存時に閉じていたなら最後にもう一度閉じ直す
	detail_panel.visible = result.get("detail_panel_visible", true)
	_update_objective_label()
	event_panel.resync()

func _on_delete_save_requested(filename: String) -> void:
	SaveSystem.delete_save(filename)

## 各オートロードの可変状態を初期値へ戻してからシーンを再読み込みする。オートロードは
## シーン再読み込みをまたいで生き続けるため（scenes/main.tscnとは別のライフサイクル）、
## reload_current_scene()だけでは中身がリセットされない——先にreset()で空にしておく必要がある。
func _on_new_game_requested() -> void:
	Bodies.reset()
	Colonies.reset()
	Economy.reset()
	Research.reset()
	Missions.reset()
	Mining.reset()
	Transmutation.reset()
	SpaceExpansion.reset()
	ElementCasting.reset()
	Events.reset()
	Habitation.reset()
	Federation.reset()
	HistoryLog.reset()
	get_tree().reload_current_scene()

func _on_mission_completed(target_id: String, kind: String, species_keys: Array, resource_key: String = "", population_amount: float = 0.0) -> void:
	if kind == "survey":
		if Bodies.is_swarm(target_id):
			Bodies.discover_new_body(target_id)
		else:
			Bodies.mark_explored(target_id)
	elif kind == "dispatch":
		var labels: Array = []
		for key in species_keys:
			labels.append(Strains.find(key).get("label", key))
		var is_reinforcement: bool = Colonies.has_colony(target_id)
		Colonies.start_colony(target_id, species_keys, labels)
		if is_reinforcement:
			Bodies.mark_reinforced(target_id, "・".join(labels))
		else:
			Bodies.mark_colonized(target_id, "・".join(labels))
	elif kind == "migrate":
		# research.md「移民実施（ミッションフロー）」：到達→用途を「住」に変更→
		# habitation.md「管理区域」の効果が起動。population_amountは出発時点で
		# Habitation.migration_transfer_amount()が決めた実際の輸送量（Missions.
		# start_migration()参照）で、到着時にResearch.population_per_ship()を
		# 取り直すと供給元の20%キャップと食い違うため、シグナル経由の値をそのまま使う。
		Habitation.add_population(target_id, population_amount)
		Bodies.find_body(target_id)["purpose"] = "住"
	elif kind == "mine":
		# target_idは群自身（Bodies.is_swarm()）。発見した新規天体はdiscover_and_start()の
		# 戻り値だが、main.gd側では特に使わない（一覧はBodies側のdiscovered配列を都度
		# 参照するdetail_panel.gd _discovered_items_for()が自動的に拾う）。
		Mining.discover_and_start(target_id, resource_key)

	orbit_map.refresh_dot(target_id)
	if detail_panel.is_relevant(target_id):
		detail_panel.refresh()

	Events.check_progress()
