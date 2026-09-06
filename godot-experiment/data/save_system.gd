extends Node

## TODO.md「セーブ＆ロード機能（複数スロット）」。固定スロットではなく、任意個数の
## 名前付きセーブファイルとして`user://saves/`配下にJSONで保存する。
##
## Bodies/Colonies/Missions/Economy/Eventsはオートロード（またはBodiesのstatic var）
## なのでここから直接触れるが、経過日数（orbit_map.gdの_last_day）はシーン側の状態
## なので、main.gdが呼び出し時に受け渡す・受け取る形にする（このスクリプトはorbit_map
## を直接参照しない）。

const SAVE_DIR := "user://saves/"
const MUTABLE_BODY_FIELDS := [
	"explored", "composition", "axes", "atmosphere_type", "thermal_leaning", "axes_original",
	"terraform_progress", "terraform_progress_by_group", "emergence_progress",
	"status", "purpose", "info", "eu", "metal", "rare_metal",
	"pollution", "radiation_original", "species_status",
]

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)

## 一覧表示用。[{filename, display_name, saved_at, elapsed_days}]を保存日時の新しい順で返す。
func list_saves() -> Array:
	var result: Array = []
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return result
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.ends_with(".json"):
			var data: Dictionary = _read_json(SAVE_DIR + fname)
			if not data.is_empty():
				result.append({
					"filename": fname,
					"display_name": data.get("display_name", fname),
					"saved_at": data.get("saved_at", ""),
					"elapsed_days": int(data.get("elapsed_days", 0)),
				})
		fname = dir.get_next()
	dir.list_dir_end()
	result.sort_custom(func(a, b): return a.saved_at > b.saved_at)
	return result

func delete_save(filename: String) -> void:
	DirAccess.remove_absolute(SAVE_DIR + filename)

## 新規セーブ（常に新しいファイル名で作る）。
func save_game(display_name: String, elapsed_days: int, ui_state: Dictionary) -> void:
	var name_trimmed: String = display_name.strip_edges()
	if name_trimmed == "":
		name_trimmed = "セーブ"
	var filename: String = "%s_%d.json" % [_sanitize_filename(name_trimmed), Time.get_unix_time_from_system()]
	_write_save(filename, name_trimmed, elapsed_days, ui_state)

## 既存のセーブファイルへ上書き保存する（表示名はそのまま引き継ぐ）。
func overwrite_save(filename: String, elapsed_days: int, ui_state: Dictionary) -> void:
	var existing: Dictionary = _read_json(SAVE_DIR + filename)
	var display_name: String = existing.get("display_name", "セーブ")
	_write_save(filename, display_name, elapsed_days, ui_state)

func _write_save(filename: String, display_name: String, elapsed_days: int, ui_state: Dictionary) -> void:
	var data: Dictionary = {
		"display_name": display_name,
		"saved_at": Time.get_datetime_string_from_system(),
		"elapsed_days": elapsed_days,
		"ui": ui_state,
		"bodies": _snapshot_bodies(),
		"colonies": Colonies.colonies,
		"missions": Missions.active,
		"economy": {
			"eu": Economy.total_eu, "metal": Economy.total_metal, "rare_metal": Economy.total_rare_metal,
		},
		"events": Events.get_save_state(),
		"research": Research.get_save_state(),
		"habitation": Habitation.get_save_state(),
		"federation": Federation.get_save_state(),
		"history": HistoryLog.get_save_state(),
		"mining": Mining.get_save_state(),
		"transmutation": Transmutation.get_save_state(),
		"space_expansion": SpaceExpansion.get_save_state(),
		"element_casting": ElementCasting.get_save_state(),
	}
	var file := FileAccess.open(SAVE_DIR + filename, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

## 成功したら{elapsed_days, selected_id, detail_panel_visible}を返す（呼び出し元がorbit_map/
## detail_panelへ反映する）。失敗したら空のDictionaryを返す。
func load_game(filename: String) -> Dictionary:
	var data: Dictionary = _read_json(SAVE_DIR + filename)
	if data.is_empty():
		return {}

	## Bodies.BODIESは参照型の要素を持つ共有配列（in-place変更）なので、_restore_bodies()が
	## 上書きするのはMUTABLE_BODY_FIELDSに載っているキーだけ。先にreset()でテンプレート状態へ
	## 巻き戻してから保存済みフィールドを再適用しないと、ロード前セッション中の変更
	## （例：Colonies.monthly_tick()が直接書き込むspecies_status等）が漏れて残ってしまう。
	Bodies.reset()
	_restore_bodies(data.get("bodies", {}))
	Colonies.colonies = data.get("colonies", {})
	Missions.restore_active(data.get("missions", []))

	var eco: Dictionary = data.get("economy", {})
	Economy.total_eu = float(eco.get("eu", 2000.0))
	Economy.total_metal = float(eco.get("metal", 0.0))
	Economy.total_rare_metal = float(eco.get("rare_metal", 0.0))

	Events.load_save_state(data.get("events", {}))
	Research.load_save_state(data.get("research", {}))
	Habitation.load_save_state(data.get("habitation", {}))
	Federation.load_save_state(data.get("federation", {}))
	HistoryLog.load_save_state(data.get("history", {}))
	Mining.load_save_state(data.get("mining", {}))
	Transmutation.load_save_state(data.get("transmutation", {}))
	SpaceExpansion.load_save_state(data.get("space_expansion", {}))
	ElementCasting.load_save_state(data.get("element_casting", {}))

	var ui: Dictionary = data.get("ui", {})
	return {
		"elapsed_days": int(data.get("elapsed_days", 0)),
		"selected_id": ui.get("selected_id", ""),
		"detail_panel_visible": ui.get("detail_panel_visible", true),
	}

func _sanitize_filename(name: String) -> String:
	var result := name
	for ch in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		result = result.replace(ch, "_")
	return result if result != "" else "save"

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

## 天体の可変フィールドだけを{id: {...}}で保存する（静的な骨格＝orbit_radius等は
## bodies.gd側に既にあるので保存不要）。小惑星帯・トロヤ群が発見した天体は骨格自体が
## 動的に生えるため、発見済み配列ごと丸ごと保存する。
func _snapshot_bodies() -> Dictionary:
	var fields: Array = []
	var swarms: Array = []
	for body in Bodies.BODIES:
		fields.append(_snapshot_body_fields(body))
		for moon in body.get("moons", []):
			fields.append(_snapshot_body_fields(moon))
		if body.get("is_swarm", false):
			swarms.append(_snapshot_swarm(body))
	for host_id in Bodies.TROJAN_BODIES:
		swarms.append(_snapshot_swarm(Bodies.TROJAN_BODIES[host_id]))
	return {"fields": fields, "swarms": swarms}

func _snapshot_body_fields(body: Dictionary) -> Dictionary:
	var out: Dictionary = {"id": body.id}
	for field in MUTABLE_BODY_FIELDS:
		if body.has(field):
			out[field] = body[field]
	return out

func _snapshot_swarm(swarm: Dictionary) -> Dictionary:
	return {
		"id": swarm.id,
		"counter": swarm.get("discovery_counter", 0),
		"items": swarm.get("discovered", []).duplicate(true),
	}

func _restore_bodies(data: Dictionary) -> void:
	for entry in data.get("fields", []):
		var body: Dictionary = Bodies.find_body(entry.id)
		if body.is_empty():
			continue
		for key in entry:
			if key != "id":
				body[key] = entry[key]
	for swarm_snapshot in data.get("swarms", []):
		var swarm: Dictionary = Bodies.find_body(swarm_snapshot.id)
		if swarm.is_empty():
			continue
		swarm["discovery_counter"] = swarm_snapshot.get("counter", 0)
		swarm["discovered"] = swarm_snapshot.get("items", [])
