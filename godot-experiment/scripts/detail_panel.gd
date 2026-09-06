extends PanelContainer

## design/ui.md 天体詳細パネル相当（簡略版）。
## 群（小惑星帯・トロヤ群）は常に「調査船を送る（新規発見）」を出し、
## 発見済みの個別天体を一覧表示する。衛星を持つ惑星は「衛星ビューを見る」ボタンで
## メインUIのビュー自体を切り替える（天体クリックへの重ね掛けはしない）。

signal request_survey(body: Dictionary)
signal request_dispatch(body: Dictionary)
signal request_moon_view(planet_id: String)
signal request_mining(body: Dictionary)

@onready var portrait: TextureRect = $Margin/RootVBox/Header/Portrait
@onready var title_label: Label = $Margin/RootVBox/Header/Title
@onready var close_button: Button = $Margin/RootVBox/Header/CloseButton
@onready var swarm_back_link: LinkButton = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/SwarmBackLink
@onready var status_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/Status
@onready var eu_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/ResourceRow/EU
@onready var metal_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/ResourceRow/Metal
@onready var rare_metal_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/ResourceRow/RareMetal
@onready var info_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/Info
@onready var env_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/EnvSection
@onready var mining_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/MiningSection
@onready var terraform_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/TerraformSection
@onready var habitation_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/HabitationSection
@onready var area_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/AreaSection
@onready var action_button: LinkButton = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/Action
@onready var moon_view_group: HBoxContainer = $Margin/RootVBox/Header/MoonViewGroup
@onready var moon_view_icon: Control = $Margin/RootVBox/Header/MoonViewGroup/MoonViewIcon
@onready var moon_view_link: LinkButton = $Margin/RootVBox/Header/MoonViewGroup/MoonViewLink
@onready var right_scroll: ScrollContainer = $Margin/RootVBox/Columns/RightScroll
@onready var discovered_list: VBoxContainer = $Margin/RootVBox/Columns/RightScroll/DiscoveredList
@onready var area_popup: PopupPanel = $AreaPopup
@onready var area_popup_title: Label = $AreaPopup/Margin/VBox/Header/Title
@onready var area_popup_close: Button = $AreaPopup/Margin/VBox/Header/CloseButton
@onready var area_popup_status: Label = $AreaPopup/Margin/VBox/Status
@onready var area_popup_action_slot: VBoxContainer = $AreaPopup/Margin/VBox/ActionSlot

func _ready() -> void:
	UiStyle.style_link(action_button)
	UiStyle.style_link(moon_view_link)
	close_button.pressed.connect(func(): visible = false)
	area_popup.wrap_controls = true
	area_popup_close.pressed.connect(area_popup.hide)
	UiStyle.style_link(swarm_back_link)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	moon_view_icon.set_glyph(UI_ICON_FONT, ORBIT_ICON, UiStyle.LINK_COLOR, 16.0)

## 天体1つ分の「肖像」画像。icons/README.md「天体ポートレート」参照（自作SVG、外部ライセンス無し）。
## 未調査（body.explored == false）は見た目が分からないので出さない。群（小惑星帯・トロヤ群）は
## 単一の球体ではなく天体の集まりのため対象外。
const PLANET_PORTRAIT := {
	"terran": preload("res://icons/planet_terran.svg"),
	"rocky": preload("res://icons/planet_rocky.svg"),
	"ringed": preload("res://icons/planet_ringed.svg"),
}
const PORTRAIT_ARCHETYPE_BY_ID := {
	"chronos": "terran",
	"jupiter": "ringed", "saturn": "ringed", "uranus": "ringed", "neptune": "ringed",
}

func _update_portrait(body: Dictionary) -> void:
	if not body.get("explored", false) or Bodies.is_swarm(body.id):
		portrait.visible = false
		return
	var archetype: String = PORTRAIT_ARCHETYPE_BY_ID.get(body.id, "rocky")
	portrait.texture = PLANET_PORTRAIT[archetype]
	portrait.visible = true

const STATUS_TEXT := {
	"healthy": "定常稼働",
	"warning": "警告",
	"origin": "起点・安定",
	"speculative": "投機的",
	"uncolonized": "未到達",
	"info": "情報",
}

var _current_body: Dictionary = {}

func show_body(body: Dictionary) -> void:
	_current_body = body
	_update_portrait(body)
	title_label.text = body.name
	status_label.text = STATUS_TEXT.get(body.status, "情報")
	status_label.add_theme_color_override("font_color", Bodies.STATUS_COLOR.get(body.status, Color.WHITE))
	if body.eu == null:
		eu_label.text = "⚡ EU: —"
	else:
		var sign_str := "+" if body.eu >= 0 else ""
		eu_label.text = "⚡ EU: %s%d/月" % [sign_str, body.eu]
	_update_resources_labels(body)
	info_label.text = _objective_hint(body) + body.info

	_update_env_section(body)
	_update_mining_section(body)
	_update_transmutation_section(body)
	_update_space_expansion_section(body)
	_update_terraform_section(body)
	_update_habitation_section(body)
	_update_area_section(body)
	_update_action_button(body)
	_update_swarm_back_link(body)
	_render_list(_discovered_items_for(body), "発見済み天体（%d件）")
	_update_moon_view_button(body)
	_update_event_glow(body)

## 群自身を見ていても、群の発見済み天体（一覧の1件）を見ていても、常に同じ一覧を
## 表示する。一覧の「見る」から個別天体に切り替えても一覧自体を手放さないための鍵。
## 採掘発見天体（kind=="mining"）はここで除外する──入植も建設もできない一時的な
## 天体で、稼働状況は群自身の「資源採掘」欄に既に表示されているため、個別に「見る」で
## 開けるようにする意味が無い（枯渇後は埋蔵量表示も消え、事実上跡形なく消える）。
func _discovered_items_for(body: Dictionary) -> Array:
	var list: Array = []
	if Bodies.is_swarm(body.id):
		list = body.get("discovered", [])
	else:
		var host_id: String = body.get("host_id", "")
		if host_id != "" and Bodies.is_swarm(host_id):
			list = Bodies.find_body(host_id).get("discovered", [])
	return list.filter(func(item): return item.get("kind", "") != "mining")

## 発見済み天体（群の子）を見ている間だけ、元の群自身に戻れるリンクを出す。
func _update_swarm_back_link(body: Dictionary) -> void:
	var host_id: String = body.get("host_id", "")
	if Bodies.is_swarm(body.id) or host_id == "" or not Bodies.is_swarm(host_id):
		swarm_back_link.visible = false
		return
	var swarm: Dictionary = Bodies.find_body(host_id)
	swarm_back_link.visible = true
	swarm_back_link.text = "← %sに戻る" % swarm.name
	for connection in swarm_back_link.pressed.get_connections():
		swarm_back_link.pressed.disconnect(connection.callable)
	swarm_back_link.pressed.connect(func(): show_body(swarm))

## action_button（調査船・菌の派遣）用。find_active()は種類を問わず1件返すため、
## 移民船（migrate、_update_habitation_section側が別枠で自前管理）が同じ天体に進行中でも
## ここでは無視する――菌の派遣と人間の移民は独立した輸送で、どちらかが移動中でも
## もう片方は送れる（ここで拾ってしまうと「菌の輸送移動中」と誤表示した上、実際には
## 移民船が動いているだけの状態で菌の派遣ボタンまで押せなくなっていた）。
func _active_mission_for(id: String):
	for m in Missions.active:
		if m.target_id == id and m.kind != "migrate":
			return m
	return null

## 金属・レアメタルはEUとは独立した資源（Colonies.monthly_tick()がbody.metal/rare_metalに書き込む）。
## ヘッダー（main.tscn HUD）と同じアイコン付き・区切り無しの1行表示に揃える
## （以前はEUと資源で別行・別見出し「EU収支：」「資源：」に分かれていたが、天体1つの
## 収支としては分ける意味が薄く、見た目もヘッダーと揃っていなかった）。
func _update_resources_labels(body: Dictionary) -> void:
	var has_resources: bool = body.has("metal") or body.has("rare_metal")
	metal_label.visible = has_resources
	rare_metal_label.visible = has_resources
	if not has_resources:
		return
	metal_label.text = "⛏️ 金属: +%d/月" % int(body.get("metal", 0))
	rare_metal_label.text = "💎 レア: +%d/月" % int(body.get("rare_metal", 0))

## events.gd「進行中」イベントのtarget_idが今見ている天体と一致する場合、何をすべきかを
## info_label冒頭に差し込む（発見済み天体はhost_id経由でtarget_id="earth_trojans"等の
## 群を指す）。イベントの指示は開始時のポップアップ（event_panel.gd）でしか出ないため、
## 一度閉じた後に天体詳細だけを見ても再確認できるようにする。
func _objective_hint(body: Dictionary) -> String:
	var active: Dictionary = Events.get_active_event()
	if active.is_empty():
		return ""
	var target_id: String = active.get("target_id", "")
	if target_id == "":
		return ""
	if body.id != target_id and body.get("host_id", "") != target_id:
		return ""
	return "🎯 現在の目標：%s\n%s\n\n" % [active.title, active.body]

## ボタン文言用のコスト表記。EUは常に表示、金属・レアはコストが0より大きい時だけ
## 追記する（「無」のコストまで毎回「⛏️0」と出すと調査船・派遣のような軽量ミッションの
## 文言が冗長になるため）。overlay_panel.gd/main.gdの資源表示と同じ絵文字（⛏️金属・💎レア）を再利用。
func _cost_text(eu: float, metal: float = 0.0, rare: float = 0.0) -> String:
	## ⚡はmain.gd/detail_panel.gdの他のEU表示（eu_label）と同じ絵文字。ここだけ「EU」の
	## 文字のみだと、⛏️金属・💎レアと並んだ時にEUだけアイコンが無いように見えていた。
	var text := "⚡%d EU" % int(eu)
	if metal > 0.0:
		text += "・⛏️%d" % int(metal)
	if rare > 0.0:
		text += "・💎%d" % int(rare)
	return text

## 「イベントで触るメニュー（操作ボタン）・選ぶ菌を光らせておきたい」という要望への
## 対応。main.gd _on_event_queue_changed()と同じ金色⇄白のTween方式。
var _action_glow_tween: Tween = null
var _migrate_glow_tween: Tween = null
var _mining_glow_tween: Tween = null

func _apply_glow(node: Control, active: bool, current_tween: Tween) -> Tween:
	if active:
		if current_tween != null and current_tween.is_valid():
			return current_tween
		var tween := create_tween().set_loops()
		tween.tween_property(node, "modulate", Color(0.890, 0.635, 0.302, 1), 0.6)
		tween.tween_property(node, "modulate", Color(1, 1, 1, 1), 0.6)
		return tween
	if current_tween != null:
		current_tween.kill()
	node.modulate = Color(1, 1, 1, 1)
	return null

## この天体を対象にした「進行中」イベント（Events.reachable_hint_actions()、
## _active_idかどうかは問わない）がevents.gd側でhint_actionを明示している場合だけ、
## 対応する操作ボタンを光らせる。get_active_event()（単一の「現在の目標」）だけを
## 見ると、tutorial_03（菌を送る）とtutorial_04（採掘）のように同じrequiresを共有する
## 並行分岐のうち、_active_idに選ばれなかった側（背景に回したmine等）のヒントを
## 見逃してしまう。body.idが対象と一致するだけで判定すると、同じ天体でも本当に必要な
## 操作が別（研究・エリア建設等）の場合に誤って光ってしまうため、hint_actionという形で
## events.gd側に意図を持たせている（events.gdファイル冒頭のCHAIN・PITFALLS.md参照）。
func _update_event_glow(body: Dictionary) -> void:
	var hint_actions: Array = Events.reachable_hint_actions(body.id)

	var action_active: bool = ("dispatch" in hint_actions or "survey" in hint_actions) and action_button.visible
	_action_glow_tween = _apply_glow(action_button, action_active, _action_glow_tween)

	if _migrate_button != null:
		var migrate_active: bool = "migrate" in hint_actions and _migrate_button.visible
		_migrate_glow_tween = _apply_glow(_migrate_button, migrate_active, _migrate_glow_tween)

	if _mining_button != null:
		var mining_active: bool = "mine" in hint_actions and _mining_button.visible
		_mining_glow_tween = _apply_glow(_mining_button, mining_active, _mining_glow_tween)

## _update_action_button()の4つの分岐で共通の「航続距離外ならボタン文言に追記して
## 無効化する」パターン。in_range==falseのときだけ書き換え、その判定結果をそのまま
## 返す（呼び出し側がelifで資源不足チェック等に繋げられるように）。
func _gate_action_button_range(button: LinkButton, in_range: bool) -> bool:
	if not in_range:
		button.text += "（航続距離外）"
		button.disabled = true
	return in_range

func _update_action_button(body: Dictionary) -> void:
	var mission = _active_mission_for(body.id)
	if mission != null:
		var kind_label: String = "調査船" if mission.kind == "survey" else "菌の輸送"
		action_button.text = "%s移動中（残り%d日）" % [kind_label, mission.days_left]
		action_button.disabled = true
		action_button.visible = true
		return

	action_button.disabled = false
	var survey_cost: String = _cost_text(Missions.SURVEY_COST, Missions.SURVEY_METAL_COST, Missions.SURVEY_RARE_COST)
	var dispatch_cost: String = _cost_text(Missions.DISPATCH_COST, Missions.DISPATCH_METAL_COST, Missions.DISPATCH_RARE_COST)
	## 派遣（菌を送る／増援を送る）はここでは押すと菌選択画面（overlay_panel.gdの
	## SpinBox）を開くだけで、その場ではまだ資源を消費しない（実際の残高判定・不足時の
	## 無効化はそちら側で行う）。一方、調査船は押した瞬間にMissions.start_survey()が
	## 即座に資源を消費するため、ここで先にEconomy.can_afford()を見て無効化しないと
	## 「押してもカウントダウンが始まらず資源も減らない」無言の失敗になる
	## （overlay_panel.gd _update_dispatch_confirm()と同じ理由）。
	var can_afford_survey: bool = Economy.can_afford(Missions.SURVEY_COST, Missions.SURVEY_METAL_COST, Missions.SURVEY_RARE_COST)
	## design/gameloop.md「航続距離」。Missions.start_survey()も同じ判定で拒否するため、
	## ここで先に弾かないと資源不足と同じ「押しても無言で何も起きない」状態になる。
	var in_range: bool = Missions.in_cruising_range(body)
	if Bodies.is_swarm(body.id):
		## トロヤ群等は調査のたびに新規発見するため、調査ボタンの位置がちょうど押しやすく
		## 「発見済みだがまだ菌を送っていない天体」を放置したまま次々調査してしまいがち
		## （実プレイで指摘）。未定着の発見天体が残っている間は調査を止め、どの天体に
		## 送ればよいか明示する。一覧側は🔍バッジ（_update_discovered_row参照）で
		## 同じ状態を示す。
		var uncolonized: Dictionary = {}
		for d in body.get("discovered", []):
			if _discovered_row_kind(d) == "dispatch":
				uncolonized = d
				break
		if not uncolonized.is_empty():
			action_button.text = "先に%sへ菌を送ってください（未定着の発見天体があります）" % uncolonized.name
			action_button.disabled = true
			action_button.visible = true
			_bind_action(request_survey)
			return
		action_button.text = "発｜調査船を送る・新規発見（%s・%d日）" % [
			survey_cost, Missions.calc_travel_days(body)
		]
		if _gate_action_button_range(action_button, in_range) and not can_afford_survey:
			action_button.text += "（資源不足）"
			action_button.disabled = true
		action_button.visible = true
		_bind_action(request_survey)
		return

	# has_moons=trueの惑星本体（木星等）も、大気圏内の浮遊菌糸拠点として派遣対象にできる
	# （固体面が無いだけで、衛星ビューでの個別開拓と並行して運用可能。衛星ビューへの導線は
	# _update_moon_view_button()が別途出す）。
	if not body.get("explored", true):
		action_button.text = "調査船を送る（%s・%d日）" % [
			survey_cost, Missions.calc_travel_days(body)
		]
		if _gate_action_button_range(action_button, in_range) and not can_afford_survey:
			action_button.text += "（資源不足）"
			action_button.disabled = true
		action_button.visible = true
		_bind_action(request_survey)
	elif not Bodies.COLONIZED_STATUSES.has(body.status):
		action_button.text = "菌を送る（1株あたり%s・%d日）" % [
			dispatch_cost, Missions.calc_travel_days(body)
		]
		## has_moons=trueの天体（木星等）はexplored=trueが初期値のため、上のsurvey分岐
		## （in_range判定込み）を素通りしてここへ直接来る。ここでも航続距離チェックが
		## 抜けていたため、航続距離開発中でも木星へ菌を送れてしまっていた（ユーザー報告
		## 2026-08-11）。Missions.start_dispatch()自体はin_cruising_range()で弾くため
		## 実際に届くことは無いが、ボタンが有効なまま押せてしまうのは「押しても無言で
		## 何も起きない」既知の悪いパターン（このファイル・overlay_panel.gdの他所と同じ
		## 理由）だったため、ここでも事前に弾く。
		_gate_action_button_range(action_button, in_range)
		action_button.visible = true
		_bind_action(request_dispatch)
	else:
		# 定着済みでも、別株の追加や既存株の増強のために引き続き派遣できる
		action_button.text = "増援を送る（1株あたり%s・%d日）" % [
			dispatch_cost, Missions.calc_travel_days(body)
		]
		_gate_action_button_range(action_button, in_range)
		action_button.visible = true
		_bind_action(request_dispatch)

const AXIS_ORDER := ["temp", "pressure", "gravity", "radiation", "acid"]

## エリア施設グリッドはMaterial Symbols（Google、Apache 2.0、"Filled"スタイル）のアイコンを
## 使用中（FACILITY_ICON参照）。game-icons.netの線画は太らせられず読みにくかったため
## 差し替えた。経緯はicons/README.md参照。環境軸は「軸名：値（説明）」の文章の代わりに
## 「軸名／数値／ゲージ」の枠付きカードを並べ、完全文はツールチップに回すことで
## 圧縮表示する（_make_axis_card参照）。
##
## design/species.md系の「影響値」は0＝地球基準（穏やか）〜100＝極端という単一方向の
## 深刻度スケール（hot/cold等の向きはthermal_leaning等で別途持つ）。「穏やか」「中性」の
## ような言葉の程度表現より、HTMLのmeterタグに近い緑→黄→赤のグラデーションバー＋針で
## 連続的な位置を見せた方が伝わる、という実機レビューでの提案を反映した
## （_make_gauge参照）。
const GAUGE_WIDTH := 40
const GAUGE_HEIGHT := 6
const GAUGE_BANDS := 16
const GAUGE_GOOD := Color(0.243, 0.694, 0.372)  # 緑：地球基準に近い（影響値0側）
const GAUGE_WARN := Color(0.890, 0.749, 0.302)  # 黄：中間
const GAUGE_BAD := Color(0.831, 0.294, 0.271)   # 赤：極端（影響値100側）

## 温度・気圧・重力は「高すぎる／低すぎる」の両方向に極端がありうる軸のため、中央＝地球基準
## （緑）・両端＝極端（赤）の双方向ゲージにする（実機レビューでの提案を反映）。放射線・酸性は
## 「多いほど悪化」の一方向のみ（値の下限に別の悪化要因が無い設計）のため対象外
## （左＝緑・右＝赤のまま、_draw_gauge参照）。
const AXIS_BIDIRECTIONAL := ["temp", "pressure", "gravity"]

## 双方向ゲージの針をどちら側に振るか。1＝右（高い/暑い側）、-1＝左（低い/寒い側）。
func _axis_gauge_direction(axis: String, atmosphere_type: String, thermal_leaning: String) -> int:
	match axis:
		"temp":
			return 1 if thermal_leaning == "hot" else -1
		"pressure":
			return 1 if atmosphere_type in ["thick_toxic", "sulfuric"] else -1
		_:  # gravity：bodies.gdの現行実装は低重力方向のみ（高重力は未定義、Bodies.axis_label参照）
			return -1

## design/species.md「適合率が生産・増殖に与える影響」の表を、コロニーテーブルの列に収まる
## 短い表記にしたもの。
func _production_tier_text(compat: float) -> String:
	if compat >= 0.8: return "通常"
	if compat >= 0.5: return "-30%"
	if compat >= 0.2: return "-70%"
	return "壊滅"

## 調査済み天体のみ、環境変数（5軸）と適合率を表示する（design/species.md「適合率の算出式」）。
func _update_env_section(body: Dictionary) -> void:
	_clear_container(env_section)
	if not body.has("axes"):
		env_section.visible = false
		return

	env_section.visible = true
	var header := Label.new()
	header.text = "環境"
	header.add_theme_font_size_override("font_size", 13)
	env_section.add_child(header)

	var axes: Dictionary = body.axes
	var axis_row := HBoxContainer.new()
	axis_row.add_theme_constant_override("separation", 6)
	var has_axis_row := false
	for axis in AXIS_ORDER:
		if not axes.has(axis):
			continue
		has_axis_row = true
		axis_row.add_child(_make_axis_card(axis, int(axes[axis]), body.get("atmosphere_type", ""), body.get("thermal_leaning", "")))
	if has_axis_row:
		env_section.add_child(axis_row)

	# 複数株が同居しうるため、天体単位の単一適合率ではなく株ごとの内訳をテーブルで表示する
	# （文章の繰り返しをやめて列を揃えることで、パネル幅を圧迫しないようにする）
	var species_status: Array = body.get("species_status", [])
	if not species_status.is_empty():
		var colony_header := Label.new()
		colony_header.text = "コロニー内訳"
		colony_header.add_theme_font_size_override("font_size", 13)
		env_section.add_child(colony_header)
		env_section.add_child(_build_colony_table(species_status))

## 資源調査採掘船（TODO.md「早期経済バランスの改善案」・Mining/mining.gd）。群
## （トロヤ群・小惑星帯本体、Bodies.is_swarm()）にのみ表示する──通常の調査船と同じく
## 「群から新しい個別小天体を発見する」操作なので、既に発見済みの個別天体ではなく
## 群自身の詳細に置く（個別天体側は_update_discovered_row()の一覧表示に稼働状況の
## 補足だけ添える）。ボタンは初回だけ生成し以降は中身の更新のみに留める
## （定期refresh()によるクリック取りこぼしを防ぐ、_update_moon_view_button()のコメント参照）。
## 状況一覧（_mining_status_list）はボタンを持たないラベルのみのため、都度作り直して良い。
var _mining_header: Label = null
var _mining_status_list: VBoxContainer = null
var _mining_button: LinkButton = null

## _mining_sectionと同じ「初回だけノード生成、以降は中身の更新のみ」パターン。専用の
## シーンノードは持たせず、mining_sectionの親（LeftColumn）へ動的に子として挿し込む
## （_open_area_popup()のHBoxContainer.new()等と同じ、このコードベースの既存作法）。
var _transmutation_section: VBoxContainer = null
var _transmutation_status_label: Label = null
var _transmutation_spinbox: SpinBox = null
var _transmutation_apply_button: LinkButton = null

## design/ui.md「1.5 宙域コロニーパネル」の暫定的な入り口。本来は太陽依存型は天体に
## 紐付かないためL4/L5ノード＋専用の軽量パネルに置く設計だが、そちらはorbit_map.gdの
## 描画コード（トロヤ群パターンの流用）とゴッドビュー側のクリック導線を要する別途の
## 作業になるため、まずこのセクションで機能そのものを動かせる状態にする。地球圏
## （chronos、単一恒星系ゲームの起点）でのみ表示し、天体依存型・太陽依存型どちらも
## ここから展開開始・面積生成・元素鋳造の鋳型建造まで一通り操作できる。
var _expansion_section: VBoxContainer = null
var _expansion_status_label: Label = null
var _expansion_body_button: LinkButton = null
var _expansion_free_button: LinkButton = null
var _expansion_generate_button: LinkButton = null
var _expansion_mold_list: VBoxContainer = null

func _update_mining_section(body: Dictionary) -> void:
	var eligible: bool = Bodies.is_swarm(body.id)
	mining_section.visible = eligible
	if not eligible:
		return

	if _mining_header == null:
		_mining_header = Label.new()
		_mining_header.text = "資源採掘"
		_mining_header.add_theme_font_size_override("font_size", 13)
		mining_section.add_child(_mining_header)
		_mining_status_list = VBoxContainer.new()
		mining_section.add_child(_mining_status_list)
		_mining_button = UiStyle.make_link("")
		mining_section.add_child(_mining_button)

	for child in _mining_status_list.get_children():
		_mining_status_list.remove_child(child)
		child.queue_free()
	var any_active := false
	for d in body.get("discovered", []):
		var status: Dictionary = Mining.status_for(d.id)
		for resource_key in status:
			any_active = true
			var op: Dictionary = status[resource_key]
			var label := Label.new()
			label.autowrap_mode = TextServer.AUTOWRAP_WORD
			label.text = "%s：%s 採掘中 残り%d/%d（月%d）" % [
				d.name, Mining.RESOURCE_LABELS[resource_key],
				roundi(float(op.remaining)), roundi(float(op.total)), roundi(float(op.monthly_rate)),
			]
			_mining_status_list.add_child(label)
	if not any_active:
		var label := Label.new()
		label.text = "稼働中の採掘はありません。"
		_mining_status_list.add_child(label)

	var mining_mission = Missions.find_active_by_kind(body.id, "mine")
	if mining_mission != null:
		_mining_button.text = "採掘船移動中（残り%d日）" % mining_mission.days_left
		_mining_button.disabled = true
	else:
		_mining_button.text = "資源調査採掘船を送る・新規探索（%s）" % _cost_text(
			Missions.SURVEY_COST, Missions.SURVEY_METAL_COST, Missions.SURVEY_RARE_COST
		)
		## _update_action_button()のin_range判定（航続距離外は無効化）と同じチェックを
		## こちらにも入れる。以前はここに無く、Missions.start_mining()側にも同じ判定が
		## 抜けていたため、航続距離外の群にも採掘船を送れてしまっていた（ユーザー報告）。
		if not Missions.in_cruising_range(body):
			_mining_button.text += "（航続距離外）"
			_mining_button.disabled = true
		elif not Economy.can_afford(
			Missions.SURVEY_COST, Missions.SURVEY_METAL_COST, Missions.SURVEY_RARE_COST
		):
			_mining_button.disabled = true
		else:
			_mining_button.disabled = false
	for connection in _mining_button.pressed.get_connections():
		_mining_button.pressed.disconnect(connection.callable)
	_mining_button.pressed.connect(func(): request_mining.emit(body))

## design/research.md「核変換プローブブランチ」変換フロー：「メイン画面で当該天体のEU
## 月次収入から変換量を指定」をSpinBox＋適用ボタンで実装する（overlay_panel.gd派遣画面と
## 同じSpinBoxによる数量指定の作法）。Transmutation.can_convert_at()（核変換宿主種の定着＋
## 核変換プローブ（民生グレード）研究済み）を満たさない天体では非表示にする。
func _update_transmutation_section(body: Dictionary) -> void:
	var eligible: bool = Transmutation.can_convert_at(body.id)
	if _transmutation_section == null:
		_transmutation_section = VBoxContainer.new()
		var left_column: Node = mining_section.get_parent()
		left_column.add_child(_transmutation_section)
		left_column.move_child(_transmutation_section, mining_section.get_index() + 1)

		var header := Label.new()
		header.text = "核変換（EU→金属変換）"
		header.add_theme_font_size_override("font_size", 13)
		_transmutation_section.add_child(header)

		_transmutation_status_label = Label.new()
		_transmutation_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		_transmutation_section.add_child(_transmutation_status_label)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_transmutation_spinbox = SpinBox.new()
		_transmutation_spinbox.min_value = 0
		_transmutation_spinbox.step = 10
		_transmutation_spinbox.custom_minimum_size = Vector2(90, 0)
		row.add_child(_transmutation_spinbox)
		_transmutation_apply_button = UiStyle.make_link("変換量を設定")
		row.add_child(_transmutation_apply_button)
		_transmutation_section.add_child(row)

	_transmutation_section.visible = eligible
	if not eligible:
		return

	# 月をまたぐと当月のEU収入は変わりうるため、SpinBoxの上限は「現在のEU収入」と
	# 「既に指定済みの額」の大きい方にする——既存の指定額がたまたま今月の上限を
	# 超えていても表示上0に切り詰めない（実際の変換量はTransmutation.monthly_tick()側で
	# min(指定額, 当月のEU収入)にクランプされるため、ここは表示上の操作可能域の話）。
	var current_eu: float = float(body.eu) if body.eu != null else 0.0
	var current_rate: float = Transmutation.rate_for(body.id)
	_transmutation_spinbox.max_value = max(current_eu, current_rate)
	_transmutation_spinbox.value = current_rate

	var loss_pct: int = roundi(Research.transmute_loss_rate() * 100.0)
	var last: Dictionary = Transmutation.last_result_for(body.id)
	if last.is_empty():
		_transmutation_status_label.text = "変換ロス率%d%%。今月の変換実績はまだありません。" % loss_pct
	else:
		_transmutation_status_label.text = "変換ロス率%d%%。先月：EU%d分→金属%d・レアメタル%d" % [
			loss_pct, roundi(last.converted_eu), roundi(last.metal), roundi(last.rare_metal),
		]

	for connection in _transmutation_apply_button.pressed.get_connections():
		_transmutation_apply_button.pressed.disconnect(connection.callable)
	_transmutation_apply_button.pressed.connect(func():
		Transmutation.set_conversion_rate(body.id, _transmutation_spinbox.value)
		refresh()
	)

## _expansion_section系ノードの説明はvar宣言側のコメント参照。chronos限定で表示する
## （design/ui.md「1.5」の本来の置き場所であるL4/L5ノード実装までの暫定入り口）。
func _update_space_expansion_section(body: Dictionary) -> void:
	var eligible: bool = body.id == "chronos"
	if _expansion_section == null:
		_expansion_section = VBoxContainer.new()
		var left_column: Node = mining_section.get_parent()
		left_column.add_child(_expansion_section)
		left_column.move_child(_expansion_section, _transmutation_section.get_index() + 1)

		var header := Label.new()
		header.text = "宙域展開（コズミックマイス空間展開）"
		header.add_theme_font_size_override("font_size", 13)
		_expansion_section.add_child(header)

		_expansion_status_label = Label.new()
		_expansion_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		_expansion_section.add_child(_expansion_status_label)

		var deploy_row := HBoxContainer.new()
		deploy_row.add_theme_constant_override("separation", 6)
		_expansion_body_button = UiStyle.make_link("天体依存型で展開開始")
		_expansion_free_button = UiStyle.make_link("太陽依存型で展開開始")
		deploy_row.add_child(_expansion_body_button)
		deploy_row.add_child(_expansion_free_button)
		_expansion_section.add_child(deploy_row)

		_expansion_generate_button = UiStyle.make_link("面積を10広げる")
		_expansion_section.add_child(_expansion_generate_button)

		_expansion_mold_list = VBoxContainer.new()
		_expansion_section.add_child(_expansion_mold_list)

	_expansion_section.visible = eligible
	if not eligible:
		return

	var deployed: bool = SpaceExpansion.is_deployed()
	_expansion_body_button.visible = not deployed
	_expansion_free_button.visible = not deployed
	_expansion_generate_button.visible = deployed

	if not deployed:
		# can_start_body_type()/can_start_free_type()はどちらも「研究済み」と「（天体依存型
		# のみ）④フェーズ運用実績のある天体が1つ以上」のAND条件。以前はここで後者しか
		# 文言に出しておらず、研究が済んでいなくても「満たしている」と表示されてしまう
		# 不具合があった（ユーザー指摘）。ボタンの無効化理由が一目で分かるよう、型ごとに
		# 両方の条件を個別に出す。
		var body_tech_ok: bool = Research.space_expansion_body_unlocked()
		var body_state_ok: bool = not Colonies.colonies.is_empty()
		var free_tech_ok: bool = Research.space_expansion_free_unlocked()
		_expansion_status_label.text = (
			"未展開。\n天体依存型：%s／④フェーズ運用実績のある天体%s\n太陽依存型：%s"
		) % [
			"研究済み" if body_tech_ok else "未研究（技術ツリーで解放してください）",
			"あり" if body_state_ok else "なし",
			"研究済み" if free_tech_ok else "未研究（技術ツリーで解放してください）",
		]
		_expansion_body_button.disabled = not SpaceExpansion.can_start_body_type()
		_expansion_free_button.disabled = not SpaceExpansion.can_start_free_type()

		for connection in _expansion_body_button.pressed.get_connections():
			_expansion_body_button.pressed.disconnect(connection.callable)
		_expansion_body_button.pressed.connect(func():
			SpaceExpansion.start_deployment("body", body.id)
			refresh()
		)
		for connection in _expansion_free_button.pressed.get_connections():
			_expansion_free_button.pressed.disconnect(connection.callable)
		_expansion_free_button.pressed.connect(func():
			SpaceExpansion.start_deployment("free")
			refresh()
		)
	else:
		var kind_label: String = "天体依存型" if SpaceExpansion.kind == "body" else "太陽依存型"
		_expansion_status_label.text = "%s／面積 %.0f / %.0f（維持費 %d EU/月）" % [
			kind_label, SpaceExpansion.generated_area, SpaceExpansion.area_cap(), roundi(SpaceExpansion.maintenance_cost()),
		]
		var gen_cost: Dictionary = SpaceExpansion.generate_cost_for(10.0)
		_expansion_generate_button.text = "面積を10広げる（%s）" % _cost_text(gen_cost.eu, gen_cost.metal, gen_cost.rare_metal)
		_expansion_generate_button.disabled = (
			SpaceExpansion.generated_area + 10.0 > SpaceExpansion.area_cap()
			or not Economy.can_afford(gen_cost.eu, gen_cost.metal, gen_cost.rare_metal)
		)
		for connection in _expansion_generate_button.pressed.get_connections():
			_expansion_generate_button.pressed.disconnect(connection.callable)
		_expansion_generate_button.pressed.connect(func():
			SpaceExpansion.generate_area(10.0)
			refresh()
		)

	for child in _expansion_mold_list.get_children():
		_expansion_mold_list.remove_child(child)
		child.queue_free()
	if ElementCasting.can_unlock():
		for element_key in ElementCasting.ELEMENTS:
			var spec: Dictionary = ElementCasting.ELEMENTS[element_key]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			if ElementCasting.has_mold(element_key):
				var done_label := Label.new()
				done_label.text = "%s：建造済み（月%d金属・%dレアメタル）" % [
					spec.label, roundi(spec.get("monthly_metal", 0.0)), roundi(spec.get("monthly_rare", 0.0)),
				]
				row.add_child(done_label)
			else:
				var mold_btn := UiStyle.make_link("%sを建造（%s）" % [
					spec.label, _cost_text(spec.build_eu, spec.get("build_metal", 0.0), spec.get("build_rare", 0.0)),
				])
				mold_btn.disabled = not ElementCasting.can_build_mold(element_key)
				mold_btn.pressed.connect(func():
					ElementCasting.build_mold(element_key)
					refresh()
				)
				row.add_child(mold_btn)
			_expansion_mold_list.add_child(row)

## Bodies.axis_label()の完全文（例：「温度：-12℃（低温寄り・やや過酷）」）を軸名部分
## （「温度」）と短縮値部分（「-12℃」、「（説明）」は落とす）に分け、縦に「軸名／数値／
## ゲージ」と積んだ枠付きカードを1軸ぶん組み立てる。完全文はツールチップに回す。
## 軸名をBodies.axis_label()側の接頭辞からそのまま抜き出すことで、"rad"のような略記が
## 実際の単位（ラジアン等）と紛らわしくなる問題を避けている（軸名の対訳表を別途持たない）。
func _make_axis_card(axis: String, value: int, atmosphere_type: String, thermal_leaning: String) -> Control:
	var full_text: String = Bodies.axis_label(axis, value, atmosphere_type, thermal_leaning)
	var axis_name: String = full_text
	var short_text: String = full_text
	var colon_idx := full_text.find("：")
	if colon_idx != -1:
		axis_name = full_text.substr(0, colon_idx)
		short_text = full_text.substr(colon_idx + 1)
	var paren_idx := short_text.find("（")
	if paren_idx != -1:
		short_text = short_text.substr(0, paren_idx)

	var card := PanelContainer.new()
	card.tooltip_text = full_text
	var card_box := StyleBoxFlat.new()
	card_box.bg_color = Color(0.051, 0.055, 0.122, 0.4)
	card_box.border_color = Color(0.361, 0.349, 0.471)  # AREA_CELL_COLOR.noneと同じ中立グレー
	card_box.set_border_width_all(1)
	card_box.set_corner_radius_all(4)
	card_box.set_content_margin_all(5)
	card.add_theme_stylebox_override("panel", card_box)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	card.add_child(vbox)

	var name_label := Label.new()
	name_label.text = axis_name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 11)
	name_label.add_theme_color_override("font_color", Color(0.561, 0.545, 0.659))
	vbox.add_child(name_label)

	var value_label := Label.new()
	value_label.text = short_text.strip_edges()
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(value_label)

	var bidirectional: bool = axis in AXIS_BIDIRECTIONAL
	var direction: int = _axis_gauge_direction(axis, atmosphere_type, thermal_leaning) if bidirectional else 1
	vbox.add_child(_make_gauge(value, bidirectional, direction))

	return card

## 影響値0〜100を横向きのゲージバーに落とし込む。一方向軸（放射線・酸性）は左＝緑（影響値0）
## →右＝赤（影響値100）の固定グラデーション。双方向軸（AXIS_BIDIRECTIONAL）は中央＝緑
## （地球基準）→両端＝赤（極端）にし、directionの符号でどちら側に振れるかだけ変える。
## どちらも白い針が現在値の位置を指す──塗りつぶし量で値を表す普通のプログレスバーとは違い、
## 「今どのあたりにいるか」を一目で見せる速度計に近い方式。
## 幅は固定値を持たず、親（_make_axis_cardのvbox、name/value_labelの幅で決まる）に合わせて
## 毎フレーム広がる（_draw_gauge参照）。カードの内枠にぴったり収まるようにするため。
func _make_gauge(value: int, bidirectional: bool = false, direction: int = 1) -> Control:
	var gauge := Control.new()
	gauge.custom_minimum_size = Vector2(GAUGE_WIDTH, GAUGE_HEIGHT + 6)
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.draw.connect(_draw_gauge.bind(gauge, value, bidirectional, direction))
	return gauge

func _draw_gauge(gauge: Control, value: int, bidirectional: bool, direction: int) -> void:
	var width: float = gauge.size.x
	var track_top := 3.0
	var band_width: float = width / GAUGE_BANDS
	for i in range(GAUGE_BANDS):
		var t: float
		if bidirectional:
			var band_center: float = (i + 0.5) * band_width
			t = clamp(absf(band_center - width / 2.0) / (width / 2.0), 0.0, 1.0)
		else:
			t = float(i) / (GAUGE_BANDS - 1)
		var rect := Rect2(i * band_width, track_top, band_width + 0.5, GAUGE_HEIGHT)
		gauge.draw_rect(rect, _gauge_color_at(t), true)

	var needle_x: float
	if bidirectional:
		needle_x = width / 2.0 + float(direction) * clamp(value / 100.0, 0.0, 1.0) * (width / 2.0)
	else:
		needle_x = clamp(value / 100.0, 0.0, 1.0) * width
	gauge.draw_line(Vector2(needle_x, 0.0), Vector2(needle_x, GAUGE_HEIGHT + track_top * 2.0), Color.WHITE, 2.0)

## 0.0〜0.5＝緑→黄、0.5〜1.0＝黄→赤の2区間で線形補間（緑↔赤の直接補間は中間で
## くすんだ茶色を通ってしまうため、黄色を経由させる）。
func _gauge_color_at(t: float) -> Color:
	if t < 0.5:
		return GAUGE_GOOD.lerp(GAUGE_WARN, t / 0.5)
	return GAUGE_WARN.lerp(GAUGE_BAD, (t - 0.5) / 0.5)

## 色付き円バッジ＋中央の白アイコン、というペアを1つのControlとして組み立てる
## （エリア施設セルで使う）。badge_sizeが円の直径、icon_sizeがその中に収めるアイコンの
## 一辺。円は小さくても潰れない「色の塊」として一次シグナル、アイコン形状は二次シグナル。
## Material Symbols "Filled"のグリフをフォント（fonts/material_symbols_facility.ttf）
## として直接描画する（icons/README.md「アイコンのフォント化」参照）。以前はSVGテクスチャ
## だったが、フォント描画はテクスチャの.import側mipmaps/generate設定に依存せず必要サイズで
## 自動レンダリングされるため、小サイズでのジャギー対策が丸ごと不要になった。
func _make_icon_badge(icon_char: String, badge_color: Color, badge_size: int, icon_size: int) -> Control:
	var badge := Panel.new()
	badge.custom_minimum_size = Vector2(badge_size, badge_size)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_box := StyleBoxFlat.new()
	badge_box.bg_color = badge_color
	badge_box.set_corner_radius_all(badge_size / 2)
	badge.add_theme_stylebox_override("panel", badge_box)

	var icon := Label.new()
	icon.text = icon_char
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_theme_font_override("font", UI_ICON_FONT)
	icon.add_theme_font_size_override("font_size", icon_size)
	icon.add_theme_color_override("font_color", Color.WHITE)
	badge.add_child(icon)
	_anchor_center(icon, icon_size)

	return badge

## Control.set_anchors_and_offsets_preset(CENTER)は呼び出し時点のcontrol自身のサイズを見て
## オフセットを計算するため、add_child直後（まだ実サイズが確定していない）に呼ぶと
## 「左上を中心点に固定→次のレイアウトパスでサイズだけ右下に育つ」形でずれる
## （実機レビューで発覚。関連：icons/README.md）。sizeは呼び出し側が既に知っている値を渡し、
## オフセットを直接計算することでこの問題を避ける。
func _anchor_center(control: Control, size: float) -> void:
	control.anchor_left = 0.5
	control.anchor_top = 0.5
	control.anchor_right = 0.5
	control.anchor_bottom = 0.5
	control.offset_left = -size / 2.0
	control.offset_top = -size / 2.0
	control.offset_right = size / 2.0
	control.offset_bottom = size / 2.0

const COLONY_TABLE_HEADERS := ["株", "個体数", "適合率", "影響"]

func _build_colony_table(species_status: Array) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLONY_TABLE_HEADERS.size()
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)

	for text in COLONY_TABLE_HEADERS:
		var head := Label.new()
		head.text = text
		head.add_theme_font_size_override("font_size", 12)
		head.add_theme_color_override("font_color", Color(0.561, 0.545, 0.659))
		grid.add_child(head)

	for entry in species_status:
		var compat: float = entry.compat
		grid.add_child(_make_cell(entry.label))
		grid.add_child(_make_cell(str(roundi(entry.population))))
		grid.add_child(_make_cell("%d%%" % roundi(compat * 100.0)))
		grid.add_child(_make_cell(_production_tier_text(compat)))

	return grid

func _make_cell(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label

## purpose=="改"（テラフォーミング進行中）の天体のみ、目標変換と進捗を表示する。
func _update_terraform_section(body: Dictionary) -> void:
	_clear_container(terraform_section)
	if body.get("purpose", "") != "改":
		terraform_section.visible = false
		return
	var target_text: String = Bodies.terraform_target_text(body)
	if target_text == "":
		terraform_section.visible = false
		return

	terraform_section.visible = true
	var header := Label.new()
	header.text = "テラフォーミング"
	header.add_theme_font_size_override("font_size", 13)
	terraform_section.add_child(header)

	var target_label := Label.new()
	target_label.text = target_text
	target_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	terraform_section.add_child(target_label)

	var progress_label := Label.new()
	progress_label.text = "進捗：%d%%" % int(body.get("terraform_progress", 0))
	terraform_section.add_child(progress_label)

## design/habitation.md「管理区域」。半径データを持つ探査済み天体（＝固体面のある天体、
## ガス惑星は対象外）にのみ表示する。_update_moon_view_button()と同じ理由で、ラベル・
## ボタン類は初回だけ生成し、以降は表示・有効状態・バインドの更新のみに留める
## （定期refresh()のたびに破棄・再生成すると、クリックの押下～離しの間に消えて
## 反応しなくなることがあるため）。
var _habitation_status_label: Label = null
var _habitation_area_label: Label = null
var _habitation_population_label: Label = null
var _habitation_stability_label: Label = null
var _habitation_pollution_label: Label = null
var _habitation_discontent_label: Label = null
var _habitation_riot_label: Label = null
var _migrate_button: LinkButton = null
var _migrate_blocked_label: Label = null

func _update_habitation_section(body: Dictionary) -> void:
	if not body.get("explored", false) or not body.has("radius_km"):
		habitation_section.visible = false
		return
	habitation_section.visible = true

	if _habitation_status_label == null:
		var header := Label.new()
		header.text = "管理区域"
		header.add_theme_font_size_override("font_size", 13)
		habitation_section.add_child(header)

		var status_grid := GridContainer.new()
		status_grid.columns = 2
		status_grid.add_theme_constant_override("h_separation", 14)
		status_grid.add_theme_constant_override("v_separation", 2)
		habitation_section.add_child(status_grid)

		_habitation_status_label = Label.new()
		status_grid.add_child(_habitation_status_label)
		_habitation_area_label = Label.new()
		status_grid.add_child(_habitation_area_label)
		_habitation_population_label = Label.new()
		status_grid.add_child(_habitation_population_label)
		_habitation_stability_label = Label.new()
		status_grid.add_child(_habitation_stability_label)
		_habitation_pollution_label = Label.new()
		status_grid.add_child(_habitation_pollution_label)
		_habitation_discontent_label = Label.new()
		status_grid.add_child(_habitation_discontent_label)

		## 暴動中・農場リマインダー中のみ表示する警告文（design/habitation.md「暴動イベント」）。
		## グリッドの2列レイアウトだと長文が折り返せないため、他ラベルとは別にsectionへ
		## 直接追加する。色は暴動（赤）とリマインダー（琥珀）で_update_habitation_section()側
		## から都度切り替える。
		_habitation_riot_label = Label.new()
		_habitation_riot_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		habitation_section.add_child(_habitation_riot_label)

		_migrate_button = UiStyle.make_link("")
		habitation_section.add_child(_migrate_button)

		## 移民不可の理由（Habitation.migration_blocked_reason()）を表示する。ボタンを
		## 無効化するだけだと「なぜ送れないか」が伝わらないため、リンクを無効化するだけでなく
		## 理由も明示する（月間収支不足による移民ブロックの要望への対応）。
		_migrate_blocked_label = Label.new()
		_migrate_blocked_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		_migrate_blocked_label.add_theme_color_override("font_color", Color(0.85, 0.65, 0.2))
		habitation_section.add_child(_migrate_blocked_label)

	var body_id: String = body.id
	var zone: Dictionary = Habitation.get_zone(body_id)

	var terasphere_text: String
	if zone.cosmo_shell:
		terasphere_text = "コスモシェル"
	elif Bodies.is_natural_terasphere(body):
		terasphere_text = "自然環境（テラスフィア）"
	else:
		var geodesic_count := 0
		for a in zone.areas:
			if a.structure == "geodesic":
				geodesic_count += 1
		terasphere_text = "ジオデシックドーム x%d" % geodesic_count if geodesic_count > 0 else "なし"
	_habitation_status_label.text = "テラスフィア：%s" % terasphere_text

	var used_areas := 0
	for a in zone.areas:
		if a.structure != "" or a.facility != "":
			used_areas += 1
	_habitation_area_label.text = "エリア：%d/%d 使用" % [used_areas, zone.areas.size()]

	_habitation_population_label.text = "人口：%d/%d" % [
		roundi(zone.population), roundi(Habitation.population_capacity(body_id))
	]
	_habitation_stability_label.text = "政情値：%d" % roundi(zone.stability)
	_habitation_pollution_label.text = "汚染濃度：%d" % roundi(body.get("pollution", 0.0))
	_habitation_discontent_label.text = "不満：%d" % roundi(zone.get("discontent", 0.0))

	var riot_text: String = Habitation.riot_message(body_id)
	var reminder_text: String = Habitation.farm_reminder_message(body_id) if riot_text == "" else ""
	if riot_text != "":
		_habitation_riot_label.visible = true
		_habitation_riot_label.text = "⚠ %s" % riot_text
		_habitation_riot_label.add_theme_color_override("font_color", Color(0.9, 0.35, 0.3))
	elif reminder_text != "":
		_habitation_riot_label.visible = true
		_habitation_riot_label.text = "⚠ %s" % reminder_text
		_habitation_riot_label.add_theme_color_override("font_color", Color(0.85, 0.65, 0.2))
	else:
		_habitation_riot_label.visible = false

	## action_button（調査船・菌の派遣）と同じ「移動中は押せない」を移民船にも適用する。
	## 以前はHabitation.can_migrate()（空き容量があるか）だけを見ていたため、居住区に
	## まだ空きがある間は前の移民船が到着する前に何度でも連続して送れてしまっていた
	## （_process()のDETAIL_REFRESH_INTERVAL分の表示遅延と組み合わさり、特に連打で顕著）。
	var migrate_mission = Missions.find_active_by_kind(body_id, "migrate")
	if migrate_mission != null:
		_migrate_button.text = "移民船移動中（残り%d日）" % migrate_mission.days_left
		_migrate_button.disabled = true
		_migrate_blocked_label.visible = false
	else:
		_migrate_button.text = "移民船を送る（%s）" % _cost_text(
			Missions.MIGRATE_COST, Missions.MIGRATE_METAL_COST, Missions.MIGRATE_RARE_COST
		)
		var blocked_reason: String = Habitation.migration_blocked_reason(body_id)
		_migrate_button.disabled = blocked_reason != ""
		_migrate_blocked_label.visible = blocked_reason != ""
		_migrate_blocked_label.text = "⚠ %s" % blocked_reason
	for connection in _migrate_button.pressed.get_connections():
		_migrate_button.pressed.disconnect(connection.callable)
	_migrate_button.pressed.connect(func():
		Missions.start_migration(body)
		refresh()
	)

## design/habitation.md「エリア数の算出」。1天体あたり最大20エリア（AREA_COUNT_MAX）を
## 横4列・縦可変のグリッドで表示する。各マスは現在の状態（テラスフィア＋施設稼働／
## テラスフィアのみ／無）を枠色で示し、稼働中の施設があれば短縮した2文字を表示する。
## クリックすると建設用のポップアップを開く（_open_area_popup）。
const AREA_GRID_COLUMNS := 4
## Material Symbols "Filled"（Google、Apache 2.0）をサブセット化したフォント
## （fonts/material_symbols_ui.ttf、詳細はicons/README.md参照）のグリフ文字。施設バッジ・
## 衛星ビューリンクのアイコンで共用する。コードポイントは公式のvariablefont/*.codepoints
## から取得（新旧のMaterial Icons/Symbolsで一部codepointが異なるため、必ずMaterial Symbols
## 側の値を使うこと。例：home=e9b2 ≠ 旧Material Iconsのe88a）。
const UI_ICON_FONT := preload("res://fonts/material_symbols_ui.ttf")
## 衛星ビューリンク（Header/MoonViewIcon）用。輪が複数あるorbitの方が「衛星群を見る」の
## 意味に合うため、土星の丸置き換え（planet_dot.gd、輪1本のplanet）とは別のグリフを使う。
const ORBIT_ICON := ""  # Material Symbols "orbit"
const FACILITY_ICON := {
	"habitat": "",      # home
	"farm": "",         # psychiatry
	"power_plant": "",  # bolt
	"purifier": "",     # compost
	"stabilizer": "",   # security
	"comm_relay": "",   # cell_tower
	"shipyard": "",     # anchor
	"parliament": "",   # account_balance
	## 光熱反射メガストラクチャー用の専用グリフは未選定（PUAコードポイントを未検証で
	## 書き込むと文字化けの恐れがあるため、reference-godot-executable「Material Symbols
	## アイコンフォントの罠」参照）。空文字のまま無地バッジで表示する。
	"thermal_reflector": "",
	"thermal_control": "",
}
## 施設個別ではなく機能カテゴリ単位で色分けする（8色は隣接セルで見分けにくいため）。
## habitation.md「施設（エリア＝建物スロット）」の分類に沿って4群にまとめた。
const FACILITY_GROUP := {
	"habitat": "human", "farm": "human",
	"power_plant": "infra", "purifier": "infra", "comm_relay": "infra",
	"parliament": "governance", "stabilizer": "governance",
	"shipyard": "special", "thermal_reflector": "special", "thermal_control": "special",
}
const FACILITY_GROUP_COLOR := {
	"human": Color(0.239, 0.455, 0.761),       # 生活系（居住・農場）＝ブルー
	"infra": Color(0.208, 0.600, 0.318),       # インフラ系（発電・浄化・通信）＝グリーン
	"governance": Color(0.694, 0.278, 0.549),  # 統治系（議会・治安機構）＝マゼンタ
	"special": Color(0.769, 0.416, 0.173),     # 特殊（造船）＝オレンジ
}
const AREA_CELL_COLOR := {
	"active": Color(0.290, 0.671, 0.620),      # テラスフィア＋施設稼働
	"terasphere": Color(0.890, 0.635, 0.302),  # テラスフィアのみ
	"building": Color(0.851, 0.741, 0.243),    # 建設中（黄色）
	"none": Color(0.361, 0.349, 0.471),        # 無
}

var _area_grid: GridContainer = null
var _area_cosmo_shell_button: LinkButton = null
var _area_cosmo_shell_reason_label: Label = null
var _area_cell_buttons: Array = []  # index -> Button
var _area_cell_badges: Array = []  # index -> Control（_make_icon_badge、facility==""ならhidden）

func _update_area_section(body: Dictionary) -> void:
	if not body.get("explored", false) or not body.has("radius_km"):
		area_section.visible = false
		return
	area_section.visible = true

	if _area_grid == null:
		var header := Label.new()
		header.text = "エリア"
		header.add_theme_font_size_override("font_size", 13)
		area_section.add_child(header)

		_area_cosmo_shell_button = UiStyle.make_link("")
		area_section.add_child(_area_cosmo_shell_button)

		## 建設不可の理由（酸性度・高温等）をボタンのtextに連結すると、複数該当した時に
		## 1行がパネル幅を超えて横にはみ出す不具合があったため、_migrate_blocked_labelと
		## 同じ立て付けで理由ごとに改行される専用ラベルに分離する。
		_area_cosmo_shell_reason_label = Label.new()
		_area_cosmo_shell_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		_area_cosmo_shell_reason_label.add_theme_color_override("font_color", Color(0.85, 0.65, 0.2))
		area_section.add_child(_area_cosmo_shell_reason_label)

		_area_grid = GridContainer.new()
		_area_grid.columns = AREA_GRID_COLUMNS
		_area_grid.add_theme_constant_override("h_separation", 6)
		_area_grid.add_theme_constant_override("v_separation", 6)
		area_section.add_child(_area_grid)

	var body_id: String = body.id
	var zone: Dictionary = Habitation.get_zone(body_id)

	_area_cosmo_shell_button.visible = not zone.cosmo_shell
	_area_cosmo_shell_reason_label.visible = false
	if not zone.cosmo_shell:
		for connection in _area_cosmo_shell_button.pressed.get_connections():
			_area_cosmo_shell_button.pressed.disconnect(connection.callable)
		var building: Dictionary = Habitation.cosmo_shell_building(body_id)
		if not building.is_empty():
			_area_cosmo_shell_button.text = "コスモシェル建設中（残り%d日）" % int(building.days_left)
			_area_cosmo_shell_button.disabled = true
		else:
			_area_cosmo_shell_button.text = "コスモシェルを建設（%s）" % _cost_text(
				Habitation.cosmo_shell_cost(body_id),
				Habitation.cosmo_shell_metal_cost(body_id),
				Habitation.cosmo_shell_rare_cost(body_id)
			)
			var reasons: Array = []
			if Research.level_of("cosmo_shell") <= 0:
				reasons.append("技術ツリーで「コスモシェル」を研究してください")
			if Habitation.construction_blocked_by_acid(body_id):
				reasons.append("酸性度が高すぎます。テラフォーミングで下げてください")
			if Habitation.construction_blocked_by_heat(body_id):
				reasons.append("高温すぎます。テラフォーミングで冷ますか、放射冷却技術を研究してください")
			if not Missions.in_cruising_range(body):
				reasons.append("航続距離外です")
			_area_cosmo_shell_reason_label.visible = not reasons.is_empty()
			_area_cosmo_shell_reason_label.text = "\n".join(reasons.map(func(r): return "⚠ %s" % r))
			_area_cosmo_shell_button.disabled = not Habitation.can_build_cosmo_shell(body_id)
			_area_cosmo_shell_button.pressed.connect(func():
				Habitation.build_cosmo_shell(body_id)
				refresh()
			)

	while _area_cell_buttons.size() < zone.areas.size():
		var cell := Button.new()
		cell.custom_minimum_size = Vector2(56, 40)
		_area_grid.add_child(cell)
		_area_cell_buttons.append(cell)

		# バッジは施設アイコン用の色付き円（_make_icon_badge）。ボタン自身の背景・枠は
		# _style_area_cell()が状態色で塗るため、バッジは常にColor.WHITEでダミー生成しておき、
		# 実際のグリフ・色は_style_area_cell()側で毎回上書きする。
		var badge := _make_icon_badge("", Color.WHITE, 36, 22)
		cell.add_child(badge)
		_anchor_center(badge, 36)
		_area_cell_badges.append(badge)

	for i in range(zone.areas.size()):
		_area_cell_buttons[i].visible = true
		_style_area_cell(_area_cell_buttons[i], _area_cell_badges[i], body_id, i)
	# セルは使い回すため縮まない（真上のwhile参照）。エリア数の多い天体を見た後に少ない
	# 天体へ切り替えると、余ったセルが前の天体の枠のまま表示され続けてしまうので隠す。
	for i in range(zone.areas.size(), _area_cell_buttons.size()):
		_area_cell_buttons[i].visible = false

## ボタンは初回しか生成しない（クラスタ上部の注記参照）ため、天体を切り替えても
## 同じセルが再利用される。押下時の呼び出し先を毎回「今表示中のbody_id」に
## 付け替えないと、前に見ていた天体のエリアを操作してしまう。
func _bind_area_cell(cell: Button, body_id: String, area_index: int) -> void:
	for connection in cell.pressed.get_connections():
		cell.pressed.disconnect(connection.callable)
	cell.pressed.connect(func(): _open_area_popup(body_id, area_index))

func _area_state(body_id: String, area_index: int) -> String:
	var zone: Dictionary = Habitation.get_zone(body_id)
	var area: Dictionary = zone.areas[area_index]
	if not Habitation.geodesic_building_at(body_id, area_index).is_empty() \
		or not Habitation.facility_building_at(body_id, area_index).is_empty():
		return "building"
	if area.facility != "":
		return "active"
	if Habitation.area_has_terasphere(body_id, area_index):
		return "terasphere"
	return "none"

func _style_area_cell(cell: Button, badge: Control, body_id: String, area_index: int) -> void:
	_bind_area_cell(cell, body_id, area_index)
	var zone: Dictionary = Habitation.get_zone(body_id)
	var area: Dictionary = zone.areas[area_index]
	var state: String = _area_state(body_id, area_index)
	cell.text = ""
	cell.tooltip_text = Habitation.FACILITIES[area.facility].label if area.facility != "" else ""

	if state == "building":
		var building: Dictionary = Habitation.geodesic_building_at(body_id, area_index)
		if building.is_empty():
			building = Habitation.facility_building_at(body_id, area_index)
		badge.visible = false
		cell.text = "残%d日" % int(building.get("days_left", 0))
		cell.tooltip_text = "建設中"
	else:
		badge.visible = area.facility != ""
		if area.facility != "":
			var icon: Label = badge.get_child(0)
			icon.text = FACILITY_ICON.get(area.facility)
			var group: String = FACILITY_GROUP.get(area.facility, "")
			var badge_box: StyleBoxFlat = badge.get_theme_stylebox("panel")
			badge_box.bg_color = FACILITY_GROUP_COLOR.get(group, Color(0.4, 0.4, 0.4))

	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.051, 0.055, 0.122, 0.6)
	box.border_color = AREA_CELL_COLOR[state]
	box.set_border_width_all(2)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(6)
	cell.add_theme_stylebox_override("normal", box)
	cell.add_theme_stylebox_override("hover", box)
	cell.add_theme_stylebox_override("pressed", box)
	cell.add_theme_stylebox_override("focus", box)

## マスをクリックした時に開く建設ポップアップ（技術ツリー詳細ポップアップ：
## overlay_panel.gdのTechDetailPopupと同じ構成・作法を流用）。「既にテラスフィア環境なら
## ジオデシックドームは選択できない」「施設は空きスロットのみ選べる」をここで表現する。
func _open_area_popup(body_id: String, area_index: int) -> void:
	var zone: Dictionary = Habitation.get_zone(body_id)
	var area: Dictionary = zone.areas[area_index]
	var state: String = _area_state(body_id, area_index)

	area_popup_title.text = "エリア%d" % (area_index + 1)
	for child in area_popup_action_slot.get_children():
		area_popup_action_slot.remove_child(child)
		child.queue_free()

	if state == "building":
		var building: Dictionary = Habitation.geodesic_building_at(body_id, area_index)
		if not building.is_empty():
			area_popup_status.text = "建設中：ジオデシックドーム（残り%d日）" % int(building.days_left)
		else:
			building = Habitation.facility_building_at(body_id, area_index)
			var label: String = Habitation.FACILITIES[building.facility_key].label
			area_popup_status.text = "建設中：%s（残り%d日）" % [label, int(building.days_left)]
		area_popup.reset_size()
		area_popup.popup_centered()
		return

	match state:
		"active":
			area_popup_status.text = "テラスフィア環境／施設：%s" % Habitation.FACILITIES[area.facility].label
			## 反射制御装置だけは照射先の天体名も併記する（建設後は変更できない排他ロック
			## なので、後から見返した時に「どこを照射しているか」が分かるようにする）。
			if area.facility == "thermal_control":
				var target_name: String = Bodies.find_body(area.get("facility_target", "")).get("name", "")
				if target_name != "":
					area_popup_status.text += "（照射先：%s）" % target_name
		"terasphere":
			area_popup_status.text = "テラスフィア環境／施設：なし"
		_:
			area_popup_status.text = "テラスフィアではない環境"

	if not Habitation.area_has_terasphere(body_id, area_index):
		var geo_cost: String = _cost_text(
			Habitation.GEODESIC_COST, Habitation.GEODESIC_METAL_COST, Habitation.GEODESIC_RARE_COST
		)
		var geo_btn := UiStyle.make_link("ジオデシックドームを建設（%s）" % geo_cost)
		geo_btn.disabled = not Habitation.can_build_geodesic_at(body_id, area_index)
		geo_btn.pressed.connect(func():
			Habitation.build_geodesic_at(body_id, area_index)
			refresh()
			_open_area_popup(body_id, area_index)
		)
		area_popup_action_slot.add_child(geo_btn)
		if geo_btn.disabled:
			var reason: String = _geodesic_disabled_reason(body_id)
			if reason != "":
				var reason_label := Label.new()
				reason_label.text = reason
				reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD
				area_popup_action_slot.add_child(reason_label)
	elif area.facility == "":
		# 未建設の施設が多いため、エリアグリッドと同じ色付き円＋アイコンを一覧の各行にも
		# 付けて見分けやすくする（FACILITY_ICON・FACILITY_GROUP_COLORを流用）。
		for facility_key in Habitation.FACILITIES:
			var spec: Dictionary = Habitation.FACILITIES[facility_key]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var group: String = FACILITY_GROUP.get(facility_key, "")
			row.add_child(_make_icon_badge(
				FACILITY_ICON.get(facility_key), FACILITY_GROUP_COLOR.get(group, Color(0.4, 0.4, 0.4)), 20, 13
			))

			var facility_cost: String = _cost_text(
				spec.cost, float(spec.get("metal_cost", 0.0)), float(spec.get("rare_cost", 0.0))
			)
			var btn := UiStyle.make_link("%sを建設（%s）" % [spec.label, facility_cost])
			btn.disabled = not Habitation.can_build_at(body_id, area_index, facility_key)
			## 反射制御装置だけは即建設せず、照射先の天体を選ぶサブ画面を挟む
			## （habitation.gd「光熱反射メガストラクチャー」、建設後は変更不可の排他ロック）。
			if facility_key == "thermal_control":
				btn.pressed.connect(func(): _show_thermal_target_picker(body_id, area_index))
			else:
				btn.pressed.connect(func():
					Habitation.build_at(body_id, area_index, facility_key)
					refresh()
					_open_area_popup(body_id, area_index)
				)
			row.add_child(btn)
			area_popup_action_slot.add_child(row)

	area_popup.reset_size()
	area_popup.popup_centered()

## 反射制御装置の照射先選択（habitation.gd「光熱反射メガストラクチャー」）。建設時に
## 選んだ天体は以後変更できない（galaxy.md「コズミックマイス空間展開」の「型の選択は
## 展開開始時に固定」と同じ排他ロック）ため、通常の施設一覧ボタンとは別に、対象天体を
## 選ばせるサブ画面へ差し替える。候補はthermal_leaning=="cold"かつスノーライン以遠
## （construction_blocked_by_heat()が「hot」だけを見るのと対称の条件）かつ探査済みの
## 天体（Bodies.all_bodies()で衛星まで含めて横断的に探す）。
func _show_thermal_target_picker(body_id: String, area_index: int) -> void:
	for child in area_popup_action_slot.get_children():
		area_popup_action_slot.remove_child(child)
		child.queue_free()
	var hint := Label.new()
	hint.text = "照射先の天体を選んでください（建設後は変更できません）："
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	area_popup_action_slot.add_child(hint)
	var targets: Array = []
	for target in Bodies.all_bodies():
		if target.id != body_id and target.get("thermal_leaning", "") == "cold" \
				and Bodies.is_beyond_snow_line(target) and target.get("explored", false):
			targets.append(target)
	if targets.is_empty():
		var empty_label := Label.new()
		empty_label.text = "対象になる天体がまだ探査されていません（スノーライン以遠の寒冷天体が必要です）。"
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		area_popup_action_slot.add_child(empty_label)
	for target in targets:
		var target_btn := UiStyle.make_link(target.name)
		target_btn.pressed.connect(func():
			Habitation.build_at(body_id, area_index, "thermal_control", target.id)
			refresh()
			_open_area_popup(body_id, area_index)
		)
		area_popup_action_slot.add_child(target_btn)
	var back_btn := UiStyle.make_link("戻る")
	back_btn.pressed.connect(func(): _open_area_popup(body_id, area_index))
	area_popup_action_slot.add_child(back_btn)
	area_popup.reset_size()
	area_popup.popup_centered()

## ジオデシックドームのリンクが無効な理由を1行で示す。Habitation.can_build_geodesic_at()の
## 各判定条件を上から順になぞって最初に引っかかったものを返す。これが無いと「クリックしても
## 反応が無い」だけになり、特に「テラフォーミング（atmosphere_type）が終わっているのに
## 建てられない」という混乱の元になっていた──ジオデシックドームは菌のテラフォーミングとは
## 独立に、研究ツリー側（重力順応技術→ジオデシックドーム）の解放が必要なため。
func _geodesic_disabled_reason(body_id: String) -> String:
	if not Bodies.find_body(body_id).get("explored", false):
		return "（未調査）"
	if not Colonies.has_colony(body_id):
		return "（要：菌類コロニーの定着）"
	if not Missions.in_cruising_range(Bodies.find_body(body_id)):
		return "（航続距離外）"
	if Research.level_of("geodesic_dome") <= 0:
		return "（要：技術ツリーで「ジオデシックドーム」を研究）"
	if Habitation.construction_blocked_by_acid(body_id):
		return "（酸性度が高すぎて建設できません。テラフォーミングで酸性度を下げてください）"
	if Habitation.construction_blocked_by_heat(body_id):
		return "（高温すぎて建設できません。テラフォーミングで冷ますか、放射冷却技術を研究してください）"
	if not Economy.can_afford(Habitation.GEODESIC_COST, Habitation.GEODESIC_METAL_COST, Habitation.GEODESIC_RARE_COST):
		return "（EU・金属・レアのいずれかが不足）"
	return ""

func _clear_container(container: VBoxContainer) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

## 衛星ビューへのリンクはヘッダー（天体名の右）に常設ノードとして置く。以前はLeftColumn
## 最下部のMoonsListに動的生成していたが、環境・管理区域・エリアグリッド等の下まで
## スクロールしないと見えず「衛星に用がある時に下まで行くのが手間」という指摘があったため、
## 天体名を見た瞬間に押せる位置（ヘッダー内）へ移した。
func _update_moon_view_button(body: Dictionary) -> void:
	if not body.get("has_moons", false):
		moon_view_group.visible = false
		return

	moon_view_group.visible = true
	var planet_id: String = body.id
	## 末尾に→を付けていた頃は、ヘッダーの間隔が狭いとCloseButton（✕）を指しているように
	## 見える指摘があったため、矢印無しの表記にした（Header側にも間隔を追加済み）。
	moon_view_link.text = "衛星ビュー（%d件）" % body.get("moons", []).size()
	for connection in moon_view_link.pressed.get_connections():
		moon_view_link.pressed.disconnect(connection.callable)
	moon_view_link.pressed.connect(func(): request_moon_view.emit(planet_id))

	## イベントの目標天体が自分の衛星（衛星ビューに入らないと選べない）だと、惑星側の
	## 詳細パネルだけを見ていては目標を見失う（orbit_map.gd _refresh_event_target_marker()の
	## 太陽系マップ版と同じ問題の詳細パネル版）。衛星ビューリンクをplanet_dot.gd
	## event_targetと同じ金色パルスで光らせ、「この先に用がある」ことを示す。
	##
	## host_id一致だけで判定すると、トロヤ群（軌道計算のためhost_idはchronos/jupiter等を
	## 持つが、太陽系マップに自分の点を持ち衛星ビューを経由しない）まで「衛星ビューに
	## 用がある」扱いになってしまう不具合があった（地球に代謝株を送った直後、次の目標が
	## earth_trojansなのに地球の衛星ビューリンクが光っていた）。body.moons[]に実際に
	## 含まれるかどうかで判定する（orbit_map.gd _resolve_visible_id()が先に_dots直接一致を
	## 見てからhost_idに落ちるのと同じ考え方）。
	var target_id: String = Events.get_active_event().get("target_id", "")
	var target_is_my_moon: bool = false
	if target_id != "":
		for m in body.get("moons", []):
			if m.id == target_id:
				target_is_my_moon = true
				break
	moon_view_icon.set_pulsing(target_is_my_moon)
	moon_view_link.add_theme_color_override(
		"font_color", UiStyle.LINK_HOVER_COLOR if target_is_my_moon else UiStyle.LINK_COLOR
	)

## discovered_list（群の発見リスト）を描画する。_update_moon_view_button()と同じ理由で、
## 行（ボタン含む）は初回だけ作り、以降は中身の更新のみにして定期refresh()によるクリック
## 取りこぼしを防ぐ。行の種別（移動中/増援/調査/派遣）が変わった時だけ末尾ウィジェットを
## 作り直す（種別が同じなら文言変更すら発生しないボタン群のため、実質ほぼ再生成されない）。
var _discovered_header: Label = null
var _discovered_rows: Dictionary = {}  # item_id -> {row, label, trailing, kind}

func _render_list(items: Array, header_format: String) -> void:
	discovered_list.visible = not items.is_empty()
	right_scroll.visible = discovered_list.visible

	if not items.is_empty():
		if _discovered_header == null:
			_discovered_header = Label.new()
			_discovered_header.add_theme_font_size_override("font_size", 13)
			discovered_list.add_child(_discovered_header)
		_discovered_header.text = header_format % items.size()

	var seen_ids: Dictionary = {}
	for item in items:
		seen_ids[item.id] = true
		_update_discovered_row(item)

	for id in _discovered_rows.keys().duplicate():
		if not seen_ids.has(id):
			_discovered_rows[id].row.queue_free()
			_discovered_rows.erase(id)

func _discovered_row_kind(item: Dictionary) -> String:
	## 採掘発見天体（kind=="mining"）は入植も建設もできない一時的な天体で、
	## _discovered_items_for()の一覧からは除外済み（本文コメント参照）。しかしここは
	## _update_action_button()が群の生の`discovered`配列を直接見る際にも呼ばれるため、
	## 除外を通さないと未定着（"dispatch"）と誤判定され、一覧に出ない天体へ「先に菌を
	## 送ってください」と案内する詰み状態になっていた（ユーザー報告）。
	if item.get("kind", "") == "mining":
		return "mining"
	if _active_mission_for(item.id) != null:
		return "moving"
	if Bodies.COLONIZED_STATUSES.has(item.status):
		return "reinforce"
	if not item.get("explored", true):
		return "survey"
	return "dispatch"

func _update_discovered_row(item: Dictionary) -> void:
	var entry: Dictionary = _discovered_rows.get(item.id, {})
	if entry.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var view_btn := UiStyle.make_link("見る")
		row.add_child(view_btn)
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		discovered_list.add_child(row)
		entry = {"row": row, "view": view_btn, "label": label, "trailing": null, "kind": ""}
		_discovered_rows[item.id] = entry

	## 「見る」はミッションを起こさず、その天体自身の詳細（環境・管理区域・エリア等）に
	## 切り替えるだけ（一覧は_discovered_items_for()により表示され続ける）。
	for connection in entry.view.pressed.get_connections():
		entry.view.pressed.disconnect(connection.callable)
	entry.view.pressed.connect(func(): show_body(item))

	var kind: String = _discovered_row_kind(item)
	var comp_text: String = Bodies.composition_text(item.get("composition", ""))
	var name_text: String = "%s -- %s" % [item.name, comp_text] if comp_text != "" else item.name
	## 未定着の発見天体（kind=="dispatch"）を一覧上で見分けやすくする（🔍はorbit_map.gd
	## planet_dot.gdの「調査済・未定着」バッジと同じ絵文字）。トロヤ群の調査ボタンを
	## 未定着天体がある間は無効化する仕様（_update_action_button()参照）と合わせて、
	## 「送り忘れている天体がある」ことに気付きやすくする狙い。
	## 資源採掘中の天体には⛏️で残り埋蔵量を添える（採掘の送り先は群自身になったため、
	## 一覧側は状況表示のみに留める。実際に送るボタンは群のMiningSection側にある）。
	var mining_status: Dictionary = Mining.status_for(item.id)
	var mining_suffix := ""
	for resource_key in mining_status:
		var op: Dictionary = mining_status[resource_key]
		mining_suffix += " ⛏️%s残%d/%d" % [
			Mining.RESOURCE_LABELS[resource_key], roundi(float(op.remaining)), roundi(float(op.total)),
		]
	entry.label.text = "%s %s%s" % [Bodies.SURVEYED_EMOJI, name_text, mining_suffix] if kind == "dispatch" else "%s%s" % [name_text, mining_suffix]

	if entry.kind != kind:
		if entry.trailing != null:
			entry.trailing.queue_free()
		entry.trailing = _make_discovered_trailing(item, kind)
		entry.row.add_child(entry.trailing)
		entry.kind = kind

	if kind == "moving":
		entry.trailing.text = "移動中(残%d日)" % _active_mission_for(item.id).days_left

func _make_discovered_trailing(item: Dictionary, kind: String) -> Control:
	match kind:
		"moving":
			return Label.new()
		"reinforce":
			var btn := UiStyle.make_link("援｜増援を送る")
			btn.pressed.connect(func(): request_dispatch.emit(item))
			return btn
		"survey":
			var btn := UiStyle.make_link("探｜調査船を送る")
			btn.pressed.connect(func(): request_survey.emit(item))
			return btn
		_:
			var btn := UiStyle.make_link("派｜菌を送る")
			btn.pressed.connect(func(): request_dispatch.emit(item))
			return btn

func _bind_action(sig: Signal) -> void:
	for connection in action_button.pressed.get_connections():
		action_button.pressed.disconnect(connection.callable)
	action_button.pressed.connect(func(): sig.emit(_current_body))

func is_showing(id: String) -> bool:
	return _current_body.get("id", "") == id

func refresh() -> void:
	if not _current_body.is_empty():
		show_body(_current_body)

## 現在表示中の天体、またはその衛星/発見済み天体（今見ているのが群の子の場合は
## 一覧に出ている「兄弟」天体も含む。_discovered_items_for()参照）のいずれかが
## 対象なら再描画が必要。
func is_relevant(id: String) -> bool:
	if is_showing(id):
		return true
	for m in _current_body.get("moons", []):
		if m.id == id:
			return true
	for d in _discovered_items_for(_current_body):
		if d.id == id:
			return true
	return false
