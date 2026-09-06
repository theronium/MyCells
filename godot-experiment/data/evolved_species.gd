extends Node

## design/species.md「クロステーブル（草案）」の最小実装。design/species.md「設計方針」で
## 決めた区分に従い、2つの別々のデータ・ロジックに分ける：
##
## - 適合系（ADAPTATIONS）：耐性値を上げるだけで固有の生産・経済行動を持たない。
##   populationの新規エントリは作らず、既存株（colonies.gdのspecies配列エントリ）への
##   軸別耐性フラグとして表現する。
## - 改変系以降（EVOLVED_SPECIES）：独自の資源産出・環境改変という固有の振る舞いを持つ。
##   BASE_STRAINSと同じ形（resistance/energy_level/growth_level/metal_level/
##   rare_metal_level）を持つ、populationを持つ独立した新規種エントリとして扱う。
##
## 金星イベントに必要な範囲（高温/高圧/酸性適応種、大気産生種、硫黄代謝種）に加えて、
## 核変換プローブブランチ（research.gd）が参照する核変換宿主種を実装する。他のspecies.md
## 記載種は同じパターンで追加できるよう汎用に作ってある。

## 各適応：軸(axis)・耐性ボーナス(bonus)・要求する株の組み合わせ(combo)・
## 発現に必要な天体側の影響値の下限(threshold)・月あたりの発現確率(monthly_chance)。
## species.md「配合発現（3株以上）」の胞子＋耐久＋代謝の行に対応（各40%）。
##
## thresholdは30。金星（3軸フル・各70〜90）を基準に60で始めたところ、火星
## （温度46・放射線33のように「そこそこ厳しいが金星ほど極端ではない」軸）では
## 適応が一切トリガーされず、対応する適応が無い軸だけが適合率を頭打ちにし続けて
## 個体数が上限に達しても発現条件（min_compat）に届かない、という実際に起きた
## 不具合の原因だった（未対応の軸がひとつでもあると、他がどれだけ強くても掛け算式で
## 適合率が潰れる）。影響値は0＝ハビタブルゾーン内・無関係を意味するため、
## 30程度でも「明確に過酷」の下限として機能する。
const ADAPTATIONS := {
	"high_temp": {
		"label": "高温適応種", "axis": "temp", "bonus": 50.0,
		"combo": ["spore", "armor", "metabolism"], "threshold": 30, "monthly_chance": 0.40,
	},
	"high_pressure": {
		"label": "高圧適応種", "axis": "pressure", "bonus": 50.0,
		"combo": ["spore", "armor", "metabolism"], "threshold": 30, "monthly_chance": 0.40,
	},
	"acid": {
		"label": "酸性適応種", "axis": "acid", "bonus": 50.0,
		"combo": ["spore", "armor", "metabolism"], "threshold": 30, "monthly_chance": 0.40,
	},
	"low_gravity": {
		"label": "低重力適応種", "axis": "gravity", "bonus": 50.0,
		"combo": ["spore", "armor", "metabolism"], "threshold": 30, "monthly_chance": 0.40,
	},
	"radiation": {
		"label": "放射線適応種", "axis": "radiation", "bonus": 50.0,
		"combo": ["spore", "armor", "metabolism"], "threshold": 30, "monthly_chance": 0.40,
	},
}

## emergence: population_threshold（親株の個体数がこれ以上）、min_compat（親株の実効適合率が
## これ以上、adaptationsのボーナスを含む）、months_required（条件を連続して満たした月数で
## 確定発現＝確率ではない）、requires_atmosphere（"any"またはatmosphere_typeの指定値）。
const EVOLVED_SPECIES := {
	"atmo_producer": {
		"key": "atmo_producer", "label": "大気産生種",
		"desc": "水素還元反応でCO2を水・O2・固体炭素へ転換。気温・気圧を地球型へ収束させる。",
		"resistance": {"temp": 20, "pressure": 15, "gravity": 20, "radiation": 15, "acid": 15},
		"energy_level": 2, "growth_level": 2, "metal_level": 1, "rare_metal_level": 1,
		"parent_key": "photo", "terraform_axis_group": "atmosphere",
		"emergence": {
			"population_threshold": 150.0, "min_compat": 0.5, "months_required": 6,
			"requires_atmosphere": "any",
		},
	},
	"sulfur_metabolizer": {
		"key": "sulfur_metabolizer", "label": "硫黄代謝種",
		"desc": "硫黄・硫酸成分を黄鉄鉱・肥料・石膏として固定・収穫する。酸性を地球型へ収束させ、EU・金属を副産する。",
		"resistance": {"temp": 20, "pressure": 30, "gravity": 20, "radiation": 15, "acid": 60},
		"energy_level": 1, "growth_level": 1, "metal_level": 3, "rare_metal_level": 2,
		"parent_key": "metabolism", "terraform_axis_group": "sulfur",
		"emergence": {
			"population_threshold": 150.0, "min_compat": 0.5, "months_required": 6,
			"requires_atmosphere": "sulfuric",
		},
	},
	## species.mdクロステーブルでは「耐久株＋共生株」の2株配合だが、現状のcheck_emergence()は
	## parent_key1つしか見ない実装のため、耐久株（防護の主軸）単独に単純化する。放射線遮蔽は
	## atmosphere_typeに関係なく機能するテラスフィア専用の収束軸（Bodies.apply_radiation_shielding
	## 参照）で、ATMOSPHERE_TARGETSのテラフォーミング完了判定には含めない。
	"field_generator": {
		"key": "field_generator", "label": "磁場生成種",
		"desc": "群全体で微弱な疑似磁場を形成し、帯電粒子を偏向する。天体規模まで拡大すると放射線影響値そのものを地球型へ収束させる。",
		"resistance": {"temp": 15, "pressure": 15, "gravity": 15, "radiation": 40, "acid": 15},
		"energy_level": 1, "growth_level": 1, "metal_level": 0, "rare_metal_level": 0,
		"parent_key": "armor", "terraform_axis_group": "radiation",
		"emergence": {
			"population_threshold": 150.0, "min_compat": 0.5, "months_required": 6,
			"requires_atmosphere": "any",
		},
	},
	## design/species.md クロステーブル「共生株＋代謝株」→核変換宿主種。check_emergence()の
	## parent_key1本化パターン（field_generatorのコメント参照）に合わせ、代謝株
	## （sulfur_metabolizerと同じ「資源産出寄り」の主軸）を単独のparent_keyにする。
	## 他の進化種と違いテラフォーミング用途ではないため、requires_purposeを空にして
	## 「改」限定を外す（地球圏のような既存の住天体でも発現しうる）。requires_techは
	## research.gd「核変換プローブ（民生グレード）」研究済みを追加条件にする
	## （design/research.md「核変換宿主種が定着した天体でのみ効果を発揮する」）。
	## resistance/energy_level等はこの種自体の生存性能で、実際の資源変換量は
	## Phase 3のEU→金属変換メカニクスが天体のEU収入とResearch.max_transmutable_z()/
	## transmute_loss_rate()から別途計算する（この種自体はmetal_level等を持たない）。
	"nuclear_host": {
		"key": "nuclear_host", "label": "核変換宿主種",
		"desc": "マイコプラズマギカ（生物的核変換細菌）と共生し、コンタクトプローブとの接触面積を稼ぐ。単体では核変換できないが、定着した天体はプローブとの協調でEU収入を金属・レアメタルへ変換できるようになる。",
		"resistance": {"temp": 15, "pressure": 15, "gravity": 15, "radiation": 15, "acid": 15},
		"energy_level": 1, "growth_level": 1, "metal_level": 0, "rare_metal_level": 0,
		"parent_key": "metabolism",
		"emergence": {
			"population_threshold": 150.0, "min_compat": 0.5, "months_required": 6,
			"requires_atmosphere": "any", "requires_purpose": "", "requires_tech": "nuclear_probe_civilian",
		},
	},
}

## Strains.find()の代わりに使う、進化種も解決できるlookup。基本株を優先して探す
## （キーの衝突は起きない設計だが、念のため基本株側を優先する）。
static func find_any(key: String) -> Dictionary:
	var base: Dictionary = Strains.find(key)
	if not base.is_empty():
		return base
	return EVOLVED_SPECIES.get(key, {})

## colonies.gdのテラフォーミング進捗計算が「どの軸グループに寄与する種か」を判定するのに使う。
## 進化種で無い（＝基本株の）キーには寄与が無いので""を返す。
static func terraform_axis_group(key: String) -> String:
	return EVOLVED_SPECIES.get(key, {}).get("terraform_axis_group", "")

static func _combo_present(colony: Dictionary, combo: Array) -> bool:
	var present_keys: Array = []
	for entry in colony.get("species", []):
		present_keys.append(entry.key)
	for required_key in combo:
		if required_key not in present_keys:
			return false
	return true

## 天体の該当軸影響値がthreshold以上（＝その軸が本当に過酷）で、必要な株の組み合わせ
## （combo）が揃っていれば、コロニー内の**全エントリ**（comboの構成株に限らない）が
## 月ごとに個別でmonthly_chanceの抽選を受ける。適応は個体群全体に浸透する連続的な変化、
## という設計方針（species.md「設計方針」）のため、comboはあくまで発現の引き金（触媒）
## であり、恩恵はそこにいる全種に及ぶ。エントリ単位で「未取得なら毎月挑戦し続ける」ため、
## comboが先に全員適応を終えた後で新しく発現した進化種（大気産生種・硫黄代謝種等）も、
## 条件さえ満たしていれば後から追いつける。
static func check_adaptations(body: Dictionary, colony: Dictionary) -> void:
	var axes: Dictionary = body.get("axes", {})
	for adapt_id in ADAPTATIONS:
		var adapt: Dictionary = ADAPTATIONS[adapt_id]
		if float(axes.get(adapt.axis, 0)) < adapt.threshold:
			continue
		if not _combo_present(colony, adapt.combo):
			continue
		for entry in colony.species:
			if not entry.has("adaptations"):
				entry["adaptations"] = []
			if adapt_id in entry.adaptations:
				continue
			if randf() < adapt.monthly_chance:
				entry.adaptations.append(adapt_id)

static func _find_entry(colony: Dictionary, key: String):
	for entry in colony.get("species", []):
		if entry.key == key:
			return entry
	return null

static func _has_species(colony: Dictionary, key: String) -> bool:
	return _find_entry(colony, key) != null

## 既に発現済み、親株が不在、天体条件不一致、個体数/適合率不足のいずれかなら
## 継続月数カウンタをリセットする（条件を満たし続けた場合のみ月数が積み上がる）。
## 条件を満たし続けてmonths_requiredに達すると、population込みの新規エントリとして
## コロニーに追加する（確率ではなく決定論的収束、というユーザー方針に対応）。
static func check_emergence(body: Dictionary, colony: Dictionary) -> void:
	var progress: Dictionary = body.get("emergence_progress", {})
	for key in EVOLVED_SPECIES:
		var spec: Dictionary = EVOLVED_SPECIES[key]
		var emergence: Dictionary = spec.emergence
		if _has_species(colony, key):
			progress.erase(key)
			continue

		var parent_entry = _find_entry(colony, spec.parent_key)
		var qualifies: bool = parent_entry != null
		if qualifies:
			# テラフォーミング対象外の天体（地球圏等）では発現させない、という制約は種ごとに
			# requires_purposeで設定する（未指定なら既存挙動と同じ「改」限定がデフォルト）。
			# requires_atmosphere="any"だけだと、光合成株が最も育ちやすい地球圏で先に発現して
			# しまい（適合率がほぼ100%・個体数上限1000まで即座に伸びるため）、本来の対象
			# （金星等）でいつまで経っても発現しない、という実際に起きた不具合の原因だった。
			# 核変換宿主種のようにテラフォーミング用途でない種は空文字を指定して制約を外す。
			var required_purpose: String = emergence.get("requires_purpose", "改")
			if required_purpose != "" and body.get("purpose", "") != required_purpose:
				qualifies = false
		if qualifies:
			var req_atmo: String = emergence.requires_atmosphere
			if req_atmo != "any" and body.get("atmosphere_type", "") != req_atmo:
				qualifies = false
		if qualifies:
			var parent_strain: Dictionary = Strains.find(spec.parent_key)
			var compat: float = Compat.effective_compatibility(body, parent_strain, parent_entry)
			if parent_entry.population < emergence.population_threshold or compat < emergence.min_compat:
				qualifies = false
		if qualifies:
			# 核変換宿主種「核変換プローブ（民生グレード）研究済み」のような、研究ツリー側の
			# 追加ゲート（未指定なら制約なし）。
			var required_tech: String = emergence.get("requires_tech", "")
			if required_tech != "" and Research.level_of(required_tech) <= 0:
				qualifies = false

		if not qualifies:
			progress.erase(key)
			continue

		var months: int = int(progress.get(key, 0)) + 1
		if months >= emergence.months_required:
			colony.species.append({
				"key": key, "label": spec.label,
				"population": Colonies.INITIAL_POP, "adaptations": [],
			})
			progress.erase(key)
		else:
			progress[key] = months

	body["emergence_progress"] = progress
