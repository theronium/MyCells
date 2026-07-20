extends PanelContainer

## design/ui.md 天体詳細パネル相当（簡略版）。
## 群（小惑星帯・トロヤ群）は常に「調査船を送る（新規発見）」を出し、
## 発見済みの個別天体を一覧表示する。衛星を持つ惑星は「衛星ビューを見る」ボタンで
## メインUIのビュー自体を切り替える（天体クリックへの重ね掛けはしない）。

signal request_survey(body: Dictionary)
signal request_dispatch(body: Dictionary)
signal request_moon_view(planet_id: String)

@onready var title_label: Label = $Margin/ScrollContainer/VBox/Header/Title
@onready var close_button: Button = $Margin/ScrollContainer/VBox/Header/CloseButton
@onready var status_label: Label = $Margin/ScrollContainer/VBox/Status
@onready var eu_label: Label = $Margin/ScrollContainer/VBox/EU
@onready var resources_label: Label = $Margin/ScrollContainer/VBox/Resources
@onready var info_label: Label = $Margin/ScrollContainer/VBox/Info
@onready var env_section: VBoxContainer = $Margin/ScrollContainer/VBox/EnvSection
@onready var terraform_section: VBoxContainer = $Margin/ScrollContainer/VBox/TerraformSection
@onready var habitation_section: VBoxContainer = $Margin/ScrollContainer/VBox/HabitationSection
@onready var action_button: LinkButton = $Margin/ScrollContainer/VBox/Action
@onready var discovered_list: VBoxContainer = $Margin/ScrollContainer/VBox/DiscoveredList
@onready var moons_list: VBoxContainer = $Margin/ScrollContainer/VBox/MoonsList

func _ready() -> void:
	UiStyle.style_link(action_button)
	close_button.pressed.connect(func(): visible = false)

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
	title_label.text = body.name
	status_label.text = STATUS_TEXT.get(body.status, "情報")
	status_label.add_theme_color_override("font_color", Bodies.STATUS_COLOR.get(body.status, Color.WHITE))
	if body.eu == null:
		eu_label.text = "EU収支：—"
	else:
		var sign_str := "+" if body.eu >= 0 else ""
		eu_label.text = "EU収支：%s%d/月" % [sign_str, body.eu]
	_update_resources_label(body)
	info_label.text = _objective_hint(body) + body.info

	_update_env_section(body)
	_update_terraform_section(body)
	_update_habitation_section(body)
	_update_action_button(body)
	_render_list(body.get("discovered", []) if Bodies.is_swarm(body.id) else [], "発見済み天体（%d件）")
	_update_moon_view_button(body)

func _active_mission_for(id: String):
	return Missions.find_active(id)

## 金属・レアメタルはEUとは独立した資源（Colonies.monthly_tick()がbody.metal/rare_metalに書き込む）。
func _update_resources_label(body: Dictionary) -> void:
	if not body.has("metal") and not body.has("rare_metal"):
		resources_label.visible = false
		return
	resources_label.visible = true
	resources_label.text = "資源：金属+%d・レア+%d／月" % [int(body.get("metal", 0)), int(body.get("rare_metal", 0))]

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

func _update_action_button(body: Dictionary) -> void:
	var mission = _active_mission_for(body.id)
	if mission != null:
		var kind_label: String = "調査船" if mission.kind == "survey" else "菌の輸送"
		action_button.text = "%s移動中（残り%d日）" % [kind_label, mission.days_left]
		action_button.disabled = true
		action_button.visible = true
		return

	action_button.disabled = false
	if Bodies.is_swarm(body.id):
		action_button.text = "調査船を送る・新規発見（%d EU・%d日）" % [
			int(Missions.SURVEY_COST), Missions.calc_travel_days(Bodies.get_orbit_months(body))
		]
		action_button.visible = true
		_bind_action(request_survey)
		return

	# has_moons=trueの惑星本体（木星等）も、大気圏内の浮遊菌糸拠点として派遣対象にできる
	# （固体面が無いだけで、衛星ビューでの個別開拓と並行して運用可能。衛星ビューへの導線は
	# _update_moon_view_button()が別途出す）。
	if not body.get("explored", true):
		action_button.text = "調査船を送る（%d EU・%d日）" % [
			int(Missions.SURVEY_COST), Missions.calc_travel_days(Bodies.get_orbit_months(body))
		]
		action_button.visible = true
		_bind_action(request_survey)
	elif not Bodies.COLONIZED_STATUSES.has(body.status):
		action_button.text = "菌を送る（1株あたり%d EU・%d日）" % [
			int(Missions.DISPATCH_COST), Missions.calc_travel_days(Bodies.get_orbit_months(body))
		]
		action_button.visible = true
		_bind_action(request_dispatch)
	else:
		# 定着済みでも、別株の追加や既存株の増強のために引き続き派遣できる
		action_button.text = "増援を送る（1株あたり%d EU・%d日）" % [
			int(Missions.DISPATCH_COST), Missions.calc_travel_days(Bodies.get_orbit_months(body))
		]
		action_button.visible = true
		_bind_action(request_dispatch)

const AXIS_ORDER := ["temp", "pressure", "gravity", "radiation", "acid"]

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
	for axis in AXIS_ORDER:
		if not axes.has(axis):
			continue
		var label := Label.new()
		label.text = Bodies.axis_label(axis, int(axes[axis]), body.get("atmosphere_type", ""), body.get("thermal_leaning", ""))
		env_section.add_child(label)

	# 複数株が同居しうるため、天体単位の単一適合率ではなく株ごとの内訳をテーブルで表示する
	# （文章の繰り返しをやめて列を揃えることで、パネル幅を圧迫しないようにする）
	var species_status: Array = body.get("species_status", [])
	if not species_status.is_empty():
		var colony_header := Label.new()
		colony_header.text = "コロニー内訳"
		colony_header.add_theme_font_size_override("font_size", 13)
		env_section.add_child(colony_header)
		env_section.add_child(_build_colony_table(species_status))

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
var _geodesic_button: LinkButton = null
var _cosmo_shell_button: LinkButton = null
var _facility_buttons: Dictionary = {}  # facility_key -> LinkButton
var _migrate_button: LinkButton = null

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

		_habitation_status_label = Label.new()
		habitation_section.add_child(_habitation_status_label)
		_habitation_area_label = Label.new()
		habitation_section.add_child(_habitation_area_label)
		_habitation_population_label = Label.new()
		habitation_section.add_child(_habitation_population_label)
		_habitation_stability_label = Label.new()
		habitation_section.add_child(_habitation_stability_label)
		_habitation_pollution_label = Label.new()
		habitation_section.add_child(_habitation_pollution_label)

		_geodesic_button = UiStyle.make_link("")
		habitation_section.add_child(_geodesic_button)
		_cosmo_shell_button = UiStyle.make_link("")
		habitation_section.add_child(_cosmo_shell_button)
		for facility_key in Habitation.FACILITIES:
			var btn := UiStyle.make_link("")
			habitation_section.add_child(btn)
			_facility_buttons[facility_key] = btn
		_migrate_button = UiStyle.make_link("")
		habitation_section.add_child(_migrate_button)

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

	## コスモシェルが既にあればジオデシック・コスモシェルどちらも今更建てる意味が無いため隠す。
	var show_shell_buttons: bool = not zone.cosmo_shell
	_update_habitation_button(_geodesic_button, "ジオデシックドームを建設", Habitation.GEODESIC_COST,
		Habitation.can_build_geodesic(body_id), show_shell_buttons,
		func(): Habitation.build_geodesic(body_id))
	_update_habitation_button(_cosmo_shell_button, "コスモシェルを建設", Habitation.COSMO_SHELL_COST,
		Habitation.can_build_cosmo_shell(body_id), show_shell_buttons,
		func(): Habitation.build_cosmo_shell(body_id))

	for facility_key in Habitation.FACILITIES:
		var spec: Dictionary = Habitation.FACILITIES[facility_key]
		var btn: LinkButton = _facility_buttons[facility_key]
		_update_habitation_button(btn, spec.label, spec.cost, Habitation.can_build(body_id, facility_key), true,
			func(): Habitation.build(body_id, facility_key))

	_update_habitation_button(_migrate_button, "移民船を送る", Missions.MIGRATE_COST,
		Habitation.can_migrate(body_id), true,
		func(): Missions.start_migration(body))

func _update_habitation_button(btn: LinkButton, label: String, cost: float, enabled: bool,
		should_show: bool, action: Callable) -> void:
	btn.visible = should_show
	if not should_show:
		return
	btn.text = "%s（%d EU）" % [label, int(cost)]
	btn.disabled = not enabled
	for connection in btn.pressed.get_connections():
		btn.pressed.disconnect(connection.callable)
	btn.pressed.connect(action)

func _clear_container(container: VBoxContainer) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

## _process()からの定期refresh()（0.3秒おき、main.gd参照）のたびにボタンを
## 破棄→再作成していると、クリックのpress〜release の間にたまたま再作成が挟まった場合
## リリースイベントの受け手が消えてしまい「押したのに反応しない」状態になる。
## 生成は初回だけにし、以降はテキスト・バインドの更新のみで済ませることでこれを避ける。
var _moon_view_button: LinkButton = null

func _update_moon_view_button(body: Dictionary) -> void:
	if not body.get("has_moons", false):
		moons_list.visible = false
		return

	moons_list.visible = true
	if _moon_view_button == null:
		_moon_view_button = UiStyle.make_link("")
		moons_list.add_child(_moon_view_button)

	var planet_id: String = body.id
	_moon_view_button.text = "衛星ビューを見る（%d件）→" % body.get("moons", []).size()
	for connection in _moon_view_button.pressed.get_connections():
		_moon_view_button.pressed.disconnect(connection.callable)
	_moon_view_button.pressed.connect(func(): request_moon_view.emit(planet_id))

## discovered_list（群の発見リスト）を描画する。_update_moon_view_button()と同じ理由で、
## 行（ボタン含む）は初回だけ作り、以降は中身の更新のみにして定期refresh()によるクリック
## 取りこぼしを防ぐ。行の種別（移動中/増援/調査/派遣）が変わった時だけ末尾ウィジェットを
## 作り直す（種別が同じなら文言変更すら発生しないボタン群のため、実質ほぼ再生成されない）。
var _discovered_header: Label = null
var _discovered_rows: Dictionary = {}  # item_id -> {row, label, trailing, kind}

func _render_list(items: Array, header_format: String) -> void:
	discovered_list.visible = not items.is_empty()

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
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		discovered_list.add_child(row)
		entry = {"row": row, "label": label, "trailing": null, "kind": ""}
		_discovered_rows[item.id] = entry

	var comp_text: String = Bodies.composition_text(item.get("composition", ""))
	entry.label.text = "%s -- %s" % [item.name, comp_text] if comp_text != "" else item.name

	var kind: String = _discovered_row_kind(item)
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
			var btn := UiStyle.make_link("増援を送る")
			btn.pressed.connect(func(): request_dispatch.emit(item))
			return btn
		"survey":
			var btn := UiStyle.make_link("調査船を送る")
			btn.pressed.connect(func(): request_survey.emit(item))
			return btn
		_:
			var btn := UiStyle.make_link("菌を送る")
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

## 現在表示中の天体、またはその衛星/発見済み天体のいずれかが対象なら再描画が必要
func is_relevant(id: String) -> bool:
	if is_showing(id):
		return true
	for m in _current_body.get("moons", []):
		if m.id == id:
			return true
	for d in _current_body.get("discovered", []):
		if d.id == id:
			return true
	return false
