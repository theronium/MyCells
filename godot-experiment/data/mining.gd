extends Node

## TODO.md「早期経済バランスの改善案」の資源調査採掘船。トロヤ群・小惑星帯といった
## 「群」自体（Bodies.is_swarm()）を対象に送る──通常の調査船が群から新しい個別小天体を
## 発見するのと同じ形で、こちらはEU・金属・レアメタルのいずれかに富む新しい個別小天体を
## 発見する（探す先は「群の中のどれか」であって、既に発見済みの天体1つを掘り下げる話では
## ない）。発見できた資源の種類はその新規天体にそのまま採掘ストリームとして乗る。
## Colonies（菌のコロニー）とは独立した、人間側の純粋な採掘活動という位置づけ
## （菌の定着有無を問わない）。

signal operation_started(body_id: String, resource_key: String)
signal operation_depleted(body_id: String, resource_key: String)

const RESOURCE_KEYS := ["eu", "metal", "rare_metal"]
const RESOURCE_LABELS := {"eu": "EU", "metal": "金属", "rare_metal": "レアメタル"}

## 探索日数：base_days（乱数レンジ）× GROWTH_RATE^attempts（同じ群・同じ資源で
## 既に発見した回数）。レアな資源ほど基礎日数を長めにする。実際に発見して初めて
## attemptsが増える（見つからなかった資源は他資源に競り負けただけなので難度は上げない）。
const BASE_DAYS_MIN := {"eu": 20, "metal": 25, "rare_metal": 35}
const BASE_DAYS_MAX := {"eu": 40, "metal": 50, "rare_metal": 70}
const GROWTH_RATE := 1.4

## 総埋蔵量（仮値、調査船の費用＋日数に対して見合う額として設定）。発見した新規天体の
## 組成（Bodies.composition_resource_multiplier、M型=金属に強い等）で増減する。
## DEPLETION_MONTHSで割った額を毎月均等に消費する（掘削寿命）。
const TOTAL_POOL_BASE := {"eu": 5000.0, "metal": 150.0, "rare_metal": 25.0}
const DEPLETION_MONTHS := 15.0

## swarm_id -> resource_key -> count（探索難度の指数増加用。群単位で数える）。
var search_attempts: Dictionary = {}
## body_id -> resource_key -> {remaining: float, total: float, monthly_rate: float}
## （発見済みの個別天体側に乗る、実際に稼働中の採掘ストリーム）
var operations: Dictionary = {}

func reset() -> void:
	search_attempts = {}
	operations = {}

func search_attempts_at(swarm_id: String, resource_key: String) -> int:
	return int(search_attempts.get(swarm_id, {}).get(resource_key, 0))

## Missions.start_mining()が派遣時に呼ぶ。まだ何も記録しない純粋な乱数関数──実際に
## 見つかった1件（複数resource_keysのうち最短だったもの）だけを後でdiscover_and_start()
## が記録する。
func roll_days(swarm_id: String, resource_key: String) -> int:
	var attempts: int = search_attempts_at(swarm_id, resource_key)
	var base: int = randi_range(BASE_DAYS_MIN[resource_key], BASE_DAYS_MAX[resource_key])
	return int(ceil(float(base) * pow(GROWTH_RATE, attempts)))

func is_active(body_id: String, resource_key: String) -> bool:
	return operations.get(body_id, {}).has(resource_key)

## detail_panel.gd用：その天体で稼働中の採掘状況（resource_key -> {remaining, total, monthly_rate}）。
func status_for(body_id: String) -> Dictionary:
	return operations.get(body_id, {})

## ミッション完了時（Missions "mine"、targetは群自身）に呼ぶ。群のdiscovery_counterを
## 1つ消費して新規の個別小天体を発見し（Bodies.discover_new_body()と同じ手順）、その場で
## resource_keyの採掘ストリームを立ち上げる。探索難度（search_attempts）は群単位で
## 進める。戻り値は発見した新規天体（UI側が「見る」等に使えるように）。
func discover_and_start(swarm_id: String, resource_key: String) -> Dictionary:
	if not search_attempts.has(swarm_id):
		search_attempts[swarm_id] = {}
	search_attempts[swarm_id][resource_key] = search_attempts_at(swarm_id, resource_key) + 1

	var new_body: Dictionary = Bodies.discover_new_body(swarm_id)
	if new_body.is_empty():
		return {}
	## 採掘発見天体は埋蔵量が尽きれば実質的に用済みになる一時的な天体のため、通常の
	## 調査発見天体と区別するタグを付ける（detail_panel.gdの「発見済み天体」一覧から
	## 除外する判定に使う。指摘：「調査と同じ経路で追加されるため、菌を送れたり
	## エリアに建物を建てられてしまう」）。
	new_body["kind"] = "mining"

	var comp_key: String = new_body.get("composition", "")
	var field: String = "energy" if resource_key == "eu" else resource_key
	var multiplier: float = Bodies.composition_resource_multiplier(comp_key, field)
	var total: float = TOTAL_POOL_BASE[resource_key] * multiplier
	if not operations.has(new_body.id):
		operations[new_body.id] = {}
	operations[new_body.id][resource_key] = {
		"remaining": total, "total": total, "monthly_rate": total / DEPLETION_MONTHS,
	}
	operation_started.emit(new_body.id, resource_key)
	return new_body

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
	return {"search_attempts": search_attempts, "operations": operations}

func load_save_state(data: Dictionary) -> void:
	search_attempts = data.get("search_attempts", {}).duplicate(true)
	operations = data.get("operations", {}).duplicate(true)
