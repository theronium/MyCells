extends Node

## design/research.md「元素鋳造ブランチ（トポロジカル鋳型）」の最小実装（出典wiim_124）。
## 分散コヒーレント収穫網（research.gd coherent_harvest_array）・FTL理論導出済み
## （Research.ftl_unlocked()）・太陽依存型宙域展開が一定規模到達、の3条件が揃って
## 初めて意味を持つ終盤ブランチ（design/galaxy.md「宙域コロニーの操作」元素鋳造の行）。
##
## 「鋳型ごとに1元素」（design/research.md）を、元素ごとに個別購入する固定生産の
## カタログとして実装する。鋳型自体の維持コストは持たせない——維持コストは
## SpaceExpansion（分散コヒーレント収穫網＝太陽依存型展開）側が既に負っており
## （design/research.md「収穫網が稼働...以後EU建ての維持コストが発生」）、二重に
## 課さない。ネットワーク条件（can_unlock）を満たさなくなった月は生産が止まるだけで、
## 建造済みの鋳型自体が失われることはない（「一度建てれば壊れない」という位置づけ）。

const AREA_THRESHOLD_FOR_CASTING := 30.0

## 初期案の仮値。軽元素（炭素・鉄）はメタルへ、重元素（金・ウラン）はレアメタルへ
## という配分は、research.gd「核変換プローブ」のZ≤20→メタル／Z>50→レアメタルという
## 区分と同じ思想を踏襲する。
const ELEMENTS := {
	"carbon": {
		"label": "炭素鋳型", "build_eu": 30000.0, "build_metal": 500.0, "build_rare": 0.0,
		"monthly_metal": 25.0, "monthly_rare": 0.0,
	},
	"iron": {
		"label": "鉄鋳型", "build_eu": 60000.0, "build_metal": 800.0, "build_rare": 0.0,
		"monthly_metal": 50.0, "monthly_rare": 0.0,
	},
	"gold": {
		"label": "金鋳型", "build_eu": 150000.0, "build_metal": 1500.0, "build_rare": 200.0,
		"monthly_metal": 0.0, "monthly_rare": 20.0,
	},
	"uranium": {
		"label": "ウラン鋳型", "build_eu": 250000.0, "build_metal": 3000.0, "build_rare": 500.0,
		"monthly_metal": 0.0, "monthly_rare": 35.0,
	},
}

var built_molds: Dictionary = {}  # element_key -> true（建造済みかどうか）

func reset() -> void:
	built_molds = {}

## design/galaxy.md「元素鋳造」解禁条件の複合チェック（tech.requiresでは表現できない
## SpaceExpansionの型・面積というゲーム状態条件を含むため、research.gdの
## coherent_harvest_array_unlocked()と合わせてここで判定する）。
func can_unlock() -> bool:
	return (
		Research.coherent_harvest_array_unlocked()
		and Research.ftl_unlocked()
		and SpaceExpansion.kind == "free"
		and SpaceExpansion.generated_area >= AREA_THRESHOLD_FOR_CASTING
	)

func has_mold(element_key: String) -> bool:
	return built_molds.has(element_key)

func can_build_mold(element_key: String) -> bool:
	return can_unlock() and ELEMENTS.has(element_key) and not has_mold(element_key)

func build_mold(element_key: String) -> bool:
	if not can_build_mold(element_key):
		return false
	var spec: Dictionary = ELEMENTS[element_key]
	if not Economy.spend_all(spec.build_eu, spec.get("build_metal", 0.0), spec.get("build_rare", 0.0)):
		return false
	built_molds[element_key] = true
	return true

## can_unlock()を満たさない月（収穫網の面積が維持費未払いで縮んだ等）は生産を休止する
## だけで、建造済みの鋳型（built_molds）自体は消えない。
func monthly_tick() -> void:
	if not can_unlock():
		return
	for element_key in built_molds:
		var spec: Dictionary = ELEMENTS.get(element_key, {})
		if spec.is_empty():
			continue
		Economy.grant(0.0, spec.get("monthly_metal", 0.0), spec.get("monthly_rare", 0.0))

func get_save_state() -> Dictionary:
	return {"built_molds": built_molds}

func load_save_state(data: Dictionary) -> void:
	built_molds = data.get("built_molds", {}).duplicate()
