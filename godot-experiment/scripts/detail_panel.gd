extends PanelContainer

## design/ui.md 天体詳細パネル相当（簡略版）。
## 群（小惑星帯・トロヤ群）は常に「調査船を送る（新規発見）」を出し、
## 発見済みの個別天体を一覧表示する。衛星を持つ惑星は「衛星ビューを見る」ボタンで
## メインUIのビュー自体を切り替える（天体クリックへの重ね掛けはしない）。

signal request_survey(body: Dictionary)
signal request_dispatch(body: Dictionary)
signal request_moon_view(planet_id: String)

@onready var title_label: Label = $Margin/RootVBox/Header/Title
@onready var close_button: Button = $Margin/RootVBox/Header/CloseButton
@onready var swarm_back_link: LinkButton = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/SwarmBackLink
@onready var status_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/Status
@onready var eu_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/EU
@onready var resources_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/Resources
@onready var info_label: Label = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/Info
@onready var env_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/EnvSection
@onready var terraform_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/TerraformSection
@onready var habitation_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/HabitationSection
@onready var area_section: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/AreaSection
@onready var action_button: LinkButton = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/Action
@onready var moons_list: VBoxContainer = $Margin/RootVBox/Columns/LeftScroll/LeftColumn/MoonsList
@onready var right_scroll: ScrollContainer = $Margin/RootVBox/Columns/RightScroll
@onready var discovered_list: VBoxContainer = $Margin/RootVBox/Columns/RightScroll/DiscoveredList
@onready var area_popup: PopupPanel = $AreaPopup
@onready var area_popup_title: Label = $AreaPopup/Margin/VBox/Header/Title
@onready var area_popup_close: Button = $AreaPopup/Margin/VBox/Header/CloseButton
@onready var area_popup_status: Label = $AreaPopup/Margin/VBox/Status
@onready var area_popup_action_slot: VBoxContainer = $AreaPopup/Margin/VBox/ActionSlot

func _ready() -> void:
	UiStyle.style_link(action_button)
	close_button.pressed.connect(func(): visible = false)
	area_popup.wrap_controls = true
	area_popup_close.pressed.connect(area_popup.hide)
	UiStyle.style_link(swarm_back_link)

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
	_update_area_section(body)
	_update_action_button(body)
	_update_swarm_back_link(body)
	_render_list(_discovered_items_for(body), "発見済み天体（%d件）")
	_update_moon_view_button(body)

## 群自身を見ていても、群の発見済み天体（一覧の1件）を見ていても、常に同じ一覧を
## 表示する。一覧の「見る」から個別天体に切り替えても一覧自体を手放さないための鍵。
func _discovered_items_for(body: Dictionary) -> Array:
	if Bodies.is_swarm(body.id):
		return body.get("discovered", [])
	var host_id: String = body.get("host_id", "")
	if host_id != "" and Bodies.is_swarm(host_id):
		return Bodies.find_body(host_id).get("discovered", [])
	return []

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
		action_button.text = "発｜調査船を送る・新規発見（%d EU・%d日）" % [
			int(Missions.SURVEY_COST), Missions.calc_travel_days(body)
		]
		action_button.visible = true
		_bind_action(request_survey)
		return

	# has_moons=trueの惑星本体（木星等）も、大気圏内の浮遊菌糸拠点として派遣対象にできる
	# （固体面が無いだけで、衛星ビューでの個別開拓と並行して運用可能。衛星ビューへの導線は
	# _update_moon_view_button()が別途出す）。
	if not body.get("explored", true):
		action_button.text = "調査船を送る（%d EU・%d日）" % [
			int(Missions.SURVEY_COST), Missions.calc_travel_days(body)
		]
		action_button.visible = true
		_bind_action(request_survey)
	elif not Bodies.COLONIZED_STATUSES.has(body.status):
		action_button.text = "菌を送る（1株あたり%d EU・%d日）" % [
			int(Missions.DISPATCH_COST), Missions.calc_travel_days(body)
		]
		action_button.visible = true
		_bind_action(request_dispatch)
	else:
		# 定着済みでも、別株の追加や既存株の増強のために引き続き派遣できる
		action_button.text = "増援を送る（1株あたり%d EU・%d日）" % [
			int(Missions.DISPATCH_COST), Missions.calc_travel_days(body)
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
	var axis_grid := GridContainer.new()
	axis_grid.columns = 2
	axis_grid.add_theme_constant_override("h_separation", 14)
	axis_grid.add_theme_constant_override("v_separation", 2)
	var has_axis_row := false
	for axis in AXIS_ORDER:
		if not axes.has(axis):
			continue
		has_axis_row = true
		var label := Label.new()
		label.text = Bodies.axis_label(axis, int(axes[axis]), body.get("atmosphere_type", ""), body.get("thermal_leaning", ""))
		axis_grid.add_child(label)
	if has_axis_row:
		env_section.add_child(axis_grid)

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

	_migrate_button.text = "移民船を送る（%d EU）" % int(Missions.MIGRATE_COST)
	_migrate_button.disabled = not Habitation.can_migrate(body_id)
	for connection in _migrate_button.pressed.get_connections():
		_migrate_button.pressed.disconnect(connection.callable)
	_migrate_button.pressed.connect(func(): Missions.start_migration(body))

## design/habitation.md「エリア数の算出」。1天体あたり最大20エリア（AREA_COUNT_MAX）を
## 横4列・縦可変のグリッドで表示する。各マスは現在の状態（テラスフィア＋施設稼働／
## テラスフィアのみ／無）を枠色で示し、稼働中の施設があれば短縮した2文字を表示する。
## クリックすると建設用のポップアップを開く（_open_area_popup）。
const AREA_GRID_COLUMNS := 4
const FACILITY_SHORT_LABEL := {
	"habitat": "居住", "farm": "農場", "power_plant": "発電",
	"purifier": "浄化", "stabilizer": "安定", "comm_relay": "通信",
	"shipyard": "造船", "parliament": "議会",
}
const AREA_CELL_COLOR := {
	"active": Color(0.290, 0.671, 0.620),      # テラスフィア＋施設稼働
	"terasphere": Color(0.890, 0.635, 0.302),  # テラスフィアのみ
	"none": Color(0.361, 0.349, 0.471),        # 無
}

var _area_grid: GridContainer = null
var _area_cosmo_shell_button: LinkButton = null
var _area_cell_buttons: Array = []  # index -> Button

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

		_area_grid = GridContainer.new()
		_area_grid.columns = AREA_GRID_COLUMNS
		_area_grid.add_theme_constant_override("h_separation", 6)
		_area_grid.add_theme_constant_override("v_separation", 6)
		area_section.add_child(_area_grid)

	var body_id: String = body.id
	var zone: Dictionary = Habitation.get_zone(body_id)

	_area_cosmo_shell_button.visible = not zone.cosmo_shell
	if not zone.cosmo_shell:
		_area_cosmo_shell_button.text = "コスモシェルを建設（%d EU）" % int(Habitation.cosmo_shell_cost(body_id))
		_area_cosmo_shell_button.disabled = not Habitation.can_build_cosmo_shell(body_id)
		for connection in _area_cosmo_shell_button.pressed.get_connections():
			_area_cosmo_shell_button.pressed.disconnect(connection.callable)
		_area_cosmo_shell_button.pressed.connect(func():
			Habitation.build_cosmo_shell(body_id)
			refresh()
		)

	while _area_cell_buttons.size() < zone.areas.size():
		var cell := Button.new()
		cell.custom_minimum_size = Vector2(56, 40)
		_area_grid.add_child(cell)
		_area_cell_buttons.append(cell)

	for i in range(zone.areas.size()):
		_style_area_cell(_area_cell_buttons[i], body_id, i)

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
	if area.facility != "":
		return "active"
	if Habitation.area_has_terasphere(body_id, area_index):
		return "terasphere"
	return "none"

func _style_area_cell(cell: Button, body_id: String, area_index: int) -> void:
	_bind_area_cell(cell, body_id, area_index)
	var zone: Dictionary = Habitation.get_zone(body_id)
	var area: Dictionary = zone.areas[area_index]
	var state: String = _area_state(body_id, area_index)
	cell.text = FACILITY_SHORT_LABEL.get(area.facility, "")

	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.051, 0.055, 0.122, 0.6)
	box.border_color = AREA_CELL_COLOR[state]
	box.set_border_width_all(2)
	box.set_corner_radius_all(4)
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
	match state:
		"active":
			area_popup_status.text = "テラスフィア環境／施設：%s" % Habitation.FACILITIES[area.facility].label
		"terasphere":
			area_popup_status.text = "テラスフィア環境／施設：なし"
		_:
			area_popup_status.text = "テラスフィアではない環境"

	for child in area_popup_action_slot.get_children():
		area_popup_action_slot.remove_child(child)
		child.queue_free()

	if not Habitation.area_has_terasphere(body_id, area_index):
		var geo_btn := UiStyle.make_link("ジオデシックドームを建設（%d EU）" % int(Habitation.GEODESIC_COST))
		geo_btn.disabled = not Habitation.can_build_geodesic_at(body_id, area_index)
		geo_btn.pressed.connect(func():
			Habitation.build_geodesic_at(body_id, area_index)
			refresh()
			_open_area_popup(body_id, area_index)
		)
		area_popup_action_slot.add_child(geo_btn)
	elif area.facility == "":
		for facility_key in Habitation.FACILITIES:
			var spec: Dictionary = Habitation.FACILITIES[facility_key]
			var btn := UiStyle.make_link("%sを建設（%d EU）" % [spec.label, int(spec.cost)])
			btn.disabled = not Habitation.can_build_at(body_id, area_index, facility_key)
			btn.pressed.connect(func():
				Habitation.build_at(body_id, area_index, facility_key)
				refresh()
				_open_area_popup(body_id, area_index)
			)
			area_popup_action_slot.add_child(btn)

	area_popup.reset_size()
	area_popup.popup_centered()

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
