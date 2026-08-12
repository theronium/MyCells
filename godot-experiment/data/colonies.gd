extends Node

## gameloop.md④天体表面フェーズ相当。天体1つ＝コロニー1つだが、コロニー内には複数株が
## 同居できる（mechanics.md「胞子の封入ルール」＝1つの胞子に複数系統が封入される、に対応）。
## design/species.md「適合率の算出式」「適合率が生産・増殖に与える影響」を使い、株ごとに
## 適合率・個体数・エネルギー/資源産出を個別計算してから天体単位で合算する。
## 結果はbody.eu/body.metal/body.rare_metalに書き込むため、economy.gdの既存のΣ集計は
## フィールドを追加するだけで再利用できる。

signal colony_changed(body_id: String)
## テラフォーミング進捗(body.terraform_progress)が0%から動き出した瞬間（1回のみ）に発火する。
## TODO.md「他の天体もテラフォーミングを実行」に残っていた「金星のような最初から進行中
## ではなく、プレイヤーが派遣した瞬間からゼロ%スタートするケースのUI導線」に対応する
## （Habitation.riot_startedと同じ「発生の瞬間だけ通知」パターン）。
signal terraform_started(body_id: String)

const INITIAL_POP := 20.0
const POP_CAP := 1000.0
const BASE_GROWTH_RATE := 0.08         # 月あたり、株・適合率補正前
const BASE_ENERGY_PER_POP := 0.05      # 個体あたりEU/月、株・適合率補正前
## missions.gd/habitation.gdへ金属・レアコストを導入した後の実プレイで、産出量が消費量を
## 圧倒的に上回っていたため縮小（0.02→0.006・0.008→0.002）。当初（月・火星の序盤）は
## 「足りないくらい」を狙った初期案の仮値──不足するとevents.gdのイベント報酬（先渡し分）と
## 実際の採取の両方に意味が出る。
const BASE_METAL_PER_POP := 0.006      # 個体あたり金属/月、株・適合率補正前
const BASE_RARE_METAL_PER_POP := 0.002 # 個体あたりレアメタル/月、株・適合率補正前
const TERRAFORM_PROGRESS_PER_MONTH := 0.6  # mod=1.0（適合率80%以上）時の月あたり進捗%

var colonies: Dictionary = {}  # body_id -> {"species": [{key, label, population}, ...]}

## 初回派遣・増援どちらもこれで受ける。既にコロニーがあれば新規株を追加し、
## 既存株が再送されたらpopulationを合算する（丸ごと上書きはしない）。
## pop：1株あたりの個体数（省略時INITIAL_POP＝通常の派遣ミッション1回ぶん）。
## main.gdのニューゲーム初期配置（金星の耐久株・エウロパの代謝株）だけ、通常より
## 大きい値を渡す（詳細はmain.gd側のコメント参照）。
func start_colony(body_id: String, species_keys: Array, species_labels: Array, pop: float = INITIAL_POP) -> void:
	if not colonies.has(body_id):
		colonies[body_id] = {"species": []}
	var species: Array = colonies[body_id].species
	for i in range(species_keys.size()):
		var key: String = species_keys[i]
		var existing = null
		for entry in species:
			if entry.key == key:
				existing = entry
				break
		if existing != null:
			existing.population += pop
		else:
			species.append({"key": key, "label": species_labels[i], "population": pop})

func has_colony(body_id: String) -> bool:
	return colonies.has(body_id)

func get_colony(body_id: String) -> Dictionary:
	return colonies.get(body_id, {})

## 「ニューゲーム」用。
func reset() -> void:
	colonies = {}

func monthly_tick() -> void:
	for body_id in colonies.keys():
		var colony: Dictionary = colonies[body_id]
		var body: Dictionary = Bodies.find_body(body_id)
		if body.is_empty():
			continue

		var comp_key: String = body.get("composition", "")
		var energy_mult: float = Bodies.composition_energy_multiplier(comp_key)
		var metal_mult: float = Bodies.composition_metal_multiplier(comp_key)
		var rare_metal_mult: float = Bodies.composition_rare_metal_multiplier(comp_key)

		var total_energy := 0.0
		var total_metal := 0.0
		var total_rare_metal := 0.0
		var status: Array = []

		for entry in colony.species:
			var strain: Dictionary = Evolved.find_any(entry.key)
			if strain.is_empty():
				continue

			var compat: float = Compat.effective_compatibility(body, strain, entry)
			var mod: float = Compat.production_modifier(compat)
			var growth_mod: float = Compat.growth_modifier(compat)

			entry.population = clamp(
				entry.population * (1.0 + BASE_GROWTH_RATE * strain.growth_level * growth_mod), 0.0, POP_CAP
			)

			total_energy += BASE_ENERGY_PER_POP * strain.energy_level * entry.population * mod * energy_mult
			total_metal += BASE_METAL_PER_POP * strain.metal_level * entry.population * mod * metal_mult
			total_rare_metal += BASE_RARE_METAL_PER_POP * strain.rare_metal_level * entry.population * mod * rare_metal_mult

			status.append({"label": entry.label, "population": entry.population, "compat": compat})

		# 群崩壊（Compat.growth_modifier()の20%未満）で個体数が実質ゼロまで減った株は
		# コロニーから取り除く──0近くまで減った後もentry自体が残り続けると、一覧に
		# 「個体数0の株」がいつまでも表示され続けてしまう（species_statusは上のappendで
		# 既に今月分のスナップショットを取り終えているため、ここで消しても表示上の
		# 消滅タイミングと矛盾しない）。
		colony.species = colony.species.filter(func(e): return e.population > 1.0)

		body["eu"] = roundi(total_energy)
		body["metal"] = roundi(total_metal)
		body["rare_metal"] = roundi(total_rare_metal)
		# 単一のbody.compatは複数株では意味が薄れるため、株ごとの内訳配列に置き換える（detail_panel.gd参照）
		body["species_status"] = status

		if body.get("purpose", "") == "改":
			_advance_terraform(body_id, body, colony)

		# 適応（フラグ）・進化種の発現（新規populationエントリ）判定。生産計算の後に行うことで、
		# 今月新しく増えたエントリ・付いたフラグは来月から効果を持つ（同月内の二重反映を避ける）。
		Evolved.check_adaptations(body, colony)
		Evolved.check_emergence(body, colony)

		colony_changed.emit(body_id)

## evolved_species.gdのterraform_axis_group（"atmosphere"＝大気産生種、"sulfur"＝硫黄代謝種等）
## ごとに独立して進捗を進める（design/species.md「役割ごとに完了条件の担当が分かれている」）。
## 該当グループの進化種が誰もコロニーにいなければ、そのグループの進捗は止まったままになる。
func _advance_terraform(body_id: String, body: Dictionary, colony: Dictionary) -> void:
	var prev_overall: float = float(body.get("terraform_progress", 0.0))
	var group_stats: Dictionary = {}  # group -> {weighted_mod_sum, total_pop}
	for entry in colony.species:
		var group: String = Evolved.terraform_axis_group(entry.key)
		if group == "":
			continue
		var strain: Dictionary = Evolved.find_any(entry.key)
		if strain.is_empty():
			continue
		var compat: float = Compat.effective_compatibility(body, strain, entry)
		var mod: float = Compat.production_modifier(compat)
		if not group_stats.has(group):
			group_stats[group] = {"weighted_mod_sum": 0.0, "total_pop": 0.0}
		group_stats[group].weighted_mod_sum += mod * entry.population
		group_stats[group].total_pop += entry.population

	var stored: Dictionary = body.get("terraform_progress_by_group", {})
	for group in group_stats:
		if group_stats[group].total_pop <= 0.0:
			continue
		var avg_mod: float = group_stats[group].weighted_mod_sum / group_stats[group].total_pop
		var prev: float = float(stored.get(group, 0.0))
		stored[group] = min(100.0, prev + TERRAFORM_PROGRESS_PER_MONTH * avg_mod)
	body["terraform_progress_by_group"] = stored

	# body.terraform_progressは表示用の単一値（detail_panel.gd参照）：必要な全グループのうち
	# 最も遅れているものを採用する（1グループでも進化種が発現していなければ0のまま）。
	# atmosphere_typeが既にearth_likeに切り替わった後は、Bodies.terraform_groups_for()が
	# ATMOSPHERE_TARGETS["earth_like"].target_axes（空）を参照して required_groups が
	# 空配列になり、overallが0のまま計算されてしまう（＝達成直後の月から進捗表示が
	# 100%→0%に戻ってしまう不具合があった）。切り替わり後は無条件に100%固定にする。
	var overall: float = 100.0
	if body.get("atmosphere_type", "") != "earth_like":
		var required_groups: Array = Bodies.terraform_groups_for(body)
		overall = 0.0
		if not required_groups.is_empty():
			overall = 100.0
			for group in required_groups:
				overall = min(overall, float(stored.get(group, 0.0)))
	body["terraform_progress"] = overall
	# 金星のような「最初から進行中」の天体はprev_overallが既に0超のため対象外。0%から
	# 動き出した瞬間（火星・水星等、派遣後にゼロスタートするケース）だけ1回通知する。
	if prev_overall <= 0.0 and overall > 0.0:
		terraform_started.emit(body_id)

	Bodies.apply_terraform_progress(body, stored)
	# 放射線軸はATMOSPHERE_TARGETS（atmosphere_type判定）とは独立にテラスフィア専用で
	# 収束させる（environment.md「テラスフィア」、Bodies.apply_radiation_shielding参照）。
	Bodies.apply_radiation_shielding(body)
