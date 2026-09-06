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
## 天体ドットの丸置き換えグリフ（Material Symbols "Filled"、fonts/material_symbols_ui.ttf、
## icons/README.md参照）。土星だけplanet（輪1本）、それ以外の通常惑星はpublic（globe系）、
## 衛星ビュー中の全衛星はdark_mode（三日月）。複数のglobe/moon系候補を比較した結果、
## 直径14〜18px程度のドットでは字面の差が読み取れずカテゴリごとに1種類へ絞った方が
## 視認性が高いと判断（会話ログ参照）。
const UI_ICON_FONT := preload("res://fonts/material_symbols_ui.ttf")
const SUNNY_ICON := ""  # Material Symbols "brightness_7"
const PLANET_ICON := ""  # Material Symbols "planet"
const GLOBE_ICON := ""   # Material Symbols "public"
const MOON_ICON := ""    # Material Symbols "dark_mode"
const ROCK_ICON := ""    # Material Symbols "change_history"（不定形の岩っぽさを出すため三角形を使う）
## スノーライン（environment.md「組成」の境界の目安、火星〜小惑星帯の間）を破線円で表示する。
## 恒星系マップ専用の描画で、天体ではないので_dots/_orbiter_nodesには参加しない。
## 半径そのものはBodies.SNOW_LINE_RADIUS（Compat側の菌強化Lv3ボーナス判定と共有するため
## データ層に置いてある）を参照する。
const SNOW_LINE_COLOR := Color(0.475, 0.745, 0.929, 0.45)
const SNOW_LINE_DASH_DEG := 6.0
const SNOW_LINE_GAP_DEG := 4.0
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
## 馬蹄型軌道ペア（Bodies.HORSESHOE_PAIRS）の描画状態。
## [{dot_a, dot_b, radius, amplitude_rad, swap_speed}]
var _horseshoe_entries: Array = []
var _horseshoe_time: float = 0.0
var _selected_id: String = ""
var _base_center: Vector2 = Vector2.ZERO
var _day_progress: float = 0.0
var _last_day: int = -1
var _center_is_planet: bool = false

var _dragging: bool = false
var _drag_start_screen: Vector2 = Vector2.ZERO
var _pan_start: Vector2 = Vector2.ZERO

var _ship_markers: Dictionary = {}  # mission uid -> Node2D
var _event_target_dot: Node2D = null  # events.gd 進行中イベントのtarget_idに対応する点（毎フレーム再描画してパルスさせる）

func _ready() -> void:
	show_system_view()
	Events.event_started.connect(func(_event): _refresh_event_target_marker())
	Events.chain_completed.connect(_refresh_event_target_marker)
	Events.event_completed.connect(_on_event_completed_for_log)
	Habitation.riot_started.connect(_on_riot_started_for_log)
	Colonies.terraform_started.connect(_on_terraform_started_for_log)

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
		Research.tick_day()
		Habitation.tick_day()
		if day_of_month == 1:
			Colonies.monthly_tick()
			## Colonies.monthly_tick()の後・Economy.monthly_tick()の前に置く。Coloniesは
			## body.eu/metal/rare_metalを直接代入（上書き）するため、先に走らせてから
			## Miningが加算する順序にしないと、菌のコロニーがある天体では採掘収入が
			## 消えてしまう（mining.gd _add_income()参照）。Transmutationも同じ理由で
			## Coloniesの直後に置くが、Miningと違いColoniesと同じ天体集合を対象にするため、
			## 上書きではなくbody.eu/metal/rare_metalへの加減算で動く（transmutation.gd参照）。
			Transmutation.monthly_tick()
			Mining.monthly_tick()
			SpaceExpansion.monthly_tick()
			ElementCasting.monthly_tick()
			Economy.monthly_tick()
			Habitation.monthly_tick()
			Federation.monthly_tick()
		if _last_day == new_day:
			date_changed.emit(year, month_of_year, day_of_month)
		advanced = true

	for orb in _orbiter_nodes:
		orb.node.rotation += scaled_delta * orb.speed
	for entry in _dots:
		entry.dot.rotation = -entry.orbiter.rotation
	_horseshoe_time += scaled_delta
	for hp in _horseshoe_entries:
		var sep: float = hp.amplitude_rad * sin(_horseshoe_time * hp.swap_speed)
		hp.dot_a.position = Vector2(0, -hp.radius).rotated(sep * 0.5)
		hp.dot_b.position = Vector2(0, -hp.radius).rotated(-sep * 0.5)
	_update_ships()
	# 残り日数・調査中バッジなどミッション進行に伴う見た目は、日付が進んだフレームでのみ再計算する
	if advanced:
		_refresh_all_dot_visuals()
	if _event_target_dot != null:
		_event_target_dot.queue_redraw()  # 目標バッジはパルスするので毎フレーム再描画する
	queue_redraw()

## ---- ビュー管理 ----

## 衛星ビュー表示中の中心天体id（_center_is_planetのアイコン判定専用、show_moon_view()参照）。
## 以前はこれをshow_system_view()の再選択にも共用していたが、ユーザー指摘（2026-08-10）：
## 衛星ビューから戻るたびに元の惑星が再選択され詳細パネルが開くのは、行き先がほぼ別天体に
## 変わる（イベント開始時も同様、event_panel.gd event_shown参照）ため邪魔になる。
## ロード直後の選択復元（_reload_select_id）とは別の変数に分離した。
var _moon_view_parent_id: String = ""
## ロード直後にだけ、保存されていた選択天体を再選択するためのid（select_body_after_reload()参照）。
var _reload_select_id: String = ""

func show_system_view() -> void:
	_clear_view()
	_center_is_planet = false
	for body in Bodies.BODIES:
		_add_body(body)
	print("[orbit_map] system view ready. dots=", _dots.size())
	view_changed.emit("太陽系マップ", false)
	# 新規ゲーム・起動直後・衛星ビューから戻った時は何も選択しない（誤って最初の点＝水星に
	# 調査船を送ってしまう事故を防ぐため。衛星ビューから戻った場合を選択無しにする理由は
	# 上記_moon_view_parent_idのコメント参照）。_reload_select_idがある場合（ロード直後）
	# のみ選び直す。
	if _reload_select_id != "":
		select_body(_reload_select_id)
		_reload_select_id = ""
	_refresh_event_target_marker()
	queue_redraw()

func show_moon_view(planet_id: String) -> void:
	var planet: Dictionary = Bodies.find_body(planet_id)
	if planet.is_empty() or not planet.get("has_moons", false):
		return
	_clear_view()
	_center_is_planet = true
	_moon_view_parent_id = planet_id
	var layout: Dictionary = Bodies.MOON_LAYOUT.get(planet_id, {})
	# 馬蹄型軌道ペアの2天体は通常のレイアウトループから除外し、_add_horseshoe_pair()で
	# 専用に描画する（固定半径・固定公転ではなく角度差が振動するため）。
	var pair: Dictionary = Bodies.HORSESHOE_PAIRS.get(planet_id, {})
	var i := 0
	for moon in planet.get("moons", []):
		if not pair.is_empty() and moon.id in [pair.a_id, pair.b_id]:
			continue
		var lay: Dictionary = layout.get(moon.id, {"orbit_radius": 60.0 + i * 40.0, "orbit_months": 1.0 + i * 2.0})
		_add_body(moon, lay.orbit_radius, lay.orbit_months)
		i += 1
	if not pair.is_empty():
		var moon_a: Dictionary = Bodies.find_body(pair.a_id)
		var moon_b: Dictionary = Bodies.find_body(pair.b_id)
		if not moon_a.is_empty() and not moon_b.is_empty():
			_add_horseshoe_pair(moon_a, moon_b, pair)
	## 中心の惑星本体も選択できるようにする（以前は_draw()側の装飾アイコンのみで
	## クリック不能だった）。orbiter無し・selfに直接ぶら下げてVector2.ZERO固定＝
	## 公転させない、という点だけ通常の_add_body()と異なる。他は同じplanet_dot.gd
	## 経由の点なので、選択ハイライト・用途バッジ・赤字バッジ等がそのまま使える。
	## 装飾用アイコンサイズ（旧_draw()の16*2.4）に合わせ、通常の天体(半径7)より大きくする。
	var hub_dot := _make_dot(planet, self, Vector2.ZERO, false)
	hub_dot.dot_radius = 16.0
	_dots.append({"body": planet, "dot": hub_dot, "orbiter": self})
	print("[orbit_map] moon view (", planet_id, ") ready. dots=", _dots.size())
	# show_system_view()と同じ理由（誤操作防止）に加え、衛星ビューに入った直後に
	# 詳細パネルが自動で開いて画面を塞いでしまう問題があったため、ここでも
	# select_first()は呼ばない（未選択のまま表示する）。
	view_changed.emit("%s圏" % planet.name, true)
	_refresh_event_target_marker()
	queue_redraw()

func _clear_view() -> void:
	for orb in _orbiter_nodes:
		orb.node.queue_free()
	_orbiter_nodes.clear()
	## show_moon_view()の中心天体（hub_dot）はorbiter無しでself直下に直接ぶら下がるため、
	## 上のorbiter一括解放だけでは消えない。_dots全体を明示的に解放することで、hub_dotの
	## 有無を問わず確実にクリアする（既にorbiter経由で解放待ちの子にqueue_free()を
	## 重ねて呼んでも無害）。
	for entry in _dots:
		entry.dot.queue_free()
	_dots.clear()
	_belt_decor.clear()
	_horseshoe_entries.clear()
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

## _find_dot_for()と同じ解決規則（今のビューに無ければhost_idを辿る）だが、
## Nodeではなくidを返す。船マーカークリック時、目的地が今のビューに存在しない衛星等でも
## select_body()に渡せるよう（例：太陽系マップで木星の衛星宛の船をクリック→木星を選択）。
func _resolve_visible_id(id: String) -> String:
	for entry in _dots:
		if entry.body.id == id:
			return id
	var body: Dictionary = Bodies.find_body(id)
	if body.has("host_id"):
		return _resolve_visible_id(body.host_id)
	return ""

func _update_ships() -> void:
	var seen_uids: Dictionary = {}
	for m in Missions.active:
		# origin_idはミッションごとに違いうる（habitation.gd「造船所」：目的地に近い
		# 造船所があればそこが出発地になる）。無い場合（旧セーブ等）は地球圏にフォールバック。
		var origin_dot: Node2D = _find_dot_for(m.get("origin_id", "chronos"))
		var dest_dot: Node2D = _find_dot_for(m.target_id)
		if origin_dot == null or dest_dot == null:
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
	## 衛星ビューの中心（惑星本体）は、旧バージョンではここで装飾アイコンとして描くだけ
	## だったが、今はshow_moon_view()で本物のplanet_dot.gd天体として追加しクリック可能に
	## したため、太陽アイコンの描画だけがこの関数に残る。
	if not _center_is_planet:
		var icon_size := 16.0 * 2.4
		var icon_offset := Vector2(-icon_size * 0.5, icon_size * 0.4)
		draw_string(UI_ICON_FONT, icon_offset, SUNNY_ICON, HORIZONTAL_ALIGNMENT_CENTER, -1, icon_size, SUN_COLOR)
	for orb in _orbiter_nodes:
		draw_arc(Vector2.ZERO, orb.radius, 0.0, TAU, 64, RING_COLOR, 1.0)
	# 衛星ビュー（惑星中心）では組成の目安としての意味を持たないため描画しない
	if not _center_is_planet:
		_draw_snow_line()
	for p in _belt_decor:
		draw_circle(p, 1.5, Color(0.561, 0.545, 0.659, 0.5))

func _draw_snow_line() -> void:
	var angle := 0.0
	while angle < 360.0:
		var from_rad: float = deg_to_rad(angle)
		var to_rad: float = deg_to_rad(min(angle + SNOW_LINE_DASH_DEG, 360.0))
		draw_arc(Vector2.ZERO, Bodies.SNOW_LINE_RADIUS, from_rad, to_rad, 6, SNOW_LINE_COLOR, 1.5)
		angle += SNOW_LINE_DASH_DEG + SNOW_LINE_GAP_DEG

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

## 馬蹄型軌道の疑似近似（Bodies.HORSESHOE_PAIRS参照・厳密な三体力学ではない）。
## 共有オービターを平均角速度で回しつつ、2天体間の角度差だけを_process()側で
## 別途振動させる（振動が0付近＝接近、折り返しごとに前後関係が入れ替わる見た目になる）。
func _add_horseshoe_pair(body_a: Dictionary, body_b: Dictionary, pair: Dictionary) -> void:
	var radius: float = pair.orbit_radius
	var months: float = pair.orbit_months

	var orbiter := Node2D.new()
	orbiter.name = "Orbiter_horseshoe_%s_%s" % [body_a.id, body_b.id]
	orbiter.rotation = randf() * TAU
	add_child(orbiter)
	var speed: float = TAU / (months * BASE_MONTH_DURATION)
	_orbiter_nodes.append({"node": orbiter, "speed": speed, "radius": radius})

	var dot_a := _make_dot(body_a, orbiter, Vector2(0, -radius), false)
	var dot_b := _make_dot(body_b, orbiter, Vector2(0, -radius), false)
	_dots.append({"body": body_a, "dot": dot_a, "orbiter": orbiter})
	_dots.append({"body": body_b, "dot": dot_b, "orbiter": orbiter})

	var swap_speed: float = TAU / (float(pair.swap_period_months) * BASE_MONTH_DURATION)
	_horseshoe_entries.append({
		"dot_a": dot_a, "dot_b": dot_b, "radius": radius,
		"amplitude_rad": deg_to_rad(float(pair.separation_amplitude_deg)), "swap_speed": swap_speed,
	})

func _make_dot(body: Dictionary, orbiter: Node2D, local_pos: Vector2, is_small_swarm_marker: bool) -> Node2D:
	var dot := Node2D.new()
	dot.set_script(load("res://scripts/planet_dot.gd"))
	dot.name = "Dot_%s_%d" % [body.id, orbiter.get_child_count()]
	dot.position = local_pos
	if is_small_swarm_marker:
		dot.dot_radius = 5.0
	_apply_dot_visual(dot, body)
	orbiter.add_child(dot)
	return dot

## 色・破線・バッジをまとめて再計算する。生成時と_refresh_all_dot_visuals()の両方から呼ばれる。
func _apply_dot_visual(dot: Node2D, body: Dictionary) -> void:
	var mission = Missions.find_active(body.id)
	dot.dot_color = Bodies.STATUS_COLOR.get(body.status, Color.GRAY)
	# ミッション進行中（調査船・輸送船が移動中）は破線表示にして「未確定・進行中」を伝える。
	# is_trojanは以前ここでdashed常時ONの理由だったが、群（トロヤ群・小惑星帯）は
	# dot_icon（ROCK_ICON、三角形）で区別するようになったため外した。
	# トロヤ群（earth_trojans/jupiter_trojans）はTROJAN_BODIES_TEMPLATEでstatus="speculative"が
	# 恒久的に固定されており（実在数が未確定なクラスターという設定で、遷移する仕組みが無い）、
	# 外し忘れるとROCK_ICONが常にdashedの丸の裏に隠れたままになる。群はdot_icon側で既に
	# 「不確かなクラスター」を表現しているため、speculative由来のdashedは群には適用しない。
	dot.dashed = (mission != null) or (body.status == "speculative" and not Bodies.is_swarm(body.id))
	_apply_badges(dot, body, mission)

func _refresh_all_dot_visuals() -> void:
	for entry in _dots:
		_apply_dot_visual(entry.dot, entry.body)

func _apply_badges(dot: Node2D, body: Dictionary, mission = null) -> void:
	var deficit: bool = body.eu != null and body.eu < 0
	# 調査ミッションが進行中の間は「未調査❓」を出さない（既に調査に向かっているため）
	var unexplored: bool = not body.get("explored", true) and mission == null
	# 未調査でも／未定着でもない「調査済・未定着」だけに🔍を出す（群自体は対象外。
	# has_moons=trueの惑星本体（木星等）は大気圏拠点として派遣対象になるため、
	# 他の天体と同様に未定着なら🔍を出す）
	var surveyed: bool = body.get("explored", true) and mission == null \
		and not Bodies.is_swarm(body.id) \
		and not Bodies.COLONIZED_STATUSES.has(body.status)
	dot.set_badges(body.get("purpose", ""), deficit, body.get("has_moons", false), unexplored, surveyed, _dot_icon_for(body))

## どのグリフで丸を置き換えるか。土星だけ特別扱い（輪の見た目）、衛星ビュー中
## （_center_is_planet）はその中の全天体が衛星なのでmoon、群（小惑星帯・トロヤ群）は
## 不定形な岩の集まりなので三角形（change_history）、それ以外の太陽系マップでは
## 通常の惑星・準惑星にglobeを使う。
func _dot_icon_for(body: Dictionary) -> String:
	if body.id == "saturn":
		return PLANET_ICON
	## 衛星ビューの中心（今見ている惑星本体）は、周囲を回る衛星と違い惑星そのものなので
	## 通常のglobe/planetアイコン扱いにする（_moon_view_parent_idが今のビューの中心天体id）。
	if _center_is_planet and body.id != _moon_view_parent_id:
		return MOON_ICON
	if Bodies.is_swarm(body.id):
		return ROCK_ICON
	return GLOBE_ICON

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

## 天体の点・移動中の船マーカーの両方を対象に、一番近いものを選ぶ（両者はサイズが違うため
## 同じCLICK_RADIUSで公平に比較する）。船をクリックした場合は「その船を選ぶ」UIが無いため、
## 代わりに目的地の天体を選択する──目的地の詳細パネルには既にmission.days_left等の
## 移動中表示があるため、これだけで「どこに向かっているか」が分かる。
func _handle_click(world_click: Vector2) -> void:
	var closest_id := ""
	var closest_dist: float = CLICK_RADIUS * zoom_level
	var closest_is_ship := false
	for entry in _dots:
		var dist: float = entry.dot.global_position.distance_to(world_click)
		if dist < closest_dist:
			closest_dist = dist
			closest_id = entry.body.id
			closest_is_ship = false
	for uid in _ship_markers:
		var dist: float = _ship_markers[uid].global_position.distance_to(world_click)
		if dist < closest_dist:
			closest_dist = dist
			closest_id = str(uid)
			closest_is_ship = true

	if closest_id == "":
		return
	if closest_is_ship:
		var mission = Missions.find_by_uid(int(closest_id))
		if mission != null:
			var visible_id: String = _resolve_visible_id(mission.target_id)
			if visible_id != "":
				select_body(visible_id)
	else:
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

## ロード直後、show_system_view()にこのidを選ばせたい場合に呼ぶ。
func select_body_after_reload(id: String) -> void:
	_reload_select_id = id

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

## HistoryLog用：_last_dayから現在の年/月/日を算出する（_process()内のwhileループ・
## set_elapsed_days()と同じ式）。_on_event_completed_for_log()等はEvents.check_progress()や
## Habitation.monthly_tick()から同期的に（同じ呼び出しスタック内で）飛んでくるため、
## この時点の_last_dayは常に「今処理している日」を指している。
func _current_date() -> Vector3i:
	var month_index: int = _last_day / DAYS_PER_MONTH
	var day_of_month: int = _last_day % DAYS_PER_MONTH + 1
	var year: int = month_index / MONTHS_PER_YEAR + 1
	var month_of_year: int = month_index % MONTHS_PER_YEAR + 1
	return Vector3i(year, month_of_year, day_of_month)

## 履歴年表（HistoryLog）用。イベント達成・暴動発生を発生日付きで記録する
## （「イベント達成や暴動の発生を発生日とともにログ表示・記録」という要望への対応）。
func _on_event_completed_for_log(event_id: String) -> void:
	var event: Dictionary = Events.get_event(event_id)
	var date: Vector3i = _current_date()
	HistoryLog.record(date.x, date.y, date.z, "achievement", event.get("title", event_id))

func _on_riot_started_for_log(body_id: String, reason: String) -> void:
	var body_name: String = Bodies.find_body(body_id).get("name", body_id)
	var text: String = String(Habitation.RIOT_REASON_TEXT.get(reason, "")) % body_name
	var date: Vector3i = _current_date()
	HistoryLog.record(date.x, date.y, date.z, "riot", text)

func _on_terraform_started_for_log(body_id: String) -> void:
	var body_name: String = Bodies.find_body(body_id).get("name", body_id)
	var date: Vector3i = _current_date()
	HistoryLog.record(date.x, date.y, date.z, "terraform", "%sのテラフォーミングが始まった" % body_name)

func refresh_dot(body_id: String) -> void:
	for entry in _dots:
		if entry.body.id == body_id:
			_apply_dot_visual(entry.dot, entry.body)

## events.gd「進行中」イベントのtarget_idに対応する点をパルスする金色リングで
## 目立たせ、対象天体を辿りやすくする（detail_panel.gdの🎯ヒントは選択後にしか
## 見えないため、選ぶ前にどれを選べば良いか一目で分かるようにする補完）。
## _dotsを作り直すshow_system_view/show_moon_viewの直後と、イベントの進行
## （開始・チェーン完了）のたびに呼び直す。
func _refresh_event_target_marker() -> void:
	var target_id: String = Events.get_active_event().get("target_id", "")
	# target_idが衛星（例：luna）だと、太陽系マップ（_dotsに衛星は含まれない）では
	# どの点も一致せず、パルスするリングがどこにも出ずに目標を見失う不具合があった。
	# _resolve_visible_id()（船マーカー用に既にある解決規則）を使い、今のビューに
	# 無ければhost_idを辿って親天体（衛星ビューへの入口）を代わりに光らせる。
	var visible_target_id: String = _resolve_visible_id(target_id) if target_id != "" else ""
	_event_target_dot = null
	for entry in _dots:
		var is_target: bool = visible_target_id != "" and entry.body.id == visible_target_id
		entry.dot.set_event_target(is_target)
		if is_target:
			_event_target_dot = entry.dot
