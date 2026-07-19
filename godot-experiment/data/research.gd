extends Node

## design/research.md「技術ツリー」の最小実装。design/research.md本体が想定する
## 研究蓄積（複数の発生源から蓄積し閾値でアンロック）は本格実装せず、まずは
## EUを直接消費して開発する単純な形にする（調査・派遣と同じコスト構造で揃える）。
##
## 用語の整理（ユーザー合意）：
## 「アンロック」＝この技術を開発できる状態かどうか（requiresの前提レベルを満たしているか）。
## 「開発」＝実際にLv0→Lv1等、1段階レベルを上げる行動そのもの。
## requiresが空の技術（ワープドライブ等）は前提条件が無いため最初からアンロック状態にあり、
## 開発（Lv0→Lv1）だけがコストを要する行動になる。

signal tech_developed(tech_id: String, new_level: int)
signal development_started(tech_id: String, days: int)

## design/research.md「ブランチ構成」のブランチID→表示名・色。技術ツリー画面の
## GraphFrame（カテゴリ枠）の色分けに使う。残りのブランチ（テラフォーミング・通信
## インフラ等）を追加する際はここにエントリを足すだけでよい。
const BRANCHES := {
	"space": {"label": "宇宙特有技術", "color": Color(0.890, 0.635, 0.302, 0.35)},
	"fungal": {"label": "菌種", "color": Color(0.290, 0.671, 0.620, 0.35)},
}

## levels: [{cost, dev_days, ...効果...}, ...]。配列のインデックス0がLv1の内容（Lv0は
## 「未開発」で効果を持たない）。requires: [{tech_id, min_level}, ...]。dev_daysは
## develop()実行後、実際に効果が反映されるまでの日数（Missions.active・DISPATCH_COSTと
## 同じ「コストは即時徴収・完了は日数待ち」パターン。tick_day()参照）。branchはBRANCHES
## のキー（技術ツリー画面のGraphFrame分類に使う）。
const TECH := {
	"warp_short": {
		"id": "warp_short", "name": "短距離ワープドライブ", "branch": "space",
		"desc": "軌道差による移動日数を短縮する（宇宙特有技術ブランチ）。既に移動中のミッションには影響しない。",
		"requires": [],
		"levels": [
			{"cost": 5000.0, "dev_days": 30, "travel_time_mult": 0.6},
		],
	},
	"fungal_reinforce": {
		"id": "fungal_reinforce", "name": "菌強化", "branch": "fungal",
		"desc": "全株の耐性値を底上げし、適合率を上げやすくする（菌種ブランチ）。Lv3でスノーライン以遠の天体にも追加ボーナスが掛かり、実用的な生息が可能になる。",
		"requires": [],
		"levels": [
			{"cost": 2000.0, "dev_days": 30, "resistance_mult": 1.15},
			{"cost": 4000.0, "dev_days": 45, "resistance_mult": 1.3},
			{"cost": 7000.0, "dev_days": 60, "resistance_mult": 1.45, "snow_line_bonus": 1.4},
		],
	},
}

var levels: Dictionary = {}  # tech_id -> int（現在のレベル。未開発は0）
var in_progress: Dictionary = {}  # tech_id -> {target_level, days_left, total_days}

func level_of(tech_id: String) -> int:
	return int(levels.get(tech_id, 0))

func max_level(tech_id: String) -> int:
	return TECH.get(tech_id, {}).get("levels", []).size()

## 前提技術のレベル条件を満たしているか（requiresが空なら常にtrue）。
func is_unlocked(tech_id: String) -> bool:
	var tech: Dictionary = TECH.get(tech_id, {})
	if tech.is_empty():
		return false
	for req in tech.get("requires", []):
		if level_of(req.tech_id) < req.min_level:
			return false
	return true

func can_develop(tech_id: String) -> bool:
	if in_progress.has(tech_id):
		return false
	if not is_unlocked(tech_id):
		return false
	var next_level: int = level_of(tech_id) + 1
	if next_level > max_level(tech_id):
		return false
	var cost: float = TECH[tech_id].levels[next_level - 1].cost
	return Economy.total_eu >= cost

func is_in_progress(tech_id: String) -> bool:
	return in_progress.has(tech_id)

func days_left_for(tech_id: String) -> int:
	return int(in_progress.get(tech_id, {}).get("days_left", 0))

## Lv0→Lv1のように1段階だけレベルを上げる。複数レベル一気に、はできない
## （各段階でrequires・costを個別に判定させるため）。コストは即時徴収するが、効果が
## 実際に反映される（levels[]が上がる）のはdev_days日後──tick_day()参照。同じtech_idを
## 重ねて開発することはできない（can_develop()がin_progress中を弾く）。
func develop(tech_id: String) -> bool:
	if not can_develop(tech_id):
		return false
	var next_level: int = level_of(tech_id) + 1
	var level_data: Dictionary = TECH[tech_id].levels[next_level - 1]
	if not Economy.spend(level_data.cost):
		return false
	var days: int = int(level_data.get("dev_days", 0))
	if days <= 0:
		levels[tech_id] = next_level
		tech_developed.emit(tech_id, next_level)
	else:
		in_progress[tech_id] = {"target_level": next_level, "days_left": days, "total_days": days}
		development_started.emit(tech_id, days)
	return true

## Missions.tick_day()と同じ日次パターン。orbit_map.gdの日次ループから呼ぶ。
func tick_day() -> void:
	var completed: Array = []
	for tech_id in in_progress:
		in_progress[tech_id].days_left -= 1
		if in_progress[tech_id].days_left <= 0:
			completed.append(tech_id)
	for tech_id in completed:
		var target_level: int = in_progress[tech_id].target_level
		in_progress.erase(tech_id)
		levels[tech_id] = target_level
		tech_developed.emit(tech_id, target_level)

## 現在のレベルのlevels[]エントリが`key`を持つ技術を全て掛け合わせる（同種の効果を持つ
## 技術が将来増えても、個別に条件分岐を足さず対応できるようにする共通ヘルパー）。
func _current_level_effect_product(key: String) -> float:
	var mult: float = 1.0
	for tech_id in TECH:
		var lv: int = level_of(tech_id)
		if lv <= 0:
			continue
		var level_data: Dictionary = TECH[tech_id].levels[lv - 1]
		if level_data.has(key):
			mult *= float(level_data[key])
	return mult

## 移動日数短縮の合成倍率（短距離ワープドライブ等）。
func travel_time_multiplier() -> float:
	return _current_level_effect_product("travel_time_mult")

## 適合率算出時、株の耐性値に掛ける合成倍率（菌強化等）。Compat.total_compatibility()参照。
func resistance_multiplier() -> float:
	return _current_level_effect_product("resistance_mult")

## スノーライン以遠の天体にのみ追加で掛かる合成倍率（菌強化Lv3等）。
## Bodies.is_beyond_snow_line()と組み合わせてCompat.effective_compatibility()が使う。
func snow_line_bonus_multiplier() -> float:
	return _current_level_effect_product("snow_line_bonus")

## 「ニューゲーム」用。
func reset() -> void:
	levels = {}
	in_progress = {}

func get_save_state() -> Dictionary:
	return {"levels": levels, "in_progress": in_progress}

func load_save_state(data: Dictionary) -> void:
	levels = data.get("levels", {}).duplicate()
	in_progress = data.get("in_progress", {}).duplicate(true)
