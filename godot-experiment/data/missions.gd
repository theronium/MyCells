extends Node

## gameloop.md「小天体・トロヤ群での調査フロー」+ ②スフィア放出 相当。
## 標準速度: 基本10日 + 地球との軌道月差×2日。FTL(系内高速航行)は将来、研究ツリー解放で短縮予定。

signal mission_completed(target_id: String, kind: String, species_key: String)
signal missions_changed()

const EARTH_ORBIT_MONTHS := 12.0
const BASE_DAYS := 10.0
const DAYS_PER_MONTH_DIFF := 2.0
const SURVEY_COST := 300.0
const DISPATCH_COST := 800.0

var active: Array = []  # [{uid, target_id, target_name, kind, species_key, days_left, total_days}]
var _next_uid: int = 0

func calc_travel_days(target_orbit_months: float) -> int:
	var diff: float = abs(target_orbit_months - EARTH_ORBIT_MONTHS)
	return int(BASE_DAYS + diff * DAYS_PER_MONTH_DIFF)

func start_survey(body: Dictionary) -> bool:
	if not Economy.spend(SURVEY_COST):
		return false
	var days := calc_travel_days(Bodies.get_orbit_months(body))
	active.append({
		"uid": _next_uid, "target_id": body.id, "target_name": body.name, "kind": "survey",
		"species_key": "", "days_left": days, "total_days": days,
	})
	_next_uid += 1
	missions_changed.emit()
	return true

func start_dispatch(body: Dictionary, species_key: String, species_label: String) -> bool:
	if not Economy.spend(DISPATCH_COST):
		return false
	var days := calc_travel_days(Bodies.get_orbit_months(body))
	active.append({
		"uid": _next_uid, "target_id": body.id, "target_name": body.name, "kind": "dispatch",
		"species_key": species_key, "species_label": species_label,
		"days_left": days, "total_days": days,
	})
	_next_uid += 1
	missions_changed.emit()
	return true

func tick_day() -> void:
	var remaining: Array = []
	var completed: Array = []
	for m in active:
		m.days_left -= 1
		if m.days_left <= 0:
			completed.append(m)
		else:
			remaining.append(m)
	active = remaining
	for m in completed:
		mission_completed.emit(m.target_id, m.kind, m.get("species_key", ""))
	if completed.size() > 0:
		missions_changed.emit()
