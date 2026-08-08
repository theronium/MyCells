extends Control

## design/ui.md「0. 銀河マップ」のノードリンク図を、design/galaxy.md「恒星系の生成」の
## 実例7系＋太陽系でモック表示するだけの単体プロトタイプ。ゲーム本編のデータ（Research/
## Bodies等）とはまだ繋がっていない——レイアウト・状態表現（2.5節の点フィルの流用、
## 検知/到達のエッジ線種）が画面上でどう見えるかを確認するためのテスト専用シーン。
## 本実装（Research.ftl_unlocked()で開閉・実データ生成）は別途行う。

const VOID_BG := Color(0.090, 0.102, 0.200)
const EDGE_REACHABLE := Color(0.290, 0.671, 0.620, 0.8)   # 実線＝到達可能（myco teal）
const EDGE_DETECTED := Color(0.561, 0.545, 0.659, 0.45)   # 破線＝検知済み・未到達

const CENTER := Vector2(560, 380)

## dot_stateはplanet_dot.gdにそのまま渡す表示パラメータ。角度は0=真上、時計回り。
## ring_pxは「非スケール」の目安値（実距離の厳密な比例ではない、遠いほど外側という傾向のみ）。
const SYSTEMS := [
	{"id": "sol", "name": "太陽系（起点）", "ly": 0.0, "angle_deg": 0.0, "ring_px": 0.0,
		"status": "origin", "dashed": false, "purpose": "", "reachable": true},
	{"id": "alpha_cen", "name": "アルファ・ケンタウリ\n(A/B/プロキシマ)", "ly": 4.24, "angle_deg": 0.0, "ring_px": 130.0,
		"status": "uncolonized", "dashed": true, "purpose": "中", "reachable": true},
	{"id": "barnard", "name": "バーナード星", "ly": 5.96, "angle_deg": 51.4, "ring_px": 165.0,
		"status": "healthy", "dashed": false, "purpose": "", "reachable": true},
	{"id": "sirius", "name": "シリウス(A/B)", "ly": 8.6, "angle_deg": 102.8, "ring_px": 205.0,
		"status": "uncolonized", "dashed": false, "purpose": "", "reachable": false},
	{"id": "eps_eri", "name": "エプシロン・エリダニ", "ly": 10.5, "angle_deg": 154.2, "ring_px": 235.0,
		"status": "uncolonized", "dashed": false, "purpose": "", "reachable": false},
	{"id": "ross128", "name": "ロス128", "ly": 11.0, "angle_deg": 205.6, "ring_px": 250.0,
		"status": "uncolonized", "dashed": false, "purpose": "", "reachable": false},
	{"id": "tau_ceti", "name": "タウ・セティ\n(封鎖域：敵対的接触)", "ly": 11.9, "angle_deg": 257.0, "ring_px": 270.0,
		"status": "warning", "dashed": false, "purpose": "", "reachable": false},
	{"id": "teegarden", "name": "ティーガーデン星", "ly": 12.5, "angle_deg": 308.4, "ring_px": 290.0,
		"status": "uncolonized", "dashed": false, "purpose": "", "reachable": false},
]

var _node_pos: Dictionary = {}  # id -> Vector2（キャンバスローカル座標、エッジ描画用）

@onready var canvas: Control = $Canvas
@onready var legend: Label = $Legend

func _ready() -> void:
	canvas.draw.connect(_draw_edges)
	_build_nodes()
	legend.text = (
		"銀河マップ プロトタイプ（design/ui.md「0. 銀河マップ」+ design/galaxy.md「恒星系の生成」モック表示）\n" +
		"● 塗り(琥珀)=起点  ● 塗り(ティール)=定着済み  ○ 破線+「中」=中継天体のみ  ○ 淡色=検知済み・未到達  ● 警告色=封鎖域（敵対的接触）\n" +
		"実線=航続距離内（到達可能）　破線=検知距離内だが航続距離外\n" +
		"※物理的な「航行不能域」は無し（近傍12.5光年圏はローカルバブル内、障害物なし。galaxy.md参照）"
	)

func _build_nodes() -> void:
	for sys in SYSTEMS:
		var pos: Vector2 = CENTER + Vector2.UP.rotated(deg_to_rad(sys.angle_deg)) * sys.ring_px
		_node_pos[sys.id] = pos

		var dot := Node2D.new()
		dot.set_script(load("res://scripts/planet_dot.gd"))
		dot.name = "Dot_%s" % sys.id
		dot.position = pos
		dot.dot_radius = 9.0 if sys.id == "sol" else 7.0
		dot.dot_color = Bodies.STATUS_COLOR.get(sys.status, Color.GRAY)
		dot.dashed = sys.dashed
		if sys.get("purpose", "") != "":
			dot.set_badges(sys.purpose, false, false, false)
		canvas.add_child(dot)

		var label := Label.new()
		label.text = "%s\n%.2f光年" % [sys.name, sys.ly] if sys.id != "sol" else sys.name
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.90))
		label.position = pos + Vector2(-60, 12)
		label.custom_minimum_size = Vector2(120, 0)
		canvas.add_child(label)

func _draw_edges() -> void:
	var origin: Vector2 = _node_pos["sol"]
	for sys in SYSTEMS:
		if sys.id == "sol":
			continue
		var pos: Vector2 = _node_pos[sys.id]
		if sys.reachable:
			canvas.draw_line(origin, pos, EDGE_REACHABLE, 2.0)
		else:
			_draw_dashed_line(origin, pos, EDGE_DETECTED, 2.0)

func _draw_dashed_line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	var dash_len := 6.0
	var gap_len := 5.0
	var dir: Vector2 = (to - from).normalized()
	var total: float = from.distance_to(to)
	var travelled := 0.0
	while travelled < total:
		var seg_end: float = min(travelled + dash_len, total)
		canvas.draw_line(from + dir * travelled, from + dir * seg_end, color, width)
		travelled += dash_len + gap_len
