extends Node

## design/research.md「核変換プローブブランチ」の変換フロー最小実装。
##
## 	核変換宿主種が天体に定着（核変換プローブ研究済みが追加条件）
## 	  → メイン画面で当該天体のEU月次収入から変換量を指定
## 	  → 1か月後、変換ロス率を差し引いた分だけ金属・レアメタル資源として受け取る
## 	  → プローブ量産技術のレベルが上がるほど変換ロス率が低下
##
## mining.gd（採掘の月次処理パターン）に倣うが、Miningが使い切りの新規発見天体を
## 対象にするのに対し、こちらはColonies.colonies上の既存の定着天体を対象にする。
## Coloniesと同じ天体集合を触るため、Miningのような上書き（_set_income）ではなく、
## Colonies.monthly_tick()が書き込んだ直後のbody.eu/metal/rare_metalに対して
## 加減算する（orbit_map.gdの呼び出し順序コメント参照）。

signal conversion_rate_changed(body_id: String, eu_per_month: float)

## 変換後の資源のうちレアメタルへ回す割合。核変換プローブ（軍事グレード）未研究の間は
## 0（全量メタル行き）——民生グレードは「Z≤20軽元素」止まりで、レアメタル相当の
## 重元素はresearch.md「軍事グレード：Z>50重元素の核変換を解禁」の範囲という設定に
## 対応させる。初期案の仮値でバランス調整対象。
const RARE_METAL_SHARE := 0.3

var conversion_rate: Dictionary = {}  # body_id -> float（プレイヤーが指定したEU/月）

## detail_panel.gd用：直近の変換実績。body_id -> {converted_eu, metal, rare_metal}
var _last_result: Dictionary = {}

func reset() -> void:
	conversion_rate = {}
	_last_result = {}

## その天体のコロニーが核変換宿主種を宿しているか（Colonies.colonies直接参照、
## evolved_species.gd _has_species()と同じ判定をbody_id起点で行う）。
func _has_nuclear_host(body_id: String) -> bool:
	var colony: Dictionary = Colonies.colonies.get(body_id, {})
	for entry in colony.get("species", []):
		if entry.key == "nuclear_host":
			return true
	return false

## detail_panel.gd用：この天体で変換量を指定できる状態か（核変換宿主種の定着＋
## 核変換プローブ（民生グレード）研究済み）。habitation.gd can_build_at()と同じ
## ガード方針。
func can_convert_at(body_id: String) -> bool:
	return Research.nuclear_probe_unlocked() and _has_nuclear_host(body_id)

func rate_for(body_id: String) -> float:
	return float(conversion_rate.get(body_id, 0.0))

## プレイヤーがメイン画面で変換量を指定する操作。can_convert_at()を満たさない天体では
## 常にfalseを返す。上限は指定時点では強制しない——月次のEU収入は変動するため、
## 実際の変換量はmonthly_tick()でmin(指定額, 当月のEU収入)にクランプする。
func set_conversion_rate(body_id: String, eu_per_month: float) -> bool:
	if not can_convert_at(body_id):
		return false
	var clamped: float = max(0.0, eu_per_month)
	if clamped <= 0.0:
		conversion_rate.erase(body_id)
	else:
		conversion_rate[body_id] = clamped
	conversion_rate_changed.emit(body_id, clamped)
	return true

func last_result_for(body_id: String) -> Dictionary:
	return _last_result.get(body_id, {})

## Colonies.monthly_tick()の直後・Economy.monthly_tick()の前に呼ぶ（orbit_map.gd参照）。
## body.eu/metal/rare_metalへの加減算はEconomy側の集計より先に確定させる必要がある。
func monthly_tick() -> void:
	_last_result = {}
	for body_id in conversion_rate.keys().duplicate():
		var rate: float = float(conversion_rate[body_id])
		if rate <= 0.0 or not can_convert_at(body_id):
			continue
		var body: Dictionary = Bodies.find_body(body_id)
		if body.is_empty():
			continue

		var body_eu = body.get("eu")
		var current_eu: float = float(body_eu) if body_eu != null else 0.0
		var actual: float = min(rate, current_eu)
		if actual <= 0.0:
			continue

		var loss_rate: float = Research.transmute_loss_rate()
		var converted: float = actual * (1.0 - loss_rate)
		var rare_share: float = RARE_METAL_SHARE if Research.max_transmutable_z() >= 999 else 0.0
		var converted_rare: float = converted * rare_share
		var converted_metal: float = converted - converted_rare

		body["eu"] = roundi(current_eu - actual)
		body["metal"] = roundi(float(body.get("metal", 0)) + converted_metal)
		if converted_rare > 0.0:
			body["rare_metal"] = roundi(float(body.get("rare_metal", 0)) + converted_rare)

		_last_result[body_id] = {
			"converted_eu": actual, "metal": converted_metal, "rare_metal": converted_rare,
		}

func get_save_state() -> Dictionary:
	return {"conversion_rate": conversion_rate}

func load_save_state(data: Dictionary) -> void:
	conversion_rate = data.get("conversion_rate", {}).duplicate()
