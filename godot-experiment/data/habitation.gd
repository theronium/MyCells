extends Node

## design/habitation.md「管理区域」相当のオートロード。Coloniesが菌側のコロニーを
## body_idごとに管理するのと対称に、人間側の構造物・エリア施設・人口・政情値を管理する。
##
## ジオデシックドーム・コスモシェルは「テラスフィア環境を提供するプロパティを持つ建造物」
## として扱い、天体の環境データ（Bodies側のaxes）は一切書き換えない
## （environment.md「テラスフィア」のデータ設計上の注意を参照）。

signal zone_changed(body_id: String)

const HABITAT_POPULATION_CAPACITY := 100.0

## label：表示名。requires_tech：Research.level_of(tech_id)>0が建設条件（""は常時可）。
## cost/upkeep：EU一括（建設）＋月次継続コスト。pollution_per_month/pollution_reduction_
## per_month/stability_per_month：monthly_tick()が使う効果値。
const FACILITIES := {
	"habitat": {
		"label": "居住区", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0, "pollution_per_month": 1.0,
	},
	"farm": {
		"label": "農場", "requires_tech": "migrant_ship",
		"cost": 2500.0, "upkeep": 10.0,
	},
	"power_plant": {
		"label": "発電所", "requires_tech": "migrant_ship",
		"cost": 2500.0, "upkeep": 10.0, "pollution_per_month": 1.0,
	},
	"purifier": {
		"label": "浄化施設", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0, "pollution_reduction_per_month": 6.0,
	},
	"stabilizer": {
		"label": "安定化施設", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0, "stability_per_month": 4.0,
	},
	"comm_relay": {
		"label": "通信中継施設", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0,
	},
}

const GEODESIC_COST := 4000.0
const GEODESIC_UPKEEP := 20.0
const COSMO_SHELL_COST := 60000.0
const COSMO_SHELL_UPKEEP := 200.0

## body_id -> {cosmo_shell: bool, areas: Array, population: float, stability: float}。
## areasの各要素は{structure: ""|"geodesic", facility: ""|FACILITIES.keys()}の2層構造――
## ジオデシックドームは「そのエリアをテラスフィア化する被覆」であり、そこに建てる
## 居住区・農場等の実際の施設とは別スロットとして持つ（同じスロットにすると、ドーム
## 自身がスロットを占有してエリアが二度と使えなくなってしまうため）。
## エリア数はBodies.area_count(body)から決まる（habitation.md「エリア数の算出」）。
var zones: Dictionary = {}

func reset() -> void:
	zones = {}

func get_save_state() -> Dictionary:
	return {"zones": zones}

func load_save_state(data: Dictionary) -> void:
	zones = data.get("zones", {}).duplicate(true)

## 存在しなければ天体のarea_countぶんの空きエリアで新規作成する。既存分もarea_countが
## 増えていれば（研究等での将来拡張）追いエリアを補充する。減ることは無い前提。
func get_zone(body_id: String) -> Dictionary:
	if not zones.has(body_id):
		zones[body_id] = {"cosmo_shell": false, "areas": [], "population": 0.0, "stability": 100.0}
	var zone: Dictionary = zones[body_id]
	var count: int = Bodies.area_count(Bodies.find_body(body_id))
	while zone.areas.size() < count:
		zone.areas.append({"structure": "", "facility": ""})
	return zone

func has_zone_data(body_id: String) -> bool:
	return zones.has(body_id)

## そのエリアがテラスフィア相当か（コスモシェル／天体の自然環境／そのエリア自身の
## ジオデシックドーム、のいずれか）。habitation.md「トリガー条件・コスモシェルの規模」
## ／environment.md「テラスフィア」参照。
func area_has_terasphere(body_id: String, area_index: int) -> bool:
	var zone: Dictionary = get_zone(body_id)
	if zone.cosmo_shell:
		return true
	if Bodies.is_natural_terasphere(Bodies.find_body(body_id)):
		return true
	if area_index < 0 or area_index >= zone.areas.size():
		return false
	return zone.areas[area_index].structure == "geodesic"

## 管理区域として成立しているか（コスモシェルか、いずれかのエリアに構造物／施設があるか）。
## habitation.md「管理区域」の効果（工場建設・基地化解禁、産出効率上昇等）の判定に使う。
func has_managed_zone(body_id: String) -> bool:
	if not zones.has(body_id):
		return false
	var zone: Dictionary = zones[body_id]
	if zone.cosmo_shell:
		return true
	for a in zone.areas:
		if a.structure != "" or a.facility != "":
			return true
	return false

## ジオデシックドーム用：構造物スロットが空いているエリアを1つ選ぶ。
func _first_area_without_structure(zone: Dictionary) -> int:
	for i in range(zone.areas.size()):
		if zone.areas[i].structure == "":
			return i
	return -1

## 通常施設用：施設スロットが空き、かつテラスフィア相当のエリアを1つ選ぶ。
func _first_terasphere_area_without_facility(body_id: String, zone: Dictionary) -> int:
	for i in range(zone.areas.size()):
		if zone.areas[i].facility == "" and area_has_terasphere(body_id, i):
			return i
	return -1

func can_build_geodesic(body_id: String) -> bool:
	if not Bodies.find_body(body_id).get("explored", false):
		return false
	if Research.level_of("geodesic_dome") <= 0:
		return false
	var zone: Dictionary = get_zone(body_id)
	if _first_area_without_structure(zone) == -1:
		return false
	return Economy.total_eu >= GEODESIC_COST

func build_geodesic(body_id: String) -> bool:
	if not can_build_geodesic(body_id):
		return false
	if not Economy.spend(GEODESIC_COST):
		return false
	var zone: Dictionary = get_zone(body_id)
	var area_index: int = _first_area_without_structure(zone)
	zone.areas[area_index].structure = "geodesic"
	zone_changed.emit(body_id)
	return true

## 通常施設（居住区・農場・発電所・浄化施設・安定化施設・通信中継施設）。テラスフィア
## 相当のエリア（ジオデシックドーム被覆／天体の自然環境／コスモシェル）が前提
## （habitation.md「施設（エリア＝建物スロット）」）。空きエリアは自動で1つ選ぶ
## （pressure.mdの「配線・接続の概念は持たせず」方針に沿い、プレイヤーに個別のエリア
## 座標指定はさせない）。
func can_build(body_id: String, facility_key: String) -> bool:
	if not FACILITIES.has(facility_key):
		return false
	if not Bodies.find_body(body_id).get("explored", false):
		return false
	var spec: Dictionary = FACILITIES[facility_key]
	var req_tech: String = spec.get("requires_tech", "")
	if req_tech != "" and Research.level_of(req_tech) <= 0:
		return false
	var zone: Dictionary = get_zone(body_id)
	if _first_terasphere_area_without_facility(body_id, zone) == -1:
		return false
	return Economy.total_eu >= float(spec.cost)

func build(body_id: String, facility_key: String) -> bool:
	if not can_build(body_id, facility_key):
		return false
	var spec: Dictionary = FACILITIES[facility_key]
	if not Economy.spend(float(spec.cost)):
		return false
	var zone: Dictionary = get_zone(body_id)
	var area_index: int = _first_terasphere_area_without_facility(body_id, zone)
	zone.areas[area_index].facility = facility_key
	zone_changed.emit(body_id)
	return true

## コスモシェルはエリアを消費しない天体単位のメガストラクチャー（habitation.md
## 「トリガー条件・コスモシェルの規模」）。既存のジオデシックへの投資は持ち越されない
## （アップグレード時の扱い＝A案、コスト減免ロジックは作らない）。
func can_build_cosmo_shell(body_id: String) -> bool:
	if not Bodies.find_body(body_id).get("explored", false):
		return false
	if Research.level_of("cosmo_shell") <= 0:
		return false
	var zone: Dictionary = get_zone(body_id)
	if zone.cosmo_shell:
		return false
	return Economy.total_eu >= COSMO_SHELL_COST

func build_cosmo_shell(body_id: String) -> bool:
	if not can_build_cosmo_shell(body_id):
		return false
	if not Economy.spend(COSMO_SHELL_COST):
		return false
	var zone: Dictionary = get_zone(body_id)
	zone.cosmo_shell = true
	zone_changed.emit(body_id)
	return true

func population_capacity(body_id: String) -> float:
	var zone: Dictionary = get_zone(body_id)
	var habitats: int = 0
	for a in zone.areas:
		if a.facility == "habitat":
			habitats += 1
	return habitats * HABITAT_POPULATION_CAPACITY

## research.md「移民実施（ミッションフロー）」：居住区が無ければそもそも移民先として選べない。
func can_migrate(body_id: String) -> bool:
	if Research.level_of("migrant_ship") <= 0:
		return false
	return population_capacity(body_id) > get_zone(body_id).population

func add_population(body_id: String, amount: float) -> void:
	var zone: Dictionary = get_zone(body_id)
	zone.population = min(population_capacity(body_id), zone.population + amount)
	zone_changed.emit(body_id)

## 月次の汚染濃度・政情値増減（habitation.md「汚染濃度」「政情値」）。信仰度／感応度の
## ミスマッチ（culture.md連携）は将来拡張のため未実装。バランスは初期案の仮値。
func monthly_tick() -> void:
	for body_id in zones.keys():
		var zone: Dictionary = zones[body_id]
		var body: Dictionary = Bodies.find_body(body_id)
		if body.is_empty():
			continue

		var habitat_count := 0
		var power_plant_count := 0
		var purifier_count := 0
		var farm_count := 0
		var stabilizer_count := 0
		var has_structure: bool = zone.cosmo_shell
		for a in zone.areas:
			if a.structure == "geodesic":
				has_structure = true
			match a.facility:
				"habitat": habitat_count += 1
				"power_plant": power_plant_count += 1
				"purifier": purifier_count += 1
				"farm": farm_count += 1
				"stabilizer": stabilizer_count += 1

		var pollution: float = float(body.get("pollution", 0.0))
		pollution += float(habitat_count + power_plant_count) * 1.0
		pollution -= float(purifier_count) * 6.0
		if has_structure:
			pollution -= 2.0
		body["pollution"] = max(0.0, pollution)

		var stability: float = zone.stability
		var capacity: float = population_capacity(body_id)
		if capacity > 0.0:
			stability -= 0.1 * (zone.population / capacity)
		if farm_count == 0:
			stability -= 2.0
		if power_plant_count == 0:
			stability -= 2.0
		stability -= 0.05 * float(body.get("pollution", 0.0))
		stability += float(stabilizer_count) * 4.0
		zone.stability = clamp(stability, 0.0, 100.0)
