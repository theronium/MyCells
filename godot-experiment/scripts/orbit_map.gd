extends Node2D

## design/ui.md 恒星系マップ相当。太陽軸基準の同心円リング＋演出的公転。
## 地球（chronos）の公転を基準クロックとし、既定で3分=1か月（360/12度）で進む。
## 速度倍率・ドラッグパン・ホイールズーム・トロヤ群(L4/L5)・惑星ビュー(衛星)に対応。
## 恒星系マップと衛星マップは同一の描画ロジックを再利用する（ui.md「衛星を持つ天体のビュー切り替え」）。

signal body_selected(body: Dictionary)
signal date_changed(year: int, month: int, day: int)
signal view_changed(view_label: String, is_moon_view: bool)

const RING_COLOR := Color(0.918, 0.906, 0.961, 0.08)
const SUN_COLOR := Color(0.890, 0.635, 0.302)
const PLANET_CORE_COLOR := Color(0.290, 0.671, 0.620)
const BASE_MONTH_DURATION := 180.0  # 秒。等速(x1)時に1か月分進むのにかかる実時間
const DAYS_PER_MONTH := 30
const MONTHS_PER_YEAR := 12
const BASE_DAY_DURATION := BASE_MONTH_DURATION / float(DAYS_PER_MONTH)
const TROJAN_OFFSET_DEG := 60.0  # 太陽・惑星・L4(またはL5)が正三角形を保つオフセット角
const DRAG_THRESHOLD := 6.0
const ZOOM_MIN := 0.5
const ZOOM_MAX := 2.5
const ZOOM_STEP := 0.1
const CLICK_RADIUS := 22.0

var speed_multiplier: float = 1.0
var pan_offset: Vector2 = Vector2.ZERO
var zoom_level: float = 1.0

var _orbiter_nodes: Array = []  # [{node: Node2D, speed: float, radius: float}]
var _dots: Array = []           # [{body: Dictionary, dot: Node2D, orbiter: Node2D}] クリック・ラベル対象
var _belt_decor: Array = []     # 小惑星帯の非インタラクティブな装飾ドット（静止）
var _selected_id: String = ""
var _base_center: Vector2 = Vector2.ZERO
var _day_progress: float = 0.0
var _last_day: int = -1
var _center_is_planet: bool = false

var _dragging: bool = false
var _drag_start_screen: Vector2 = Vector2.ZERO
var _pan_start: Vector2 = Vector2.ZERO

var _ship_markers: Dictionary = {}  # mission uid -> Node2D

func _ready() -> void:
	show_system_view()

func _process(delta: float) -> void:
	var scaled_delta: float = delta * speed_multiplier

	_day_progress += scaled_delta / BASE_DAY_DURATION
	var new_day: int = int(_day_progress)
	var advanced := false
	# 高速倍率では1フレームで複数日経過しうるため、取りこぼさないよう1日ずつ処理する
	while _last_day < new_day:
		_last_day += 1
		var month_index: int = _last_day / DAYS_PER_MONTH
		var day_of_month: int = _last_day % DAYS_PER_MONTH + 1
		var year: int = month_index / MONTHS_PER_YEAR + 1
		var month_of_year: int = month_index % MONTHS_PER_YEAR + 1
		Missions.tick_day()
		if day_of_month == 1:
			Colonies.monthly_tick()
			Economy.monthly_tick()
		if _last_day == new_day:
			date_changed.emit(year, month_of_year, day_of_month)
		advanced = true

	for orb in _orbiter_nodes:
		orb.node.rotation += scaled_delta * orb.speed
	for entry in _dots:
		entry.dot.rotation = -entry.orbiter.rotation
	_update_ships()
	# 残り日数・調査中バッジなどミッション進行に伴う見た目は、日付が進んだフレームでのみ再計算する
	if advanced:
		_refresh_all_dot_visuals()
	queue_redraw()

## ---- ビュー管理 ----

var _return_to_id: String = ""  # 衛星ビューから戻った時に再選択する天体id

func show_system_view() -> void:
	_clear_view()
	_center_is_planet = false
	for body in Bodies.BODIES:
		_add_body(body)
	print("[orbit_map] system view ready. dots=", _dots.size())
	view_changed.emit("太陽系マップ", false)
	if _return_to_id != "":
		select_body(_return_to_id)
		_return_to_id = ""
	else:
		select_first()
	queue_redraw()

func show_moon_view(planet_id: String) -> void:
	var planet: Dictionary = Bodies.find_body(planet_id)
	if planet.is_empty() or not planet.get("has_moons", false):
		return
	_clear_view()
	_center_is_planet = true
	_return_to_id = planet_id
	var layout: Dictionary = Bodies.MOON_LAYOUT.get(planet_id, {})
	var i := 0
	for moon in planet.get("moons", []):
		var lay: Dictionary = layout.get(moon.id, {"orbit_radius": 60.0 + i * 40.0, "orbit_months": 1.0 + i * 2.0})
		_add_body(moon, lay.orbit_radius, lay.orbit_months)
		i += 1
	print("[orbit_map] moon view (", planet_id, ") ready. dots=", _dots.size())
	select_first()
	view_changed.emit("%s圏" % planet.name, true)
	queue_redraw()

func _clear_view() -> void:
	for orb in _orbiter_nodes:
		orb.node.queue_free()
	_orbiter_nodes.clear()
	_dots.clear()
	_belt_decor.clear()
	for uid in _ship_markers.keys():
		_ship_markers[uid].queue_free()
	_ship_markers.clear()

func _find_dot_for(id: String) -> Node2D:
	for entry in _dots:
		if entry.body.id == id:
			return entry.dot
	var body: Dictionary = Bodies.find_body(id)
	if body.has("host_id"):
		return _find_dot_for(body.host_id)
	return null

func _update_ships() -> void:
	var seen_uids: Dictionary = {}
	var origin_dot: Node2D = _find_dot_for("chronos")
	if origin_dot == null:
		return
	for m in Missions.active:
		var dest_dot: Node2D = _find_dot_for(m.target_id)
		if dest_dot == null:
			continue
		seen_uids[m.uid] = true
		var progress: float = clamp(1.0 - float(m.days_left) / float(max(m.total_days, 1)), 0.0, 1.0)
		var pos: Vector2 = origin_dot.global_position.lerp(dest_dot.global_position, progress)

		if not _ship_markers.has(m.uid):
			var marker := Node2D.new()
			marker.set_script(load("res://scripts/ship_marker.gd"))
			add_child(marker)
			_ship_markers[m.uid] = marker
		_ship_markers[m.uid].global_position = pos

	for uid in _ship_markers.keys().duplicate():
		if not seen_uids.has(uid):
			_ship_markers[uid].queue_free()
			_ship_markers.erase(uid)

func _draw() -> void:
	draw_circle(Vector2.ZERO, 16.0, PLANET_CORE_COLOR if _center_is_planet else SUN_COLOR)
	for orb in _orbiter_nodes:
		draw_arc(Vector2.ZERO, orb.radius, 0.0, TAU, 64, RING_COLOR, 1.0)
	for p in _belt_decor:
		draw_circle(p, 1.5, Color(0.561, 0.545, 0.659, 0.5))

func _add_body(body: Dictionary, radius_override: float = -1.0, months_override: float = -1.0) -> void:
	var radius: float = radius_override if radius_override > 0.0 else float(body.orbit_radius)
	var months: float = months_override if months_override > 0.0 else float(body.orbit_months)

	var orbiter := Node2D.new()
	orbiter.name = "Orbiter_%s" % body.id
	orbiter.rotation = randf() * TAU
	add_child(orbiter)

	# 地球=12か月を基準にした公転速度。地球は必ず360/12度＝1か月ぴったりで進む
	var speed: float = TAU / (months * BASE_MONTH_DURATION)
	_orbiter_nodes.append({"node": orbiter, "speed": speed, "radius": radius})

	var is_belt: bool = body.get("kind", "") == "belt"
	var dot := _make_dot(body, orbiter, Vector2(0, -radius), is_belt)
	_dots.append({"body": body, "dot": dot, "orbiter": orbiter})

	if is_belt:
		for i in range(24):
			var ang: float = (TAU / 24.0) * i + randf_range(-0.05, 0.05)
			_belt_decor.append(Vector2(0, -radius).rotated(ang))

	if body.get("has_trojans", false):
		var trojan_body: Dictionary = Bodies.TROJAN_BODIES.get(body.id, {})
		if not trojan_body.is_empty():
			for offset_deg in [TROJAN_OFFSET_DEG, -TROJAN_OFFSET_DEG]:
				var offset_pos: Vector2 = Vector2(0, -radius).rotated(deg_to_rad(offset_deg))
				var tdot := _make_dot(trojan_body, orbiter, offset_pos, true)
				_dots.append({"body": trojan_body, "dot": tdot, "orbiter": orbiter})

func _make_dot(body: Dictionary, orbiter: Node2D, local_pos: Vector2, is_trojan: bool) -> Node2D:
	var dot := Node2D.new()
	dot.set_script(load("res://scripts/planet_dot.gd"))
	dot.name = "Dot_%s_%d" % [body.id, orbiter.get_child_count()]
	dot.position = local_pos
	dot.is_trojan = is_trojan
	if is_trojan:
		dot.dot_radius = 5.0
	_apply_dot_visual(dot, body)
	orbiter.add_child(dot)
	return dot

## 色・破線・バッジをまとめて再計算する。生成時と_refresh_all_dot_visuals()の両方から呼ばれる。
func _apply_dot_visual(dot: Node2D, body: Dictionary) -> void:
	var mission = Missions.find_active(body.id)
	dot.dot_color = Bodies.STATUS_COLOR.get(body.status, Color.GRAY)
	# ミッション進行中（調査船・輸送船が移動中）は破線表示にして「未確定・進行中」を伝える
	dot.dashed = dot.is_trojan or (body.status == "speculative") or (mission != null)
	_apply_badges(dot, body, mission)

func _refresh_all_dot_visuals() -> void:
	for entry in _dots:
		_apply_dot_visual(entry.dot, entry.body)

func _apply_badges(dot: Node2D, body: Dictionary, mission = null) -> void:
	var deficit: bool = body.eu != null and body.eu < 0
	# 調査ミッションが進行中の間は「未調査❓」を出さない（既に調査に向かっているため）
	var unexplored: bool = not body.get("explored", true) and mission == null
	# 未調査でも／未定着でもない「調査済・未定着」だけに🔍を出す（群自体・定着済天体・
	# has_moons=trueの集約ノード＝木星本体のような「個別には定着できない天体」は対象外）
	var surveyed: bool = body.get("explored", true) and mission == null \
		and not Bodies.is_swarm(body.id) and not body.get("has_moons", false) \
		and not Bodies.COLONIZED_STATUSES.has(body.status)
	dot.set_badges(body.get("purpose", ""), deficit, body.get("has_moons", false), unexplored, surveyed)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = false
				_drag_start_screen = event.position
				_pan_start = pan_offset
			else:
				if not _dragging:
					_handle_click(event.global_position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_set_zoom(zoom_level + ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_set_zoom(zoom_level - ZOOM_STEP)
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var drag_delta: Vector2 = event.position - _drag_start_screen
			if drag_delta.length() > DRAG_THRESHOLD and not _dragging:
				_dragging = true
			if _dragging:
				pan_offset = _pan_start + drag_delta
				_apply_position()

func _handle_click(world_click: Vector2) -> void:
	var closest_id := ""
	var closest_dist: float = CLICK_RADIUS * zoom_level
	for entry in _dots:
		var dist: float = entry.dot.global_position.distance_to(world_click)
		if dist < closest_dist:
			closest_dist = dist
			closest_id = entry.body.id
	if closest_id != "":
		select_body(closest_id)

func _set_zoom(value: float) -> void:
	zoom_level = clamp(value, ZOOM_MIN, ZOOM_MAX)
	scale = Vector2(zoom_level, zoom_level)

func set_base_center(center: Vector2) -> void:
	_base_center = center
	_apply_position()

func _apply_position() -> void:
	position = _base_center + pan_offset

func set_speed_multiplier(value: float) -> void:
	speed_multiplier = value

func select_body(id: String) -> void:
	_selected_id = id
	var emitted := false
	for entry in _dots:
		var matches: bool = entry.body.id == id
		entry.dot.set_selected(matches)
		if matches and not emitted:
			body_selected.emit(entry.body)
			emitted = true
	# idが今のビューに存在しない（例：セーブ時は衛星ビューだったが、ロードは常に太陽系
	# マップから始まる）場合は先頭天体にフォールバックする。何も選ばれず詳細パネルが
	# 古いままになるのを防ぐため。
	if not emitted:
		select_first()

func select_first() -> void:
	if _dots.size() > 0:
		select_body(_dots[0].body.id)

func get_dots() -> Array:
	return _dots

## save_system.gd用（main.gd経由）。現在選択中の天体id。
func get_selected_id() -> String:
	return _selected_id

## ロード直後、show_system_view()にこのidを選ばせたい場合に呼ぶ
## （_return_to_idの仕組みをそのまま流用する）。
func select_body_after_reload(id: String) -> void:
	_return_to_id = id

## save_system.gd用。経過日数はここ（シーン側）にしか無く、SaveSystem（オートロード）から
## 直接触れないため、main.gdが橋渡しする。
func get_elapsed_days() -> int:
	return _last_day

func set_elapsed_days(days: int) -> void:
	_last_day = days
	_day_progress = float(days)
	var month_index: int = _last_day / DAYS_PER_MONTH
	var day_of_month: int = _last_day % DAYS_PER_MONTH + 1
	var year: int = month_index / MONTHS_PER_YEAR + 1
	var month_of_year: int = month_index % MONTHS_PER_YEAR + 1
	date_changed.emit(year, month_of_year, day_of_month)

func refresh_dot(body_id: String) -> void:
	for entry in _dots:
		if entry.body.id == body_id:
			_apply_dot_visual(entry.dot, entry.body)
