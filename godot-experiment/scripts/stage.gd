extends Control

## OrbitMap（Node2D、Containerレイアウトの対象外）をStageの中心に追従させる。

@onready var orbit_map: Node2D = $OrbitMap

func _ready() -> void:
	resized.connect(_center_orbit_map)
	_center_orbit_map()

func _center_orbit_map() -> void:
	orbit_map.set_base_center(size / 2.0)
