extends Node

## design/research.md「技術ツリー」の最小実装。design/research.md本体が想定する
## 研究蓄積（複数の発生源から蓄積し閾値でアンロック）は本格実装せず、まずは
## EUを直接消費してアンロックする単純な形にする（調査・派遣と同じコスト構造で揃える）。
## ブランチは research.md「ブランチ構成」の「宇宙特有技術」に対応する。

signal tech_unlocked(tech_id: String)

const TECH := {
	"warp_short": {
		"id": "warp_short", "name": "短距離ワープドライブ",
		"desc": "軌道差による移動日数を短縮する（宇宙特有技術ブランチ）。既に移動中のミッションには影響しない。",
		"cost": 5000.0,
		"travel_time_mult": 0.6,
	},
}

var unlocked: Dictionary = {}  # tech_id -> true

func is_unlocked(tech_id: String) -> bool:
	return unlocked.get(tech_id, false)

func can_unlock(tech_id: String) -> bool:
	if is_unlocked(tech_id):
		return false
	var tech: Dictionary = TECH.get(tech_id, {})
	if tech.is_empty():
		return false
	return Economy.total_eu >= tech.cost

func unlock(tech_id: String) -> bool:
	if not can_unlock(tech_id):
		return false
	if not Economy.spend(TECH[tech_id].cost):
		return false
	unlocked[tech_id] = true
	tech_unlocked.emit(tech_id)
	return true

## 移動日数短縮の合成倍率。将来複数の移動短縮技術が増えても掛け合わせで対応できるようにする。
func travel_time_multiplier() -> float:
	var mult: float = 1.0
	for tech_id in unlocked:
		var tech: Dictionary = TECH.get(tech_id, {})
		if tech.has("travel_time_mult"):
			mult *= float(tech.travel_time_mult)
	return mult

func get_save_state() -> Dictionary:
	return {"unlocked": unlocked.keys()}

func load_save_state(data: Dictionary) -> void:
	unlocked.clear()
	for tech_id in data.get("unlocked", []):
		unlocked[tech_id] = true
