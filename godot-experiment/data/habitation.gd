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
## metal_cost/rare_cost：金属・レアメタルコスト（missions.gd MIGRATE_METAL_COST等と同じ
## 初期案の仮値）。「建物：中金属・小レア」（ジオデシックドームの「中・中」・移民船/
## コスモシェルの「大・大」より軽い）の帯に収まるよう、EU costにおおむね比例させた。
const FACILITIES := {
	"habitat": {
		"label": "居住区", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0, "pollution_per_month": 1.0,
		"metal_cost": 90.0, "rare_cost": 15.0,
	},
	"farm": {
		"label": "農場", "requires_tech": "migrant_ship",
		"cost": 2500.0, "upkeep": 10.0,
		"metal_cost": 60.0, "rare_cost": 10.0,
	},
	"power_plant": {
		"label": "発電所", "requires_tech": "migrant_ship",
		"cost": 2500.0, "upkeep": 10.0, "pollution_per_month": 1.0,
		"metal_cost": 60.0, "rare_cost": 10.0,
	},
	"purifier": {
		"label": "浄化施設", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0, "pollution_reduction_per_month": 6.0,
		"metal_cost": 90.0, "rare_cost": 15.0,
	},
	"stabilizer": {
		"label": "治安機構", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0, "stability_per_month": 4.0,
		"metal_cost": 90.0, "rare_cost": 15.0,
	},
	"comm_relay": {
		"label": "通信中継施設", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0,
		"metal_cost": 90.0, "rare_cost": 15.0,
	},
	## missions.gd「造船所（近い方から出発）」：この天体を経由地として、目的地に
	## 最も近い出発点をEarthと自動比較する（詳細はMissions.calc_travel_days参照）。
	## 自身の月次収支への効果は持たない（航行距離の短縮という別種の価値のため）。
	"shipyard": {
		"label": "造船所", "requires_tech": "migrant_ship",
		"cost": 3500.0, "upkeep": 15.0,
		"metal_cost": 110.0, "rare_cost": 20.0,
	},
	## 議会：人間居住地に社会・政治制度が無いのは不自然という判断から追加。治安機構
	## （物理的な緩和策）とは別枠の「統治の正統性」による政情値の直接的な引き上げとして、
	## stabilizerより明確に高い効果を持たせる。
	"parliament": {
		"label": "議会", "requires_tech": "migrant_ship",
		"cost": 6000.0, "upkeep": 25.0, "stability_per_month": 10.0,
		"metal_cost": 180.0, "rare_cost": 30.0,
	},
}

const GEODESIC_COST := 4000.0
const GEODESIC_UPKEEP := 20.0
const COSMO_SHELL_UPKEEP := 200.0
## ジオデシックドームは「金属・レアとも中」。コスモシェルは天体全体を覆う分、
## 下のcosmo_shell_metal/rare_cost()がこの単価にエリア数を掛けて自然に「大・大」になる
## （EU側のGEODESIC_COST×area_count×COSMO_SHELL_DISCOUNTと同じ考え方）。
const GEODESIC_METAL_COST := 100.0
const GEODESIC_RARE_COST := 30.0

## research.gd・missions.gdと同じ「コストは即時徴収・完了は日数待ち」パターン（tick_day()参照）。
## 以前は建設ボタンを押した瞬間に即完成していたが、研究・派遣・移民は全部日数がかかる中で
## 建造だけが唯一の例外だったため揃える。ジオデシックはgeodesic_domeの研究dev_days(30)、
## コスモシェルはcosmo_shellの研究dev_days(90)と同じ日数にして体感を揃えた。
const GEODESIC_BUILD_DAYS := 30
const FACILITY_BUILD_DAYS := 20
const COSMO_SHELL_BUILD_DAYS := 90

## コスモシェルは天体全体を一括で被覆するため、GEODESIC_COSTのエリア単価を基準に
## area_countへスケールさせる（一括投資扱いでジオデシックを1つずつ建てるより15%割安）。
## 旧仮値の60000 EUは地球圏サイズ（area_count=16相当）でおおむね揃うよう係数を選んだ
## （4000×16×0.85=54400）。小天体ほど安く、大天体ほど高くなる。
const COSMO_SHELL_DISCOUNT := 0.85

func cosmo_shell_cost(body_id: String) -> float:
	var area_count: int = Bodies.area_count(Bodies.find_body(body_id))
	return GEODESIC_COST * float(area_count) * COSMO_SHELL_DISCOUNT

func cosmo_shell_metal_cost(body_id: String) -> float:
	var area_count: int = Bodies.area_count(Bodies.find_body(body_id))
	return GEODESIC_METAL_COST * float(area_count) * COSMO_SHELL_DISCOUNT

func cosmo_shell_rare_cost(body_id: String) -> float:
	var area_count: int = Bodies.area_count(Bodies.find_body(body_id))
	return GEODESIC_RARE_COST * float(area_count) * COSMO_SHELL_DISCOUNT

## body_id -> {cosmo_shell: bool, areas: Array, population: float, stability: float}。
## areasの各要素は{structure: ""|"geodesic", facility: ""|FACILITIES.keys()}の2層構造――
## ジオデシックドームは「そのエリアをテラスフィア化する被覆」であり、そこに建てる
## 居住区・農場等の実際の施設とは別スロットとして持つ（同じスロットにすると、ドーム
## 自身がスロットを占有してエリアが二度と使えなくなってしまうため）。
## エリア数はBodies.area_count(body)から決まる（habitation.md「エリア数の算出」）。
var zones: Dictionary = {}

## key -> {body_id, kind("geodesic"|"facility"|"cosmo_shell"), area_index(cosmo_shellは-1),
## facility_key(facilityのみ), days_left, total_days}。Research.in_progressと同じ形。
var in_progress: Dictionary = {}

func reset() -> void:
	zones = {}
	in_progress = {}

func get_save_state() -> Dictionary:
	return {"zones": zones, "in_progress": in_progress}

func load_save_state(data: Dictionary) -> void:
	zones = data.get("zones", {}).duplicate(true)
	in_progress = data.get("in_progress", {}).duplicate(true)

func _area_build_key(body_id: String, area_index: int, kind: String) -> String:
	return "%s#%d#%s" % [body_id, area_index, kind]

func _cosmo_shell_build_key(body_id: String) -> String:
	return "%s#cosmo_shell" % body_id

## detail_panel.gdのエリアグリッド・ポップアップ表示用。無ければ空Dictionaryを返す。
func geodesic_building_at(body_id: String, area_index: int) -> Dictionary:
	return in_progress.get(_area_build_key(body_id, area_index, "geodesic"), {})

func facility_building_at(body_id: String, area_index: int) -> Dictionary:
	return in_progress.get(_area_build_key(body_id, area_index, "facility"), {})

func cosmo_shell_building(body_id: String) -> Dictionary:
	return in_progress.get(_cosmo_shell_build_key(body_id), {})

## Research.tick_day()と同じ日次パターン。orbit_map.gdの日次ループから呼ぶ。
func tick_day() -> void:
	var completed: Array = []
	for key in in_progress:
		in_progress[key].days_left -= 1
		if in_progress[key].days_left <= 0:
			completed.append(key)
	for key in completed:
		var entry: Dictionary = in_progress[key]
		in_progress.erase(key)
		var zone: Dictionary = get_zone(entry.body_id)
		match entry.kind:
			"geodesic":
				zone.areas[entry.area_index].structure = "geodesic"
			"facility":
				zone.areas[entry.area_index].facility = entry.facility_key
			"cosmo_shell":
				zone.cosmo_shell = true
		zone_changed.emit(entry.body_id)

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

## 天体のどこかにテラスフィア環境があるか（コスモシェル／天体の自然環境／いずれかの
## エリアの自前ドーム）。area_has_terasphere()は「そのエリア単体」の判定だが、移民船の
## 着陸可否（can_migrate）のような天体全体の判定にはこちらを使う。
func has_terasphere_coverage(body_id: String) -> bool:
	var zone: Dictionary = get_zone(body_id)
	if zone.cosmo_shell:
		return true
	if Bodies.is_natural_terasphere(Bodies.find_body(body_id)):
		return true
	for a in zone.areas:
		if a.structure == "geodesic":
			return true
	return false

## missions.gd「造船所（近い方から出発）」用：造船所を持つ天体のidと軌道月数を集める。
## body_idも返すのは、missions.gdが実際にどの天体から出発するかをミッション自身に
## 記録し、orbit_map.gdの船マーカー描画が地球圏固定ではなく正しい出発地から描けるように
## するため（以前はcalc_travel_days()が日数計算にだけ造船所を反映し、出発地idは
## どこにも残らなかったため、見た目は常に地球圏発のまま、という不具合があった）。
func shipyard_bodies() -> Array:
	var result: Array = []
	for body_id in zones.keys():
		var zone: Dictionary = zones[body_id]
		for a in zone.areas:
			if a.facility == "shipyard":
				result.append({"body_id": body_id, "months": Bodies.get_orbit_months(Bodies.find_body(body_id))})
				break
	return result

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

## ジオデシックドームはエリア単位（design/habitation.md「施設（エリア＝建物スロット）」）。
## すでにテラスフィア相当（自前ドーム／天体の自然環境／コスモシェル）のエリアは
## 二重投資の意味が無いため建設不可とする。
##
## Colonies.has_colony()＝菌の定着済みも前提にする。以前は調査済みでさえあれば
## 定着ゼロの天体にもいきなり人間のドームを建てられ、habitation.md冒頭の
## 「菌類の拡大が人間文明の拡大を伴走させる」という設計意図と矛盾していた。
func can_build_geodesic_at(body_id: String, area_index: int) -> bool:
	if not Bodies.find_body(body_id).get("explored", false):
		return false
	if not Colonies.has_colony(body_id):
		return false
	if Research.level_of("geodesic_dome") <= 0:
		return false
	var zone: Dictionary = get_zone(body_id)
	if area_index < 0 or area_index >= zone.areas.size():
		return false
	if area_has_terasphere(body_id, area_index):
		return false
	if in_progress.has(_area_build_key(body_id, area_index, "geodesic")):
		return false
	return Economy.can_afford(GEODESIC_COST, GEODESIC_METAL_COST, GEODESIC_RARE_COST)

func build_geodesic_at(body_id: String, area_index: int) -> bool:
	if not can_build_geodesic_at(body_id, area_index):
		return false
	if not Economy.spend_all(GEODESIC_COST, GEODESIC_METAL_COST, GEODESIC_RARE_COST):
		return false
	in_progress[_area_build_key(body_id, area_index, "geodesic")] = {
		"body_id": body_id, "kind": "geodesic", "area_index": area_index,
		"days_left": GEODESIC_BUILD_DAYS, "total_days": GEODESIC_BUILD_DAYS,
	}
	zone_changed.emit(body_id)
	return true

## 通常施設（居住区・農場・発電所・浄化施設・治安機構・通信中継施設）。テラスフィア
## 相当のエリア（ジオデシックドーム被覆／天体の自然環境／コスモシェル）が前提
## （habitation.md「施設（エリア＝建物スロット）」）。どのエリアに置くかはプレイヤーが
## 明示的に選ぶ（detail_panel.gdのエリアグリッド・ポップアップ参照）。
func can_build_at(body_id: String, area_index: int, facility_key: String) -> bool:
	if not FACILITIES.has(facility_key):
		return false
	if not Bodies.find_body(body_id).get("explored", false):
		return false
	if not Colonies.has_colony(body_id):
		return false
	var spec: Dictionary = FACILITIES[facility_key]
	var req_tech: String = spec.get("requires_tech", "")
	if req_tech != "" and Research.level_of(req_tech) <= 0:
		return false
	var zone: Dictionary = get_zone(body_id)
	if area_index < 0 or area_index >= zone.areas.size():
		return false
	if zone.areas[area_index].facility != "":
		return false
	if not area_has_terasphere(body_id, area_index):
		return false
	if in_progress.has(_area_build_key(body_id, area_index, "facility")):
		return false
	return Economy.can_afford(float(spec.cost), float(spec.get("metal_cost", 0.0)), float(spec.get("rare_cost", 0.0)))

func build_at(body_id: String, area_index: int, facility_key: String) -> bool:
	if not can_build_at(body_id, area_index, facility_key):
		return false
	var spec: Dictionary = FACILITIES[facility_key]
	if not Economy.spend_all(float(spec.cost), float(spec.get("metal_cost", 0.0)), float(spec.get("rare_cost", 0.0))):
		return false
	in_progress[_area_build_key(body_id, area_index, "facility")] = {
		"body_id": body_id, "kind": "facility", "area_index": area_index,
		"facility_key": facility_key, "days_left": FACILITY_BUILD_DAYS, "total_days": FACILITY_BUILD_DAYS,
	}
	zone_changed.emit(body_id)
	return true

## コスモシェルはエリアを消費しない天体単位のメガストラクチャー（habitation.md
## 「トリガー条件・コスモシェルの規模」）。既存のジオデシックへの投資は持ち越されない
## （アップグレード時の扱い＝A案、コスト減免ロジックは作らない）。
func can_build_cosmo_shell(body_id: String) -> bool:
	if not Bodies.find_body(body_id).get("explored", false):
		return false
	if not Colonies.has_colony(body_id):
		return false
	if Research.level_of("cosmo_shell") <= 0:
		return false
	var zone: Dictionary = get_zone(body_id)
	if zone.cosmo_shell:
		return false
	if in_progress.has(_cosmo_shell_build_key(body_id)):
		return false
	return Economy.can_afford(
		cosmo_shell_cost(body_id), cosmo_shell_metal_cost(body_id), cosmo_shell_rare_cost(body_id)
	)

func build_cosmo_shell(body_id: String) -> bool:
	if not can_build_cosmo_shell(body_id):
		return false
	if not Economy.spend_all(
		cosmo_shell_cost(body_id), cosmo_shell_metal_cost(body_id), cosmo_shell_rare_cost(body_id)
	):
		return false
	in_progress[_cosmo_shell_build_key(body_id)] = {
		"body_id": body_id, "kind": "cosmo_shell", "area_index": -1,
		"days_left": COSMO_SHELL_BUILD_DAYS, "total_days": COSMO_SHELL_BUILD_DAYS,
	}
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
## テラスフィア環境が無い天体には送れない（habitat自体がテラスフィアのエリアにしか
## 建てられないため通常は既に満たされるが、天然テラスフィアが汚染悪化等で後から失われた
## 場合に、既存の居住区の空き容量だけを根拠に移民を続けさせないための明示チェック）。
func can_migrate(body_id: String) -> bool:
	if Research.level_of("migrant_ship") <= 0:
		return false
	if not has_terasphere_coverage(body_id):
		return false
	if population_capacity(body_id) <= get_zone(body_id).population:
		return false
	return find_migration_source(Research.population_per_ship(), body_id) != ""

## missions.gd start_migration()用。移民船が運ぶ人口は湧いて出るのではなく、その時点で
## 最も人口の多い管理区域（exclude_idの行き先自身は除く）から引く――地球圏（chronos）に
## 固定しないのは、将来他天体の人口が地球を上回った場合にも自然に人口の分散元が
## 切り替わるようにするため。pressure.mdの「配線・接続の概念は持たせず」方針に沿い、
## 複数天体にまたがる按分は行わない（1隻の輸送は必ず単一の送り出し元を持つ）。
## amountぶんの人口を持つ天体が無ければ""を返す（＝移民不可）。
func find_migration_source(amount: float, exclude_id: String = "") -> String:
	var best_id: String = ""
	var best_pop: float = 0.0
	for body_id in zones.keys():
		if body_id == exclude_id:
			continue
		var pop: float = zones[body_id].population
		if pop > best_pop:
			best_pop = pop
			best_id = body_id
	if best_pop < amount:
		return ""
	return best_id

func remove_population(body_id: String, amount: float) -> void:
	var zone: Dictionary = get_zone(body_id)
	zone.population = max(0.0, zone.population - amount)
	zone_changed.emit(body_id)

func add_population(body_id: String, amount: float) -> void:
	var zone: Dictionary = get_zone(body_id)
	zone.population = min(population_capacity(body_id), zone.population + amount)
	zone_changed.emit(body_id)

## 月次のEU維持費合計。FACILITIES[key].upkeep・GEODESIC_UPKEEP・COSMO_SHELL_UPKEEPは
## データとしては元々存在していたが、どこからも参照されておらず実質無料だった
## （建てた後は収入だけが積み上がり続け、特にテラフォーミングの完了待ちのように
## プレイヤー操作が無い期間にEU・金属・レアが使い道なく溜まり続ける一因になっていた）。
## economy.gd monthly_tick()がこれを月次収入から差し引く。
func total_upkeep() -> float:
	var sum: float = 0.0
	for body_id in zones.keys():
		var zone: Dictionary = zones[body_id]
		if zone.cosmo_shell:
			sum += COSMO_SHELL_UPKEEP
		for a in zone.areas:
			if a.structure == "geodesic":
				sum += GEODESIC_UPKEEP
			if a.facility != "":
				sum += float(FACILITIES[a.facility].get("upkeep", 0.0))
	return sum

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
		var parliament_count := 0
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
				"parliament": parliament_count += 1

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
		## ドーム・コスモシェルで密閉された区域は外界の環境変化から隔離される（汚染濃度と
		## 同じ扱い、上記has_structure参照）。天体の自然環境にそのまま依存している場合のみ、
		## 5軸の危険度（テラスフィア閾値からの超過分）を政情不安として反映する。
		if not has_structure:
			var axes: Dictionary = body.get("axes", {})
			var severity := 0.0
			for axis in ["temp", "pressure", "radiation", "acid"]:
				severity = max(severity, float(axes.get(axis, 0.0)) - Bodies.TERASPHERE_AXIS_THRESHOLD)
			stability -= 0.1 * severity
		stability += float(stabilizer_count) * 4.0
		stability += float(parliament_count) * 10.0
		## 惑星連盟発足後（design/habitation.md「惑星連盟と通信ネットワーク」）、スノーライン
		## 以遠かつ通信中継施設のカバー外の管理区域は「通信途絶時の海賊行為」ぶんの政情値を失う。
		## 新規メカニクスを作らず、既存の政情値低下→危機系イベント発火率上昇のパターンに
		## そのまま乗せる。
		if Federation.formed and zone.population > 0.0 and Bodies.is_beyond_snow_line(body) \
				and not Federation.has_comm_coverage(body_id):
			stability -= Federation.UNCOVERED_ZONE_STABILITY_PENALTY
		zone.stability = clamp(stability, 0.0, 100.0)
