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
	info_label.text = body.info

	_update_env_section(body)
	_update_terraform_section(body)
	_update_action_button(body)
	_render_list(discovered_list, body.get("discovered", []) if Bodies.is_swarm(body.id) else [],
		"発見済み天体（%d件）")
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

func _clear_container(container: VBoxContainer) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _update_moon_view_button(body: Dictionary) -> void:
	for child in moons_list.get_children():
		moons_list.remove_child(child)
		child.queue_free()

	if not body.get("has_moons", false):
		moons_list.visible = false
		return

	moons_list.visible = true
	var moon_count: int = body.get("moons", []).size()
	var planet_id: String = body.id
	var button := UiStyle.make_link("衛星ビューを見る（%d件）→" % moon_count)
	button.pressed.connect(func(): request_moon_view.emit(planet_id))
	moons_list.add_child(button)

## discovered_list（群の発見リスト）を描画する。
func _render_list(container: VBoxContainer, items: Array, header_format: String) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

	if items.is_empty():
		container.visible = false
		return

	container.visible = true
	var header := Label.new()
	header.text = header_format % items.size()
	header.add_theme_font_size_override("font_size", 13)
	container.add_child(header)

	for item in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var label := Label.new()
		var comp_text: String = Bodies.composition_text(item.get("composition", ""))
		label.text = "%s -- %s" % [item.name, comp_text] if comp_text != "" else item.name
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)

		var mission = _active_mission_for(item.id)
		if mission != null:
			var status_label2 := Label.new()
			status_label2.text = "移動中(残%d日)" % mission.days_left
			row.add_child(status_label2)
		elif Bodies.COLONIZED_STATUSES.has(item.status):
			var reinforce_btn := UiStyle.make_link("増援を送る")
			reinforce_btn.pressed.connect(func(): request_dispatch.emit(item))
			row.add_child(reinforce_btn)
		elif not item.get("explored", true):
			var survey_btn := UiStyle.make_link("調査船を送る")
			survey_btn.pressed.connect(func(): request_survey.emit(item))
			row.add_child(survey_btn)
		else:
			var dispatch_btn := UiStyle.make_link("菌を送る")
			dispatch_btn.pressed.connect(func(): request_dispatch.emit(item))
			row.add_child(dispatch_btn)

		container.add_child(row)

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
