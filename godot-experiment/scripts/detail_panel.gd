extends PanelContainer

## design/ui.md 天体詳細パネル相当（簡略版）。
## 群（小惑星帯・トロヤ群）は常に「調査船を送る（新規発見）」を出し、
## 発見済みの個別天体を一覧表示する。衛星を持つ惑星は「衛星ビューを見る」ボタンで
## メインUIのビュー自体を切り替える（天体クリックへの重ね掛けはしない）。

signal request_survey(body: Dictionary)
signal request_dispatch(body: Dictionary)
signal request_moon_view(planet_id: String)

@onready var title_label: Label = $Margin/VBox/Title
@onready var status_label: Label = $Margin/VBox/Status
@onready var eu_label: Label = $Margin/VBox/EU
@onready var info_label: Label = $Margin/VBox/Info
@onready var action_button: LinkButton = $Margin/VBox/Action
@onready var discovered_list: VBoxContainer = $Margin/VBox/DiscoveredList
@onready var moons_list: VBoxContainer = $Margin/VBox/MoonsList

func _ready() -> void:
	UiStyle.style_link(action_button)

const STATUS_TEXT := {
	"healthy": "定常稼働",
	"warning": "警告",
	"origin": "起点・安定",
	"speculative": "投機的",
	"uncolonized": "未到達",
	"info": "情報",
}
const COLONIZED_STATUSES := ["healthy", "warning", "origin"]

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
	info_label.text = body.info

	_update_action_button(body)
	_render_list(discovered_list, body.get("discovered", []) if Bodies.is_swarm(body.id) else [],
		"発見済み天体（%d件）")
	_update_moon_view_button(body)

func _active_mission_for(id: String):
	for m in Missions.active:
		if m.target_id == id:
			return m
	return null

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

	if body.get("has_moons", false):
		# 惑星本体（固体面なし等）は調査/派遣の対象にしない。操作は衛星側で行う
		action_button.visible = false
		return

	if not body.get("explored", true):
		action_button.text = "調査船を送る（%d EU・%d日）" % [
			int(Missions.SURVEY_COST), Missions.calc_travel_days(Bodies.get_orbit_months(body))
		]
		action_button.visible = true
		_bind_action(request_survey)
	elif not COLONIZED_STATUSES.has(body.status):
		action_button.text = "菌を送る（%d EU・%d日）" % [
			int(Missions.DISPATCH_COST), Missions.calc_travel_days(Bodies.get_orbit_months(body))
		]
		action_button.visible = true
		_bind_action(request_dispatch)
	else:
		action_button.visible = false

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
		elif COLONIZED_STATUSES.has(item.status):
			var done_label := Label.new()
			done_label.text = "定着済"
			row.add_child(done_label)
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
