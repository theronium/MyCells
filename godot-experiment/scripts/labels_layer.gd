extends Control

## design/ui.md「ラベルのクリック判定除外」相当。
## 常に非回転のControlレイヤーとして、天体ラベルを追従表示するだけでクリックは奪わない。
## ビュー切り替え(恒星系マップ⇄衛星ビュー)のたびに再構築する。

@export var orbit_map_path: NodePath

var _orbit_map: Node2D
var _entries: Array = []  # [{label: Label, dot: Node2D}]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # ラベル層はクリックを一切奪わない
	_orbit_map = get_node(orbit_map_path)
	_orbit_map.view_changed.connect(func(_label, _is_moon): _rebuild())
	_rebuild()

func _rebuild() -> void:
	for entry in _entries:
		entry.label.queue_free()
	_entries.clear()

	for entry in _orbit_map.get_dots():
		var label := Label.new()
		label.text = entry.body.name
		label.add_theme_color_override("font_color", Color(0.561, 0.545, 0.659))
		label.add_theme_font_size_override("font_size", 12)
		add_child(label)
		_entries.append({"label": label, "dot": entry.dot})

func _process(_delta: float) -> void:
	for entry in _entries:
		var world_pos: Vector2 = entry.dot.global_position
		var local_pos: Vector2 = world_pos - global_position
		entry.label.position = local_pos + Vector2(10, -8)
