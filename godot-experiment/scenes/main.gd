extends Control

@onready var orbit_map: Node2D = $VBoxRoot/Body/Stage/OrbitMap
@onready var detail_panel: PanelContainer = $VBoxRoot/Body/DetailPanel
@onready var month_label: Label = $VBoxRoot/HUD/HBox/MonthLabel
@onready var overlay = $Overlay

@onready var _speed_buttons: Dictionary = {
	1.0: $VBoxRoot/HUD/HBox/Speed1,
	10.0: $VBoxRoot/HUD/HBox/Speed10,
	50.0: $VBoxRoot/HUD/HBox/Speed50,
	100.0: $VBoxRoot/HUD/HBox/Speed100,
	200.0: $VBoxRoot/HUD/HBox/Speed200,
}

@onready var _tech_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/TechButton
@onready var _species_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/SpeciesButton
@onready var _survey_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/SurveyButton
@onready var _economy_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/EconomyButton
@onready var _help_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/HelpButton
@onready var _view_label: Label = $VBoxRoot/MenuBar/MenuHBox/ViewLabel
@onready var _back_button: LinkButton = $VBoxRoot/MenuBar/MenuHBox/BackButton

var _pending_dispatch_body: Dictionary = {}

func _ready() -> void:
	for link in [_tech_button, _species_button, _survey_button, _economy_button, _help_button, _back_button]:
		UiStyle.style_link(link)

	orbit_map.body_selected.connect(_on_body_selected)
	orbit_map.date_changed.connect(_on_date_changed)
	orbit_map.view_changed.connect(_on_view_changed)
	orbit_map.select_first()

	for speed_value in _speed_buttons.keys():
		var button: Button = _speed_buttons[speed_value]
		button.pressed.connect(_on_speed_pressed.bind(speed_value))

	_tech_button.pressed.connect(overlay.show_tech_tree_stub)
	_species_button.pressed.connect(overlay.show_species)
	_survey_button.pressed.connect(overlay.show_survey)
	_economy_button.pressed.connect(overlay.show_economy)
	_help_button.pressed.connect(overlay.show_help)
	_back_button.pressed.connect(orbit_map.show_system_view)

	detail_panel.request_survey.connect(_on_request_survey)
	detail_panel.request_dispatch.connect(_on_request_dispatch)
	detail_panel.request_moon_view.connect(_on_request_moon_view)
	overlay.species_picked.connect(_on_species_picked)

	Missions.mission_completed.connect(_on_mission_completed)

func _on_body_selected(body: Dictionary) -> void:
	detail_panel.show_body(body)

func _on_date_changed(year: int, month: int, day: int) -> void:
	month_label.text = "%d年%d月%d日目" % [year, month, day]

func _on_view_changed(view_label: String, is_moon_view: bool) -> void:
	_view_label.text = view_label
	_back_button.visible = is_moon_view

func _on_request_moon_view(planet_id: String) -> void:
	orbit_map.show_moon_view(planet_id)

func _on_speed_pressed(speed_value: float) -> void:
	orbit_map.set_speed_multiplier(speed_value)
	for value in _speed_buttons.keys():
		_speed_buttons[value].button_pressed = (value == speed_value)

func _on_request_survey(body: Dictionary) -> void:
	if Missions.start_survey(body):
		detail_panel.show_body(body)
	else:
		print("[main] EU不足で調査船を送れませんでした: ", body.name)

func _on_request_dispatch(body: Dictionary) -> void:
	_pending_dispatch_body = body
	overlay.show_species_picker(body)

func _on_species_picked(key: String, label: String) -> void:
	if _pending_dispatch_body.is_empty():
		return
	if Missions.start_dispatch(_pending_dispatch_body, key, label):
		detail_panel.show_body(_pending_dispatch_body)
	else:
		print("[main] EU不足で菌を送れませんでした: ", _pending_dispatch_body.name)
	_pending_dispatch_body = {}

func _on_mission_completed(target_id: String, kind: String, species_key: String) -> void:
	if kind == "survey":
		if Bodies.is_swarm(target_id):
			Bodies.discover_new_body(target_id)
		else:
			Bodies.mark_explored(target_id)
	elif kind == "dispatch":
		var label: String = species_key
		for strain in Strains.BASE_STRAINS:
			if strain.key == species_key:
				label = strain.label
		Bodies.mark_colonized(target_id, label)

	orbit_map.refresh_dot(target_id)
	if detail_panel.is_relevant(target_id):
		detail_panel.refresh()
