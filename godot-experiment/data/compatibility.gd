extends Node

## design/species.md「適合率の算出式」「適合率が生産・増殖に与える影響」のGDScript実装。
## 軸別適合率 = min(100%, 耐性値 ÷ 影響値 × 100%)（影響値0の軸は計算対象から除外＝1.0扱い）
## 総合適合率 = Π(軸別適合率)。平均ではなく掛け算にすることで弱点を放置できない設計にする。

static func axis_rate(resistance: float, influence: float) -> float:
	if influence <= 0.0:
		return 1.0
	return min(1.0, resistance / influence)

static func total_compatibility(axes: Dictionary, resistance: Dictionary) -> float:
	var result: float = 1.0
	# 菌強化（Research.resistance_multiplier()）は全株の耐性値を底上げし、適合率を
	# 上げやすくする。影響値0の軸はaxis_rateが1.0固定で早期returnするため、
	# 倍率をかけても副作用は無い。
	var boost: float = Research.resistance_multiplier()
	for axis in axes:
		result *= axis_rate(float(resistance.get(axis, 0.0)) * boost, float(axes[axis]))
	return result

## species.md「適合率が生産・増殖に与える影響」の表そのまま。
static func production_modifier(compat: float) -> float:
	if compat >= 0.8:
		return 1.0
	if compat >= 0.5:
		return 0.7
	if compat >= 0.2:
		return 0.3
	return 0.05

## design/species.mdには無い追加ルール：天体の組成（COMPOSITION_TYPES）が株の得意分野
## （energy/metal/rare_metal_level）と噛み合っている場合、適合率にボーナス/ペナルティを掛ける。
## 「向いた資源がある場所ほど定着しやすい」を、既存データだけで（新しい資源値を増やさず）表現する。
## neutralは倍率が全て1.0（＝COMPOSITION_TYPESの「中」相当）だった場合の重み付き合計で、
## それを基準に「得意な資源が豊富＝1.0超」「不向きな資源しかない＝1.0未満」を出す。
static func resource_affinity(strain: Dictionary, comp_key: String) -> float:
	var e_level: float = strain.get("energy_level", 1)
	var m_level: float = strain.get("metal_level", 1)
	var r_level: float = strain.get("rare_metal_level", 1)
	var neutral: float = e_level + m_level + r_level
	if neutral <= 0.0:
		return 1.0
	var weighted: float = e_level * Bodies.composition_energy_multiplier(comp_key) \
		+ m_level * Bodies.composition_metal_multiplier(comp_key) \
		+ r_level * Bodies.composition_rare_metal_multiplier(comp_key)
	return clamp(weighted / neutral, 0.8, 1.25)

## Colonies（実際の産出計算）とoverlay_panel（派遣前のプレビュー表示）の両方が同じ値を
## 見るよう一本化した「実効適合率」＝軸ベースの適合率 × 資源適性ボーナス。
## entryはcolonies.gdのspecies配列要素（省略可）。entry.adaptations（evolved_species.gd
## 「適合系」フラグ）があれば、対応する軸の耐性値にボーナスを加算してから計算する
## （派遣前のプレビュー呼び出しはentry無し＝まだ適応していない状態として扱う）。
static func effective_compatibility(body: Dictionary, strain: Dictionary, entry: Dictionary = {}) -> float:
	var resistance: Dictionary = strain.get("resistance", {}).duplicate()
	for adapt_id in entry.get("adaptations", []):
		var adapt: Dictionary = Evolved.ADAPTATIONS.get(adapt_id, {})
		if adapt.is_empty():
			continue
		var axis: String = adapt.axis
		resistance[axis] = float(resistance.get(axis, 0.0)) + float(adapt.bonus)
	var base: float = total_compatibility(body.get("axes", {}), resistance)
	var bonus: float = resource_affinity(strain, body.get("composition", ""))
	var result: float = base * bonus
	# 菌強化Lv3は、スノーライン以遠（氷天体寄り）の天体にのみ追加ボーナスを掛け、
	# 「実用的な生息が可能になる」を表現する（Lv1・Lv2未達なら倍率1.0で無効）。
	if Bodies.is_beyond_snow_line(body):
		result *= Research.snow_line_bonus_multiplier()
	return clamp(result, 0.0, 1.0)
