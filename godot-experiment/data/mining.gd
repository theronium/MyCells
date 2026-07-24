extends Node

## TODO.md「早期経済バランスの改善案」の資源調査採掘船。発見済みの個別小天体
## （トロヤ群・小惑星帯の"discovered"要素）を対象に、EU・金属・レアメタルのいずれかを
## 探し当てて追加の月次収入源にする。Colonies（菌のコロニー）とは独立した、人間側の
## 純粋な採掘活動という位置づけ（菌の定着有無を問わない）。

signal operation_started(body_id: String, resource_key: String)
signal operation_depleted(body_id: String, resource_key: String)

const RESOURCE_KEYS := ["eu", "metal", "rare_metal"]
const RESOURCE_LABELS := {"eu": "EU", "metal": "金属", "rare_metal": "レアメタル"}

## 探索日数：base_days（乱数レンジ）× GROWTH_RATE^attempts（同じ天体・同じ資源で
## 既に発見した回数）。レアな資源ほど基礎日数を長めにする。実際に発見して初めて
## attemptsが増える（見つからなかった資源は他資源に競り負けただけなので難度は上げない）。
const BASE_DAYS_MIN := {"eu": 20, "metal": 25, "rare_metal": 35}
const BASE_DAYS_MAX := {"eu": 40, "metal": 50, "rare_metal": 70}
const GROWTH_RATE := 1.4

## 総埋蔵量（仮値、調査船の費用＋日数に対して見合う額として設定）。天体の組成
## （Bodies.composition_resource_multiplier、M型=金属高・C型=エネルギー高〜中 等）で
## 増減する。DEPLETION_MONTHSで割った額を毎月均等に消費する（掘削寿命）。
const TOTAL_POOL_BASE := {"eu": 5000.0, "metal": 150.0, "rare_metal": 25.0}
const DEPLETION_MONTHS := 15.0

## body_id -> resource_key -> {attempts: int, remaining: float, monthly_rate: float, total: float}
var operations: Dictionary = {}

func reset() -> void:
	operations = {}

func attempts_at(body_id: String, resource_key: String) -> int:
	return int(operations.get(body_id, {}).get(resource_key, {}).get("attempts", 0))

## Missions.start_mining()が派遣時に呼ぶ。実際に発見した資源だけこちらを呼び、
## 発見に至らなかった側の資源はattemptsを増やさない。
func roll_days(body_id: String, resource_key: String) -> int:
	var attempts: int = attempts_at(body_id, resource_key)
	var base: int = randi_range(BASE_DAYS_MIN[resource_key], BASE_DAYS_MAX[resource_key])
	return int(ceil(float(base) * pow(GROWTH_RATE, attempts)))

func is_active(body_id: String, resource_key: String) -> bool:
	return operations.get(body_id, {}).has(resource_key)

## detail_panel.gd用：その天体で稼働中の採掘状況（resource_key -> {remaining, total, monthly_rate}）。
func status_for(body_id: String) -> Dictionary:
	return operations.get(body_id, {})

## ミッション完了時（Missions "mine"）に呼ぶ。同じ天体・資源への挑戦回数を1増やし、
## 新規の埋蔵量プールを立ち上げる。
func start_extraction(body_id: String, resource_key: String) -> void:
	if not operations.has(body_id):
		operations[body_id] = {}
	var attempts: int = attempts_at(body_id, resource_key) + 1
	var body: Dictionary = Bodies.find_body(body_id)
	var comp_key: String = body.get("composition", "")
	var field: String = "energy" if resource_key == "eu" else resource_key
	var multiplier: float = Bodies.composition_resource_multiplier(comp_key, field)
	var total: float = TOTAL_POOL_BASE[resource_key] * multiplier
	operations[body_id][resource_key] = {
		"attempts": attempts, "remaining": total, "total": total, "monthly_rate": total / DEPLETION_MONTHS,
	}
	operation_started.emit(body_id, resource_key)

## Colonies.monthly_tick()の後・Economy.monthly_tick()の前に呼ぶ想定
## （既存のbody.eu/metal/rare_metalに加算する、上書きしない）。埋蔵量が尽きた
## ストリームは自動的に終了する。
func monthly_tick() -> void:
	for body_id in operations.keys().duplicate():
		var body: Dictionary = Bodies.find_body(body_id)
		if body.is_empty():
			operations.erase(body_id)
			continue
		var per_body: Dictionary = operations[body_id]
		for resource_key in per_body.keys().duplicate():
			var op: Dictionary = per_body[resource_key]
			var take: float = min(float(op.remaining), float(op.monthly_rate))
			op.remaining = float(op.remaining) - take
			_add_income(body, resource_key, take)
			if op.remaining <= 0.0:
				per_body.erase(resource_key)
				operation_depleted.emit(body_id, resource_key)
		if per_body.is_empty():
			operations.erase(body_id)

func _add_income(body: Dictionary, resource_key: String, amount: float) -> void:
	match resource_key:
		"eu":
			var current: float = 0.0 if body.get("eu") == null else float(body.eu)
			body["eu"] = roundi(current + amount)
		"metal":
			body["metal"] = roundi(float(body.get("metal", 0)) + amount)
		"rare_metal":
			body["rare_metal"] = roundi(float(body.get("rare_metal", 0)) + amount)

func get_save_state() -> Dictionary:
	return {"operations": operations}

func load_save_state(data: Dictionary) -> void:
	operations = data.get("operations", {}).duplicate(true)
