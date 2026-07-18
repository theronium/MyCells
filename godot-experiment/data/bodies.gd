extends Node

## design/ui.md の恒星系マップ相当。天体データ（簡略版・代表天体のみ）。
## orbit_months は地球を12か月とした場合の公転周期（実際の比率におおよそ準拠）。
## explored=false の天体は「調査船を送る」対象。未指定はtrue（探査済み扱い）。
## is_swarm=true の天体（小惑星帯・トロヤ群）は調査するたびに新しい個別天体を発見する
## （群自体は探査済み/未探査の二値ではなく「発見の母集団」として扱う）。

const STATUS_COLOR := {
	"healthy": Color(0.290, 0.671, 0.620),
	"warning": Color(0.867, 0.416, 0.271),
	"origin": Color(0.890, 0.635, 0.302),
	"speculative": Color(0.290, 0.671, 0.620),
	"uncolonized": Color(0.361, 0.349, 0.471),
	"info": Color(0.561, 0.545, 0.659),
}

## ui.md用途バッジ（改/採/ガ/中/住/音）の表示用絵文字マッピング。データ自体は一文字コードのまま持ち、
## 描画時だけ絵文字に変換する（design/ui.mdの表記と実装の見た目を分離するため）。
const PURPOSE_EMOJI := {
	"改": "🌍",
	"採": "⛏",
	"ガ": "💨",
	"中": "📡",
	"住": "🏠",
	"音": "🎵",
}
const UNEXPLORED_EMOJI := "❓"
const SURVEYED_EMOJI := "🔍"

## 未調査→調査中(orbit_map.gdが破線で表現)→調査済→定着済、の判定に使う。
## detail_panel.gd・orbit_map.gd両方で参照するため一箇所にまとめる。
const COLONIZED_STATUSES := ["healthy", "warning", "origin"]

## 実在の小惑星スペクトル分類に準拠（M型=金属質、S型=岩石質、C型=炭素質・揮発性物質含む）。
const COMPOSITION_TYPES := {
	"metal": {"label": "M型（金属質）", "energy": "低", "metal": "高", "rare_metal": "中〜高"},
	"rock": {"label": "S型（岩石質）", "energy": "中", "metal": "中", "rare_metal": "低"},
	"ice": {"label": "C型（炭素質・揮発性物質含む）", "energy": "中〜高", "metal": "低", "rare_metal": "低"},
}

## composition_resource_multiplier()用。COMPOSITION_TYPES内の低/中/中〜高/高表記
## （energy・metal・rare_metalどのフィールドでも共通）に対応する倍率。
const RESOURCE_TEXT_MULTIPLIER := {
	"低": 0.6, "中": 1.0, "中〜高": 1.3, "高": 1.5,
}

## design/species.md「適合率の算出式」で使う5軸（温度/気圧/重力/放射線/酸性）の影響値0〜100。
## 気圧軸は真空側・高圧側どちらでも影響値が上がる対称式のため、方向（真空か高圧か有毒か）は
## atmosphere_type で別途持たせる（terraform_target_text()参照）。
## target_axesは、テラフォーミング進捗（purpose=="改"）が進むにつれてColonies.monthly_tick()が
## 実際の軸影響値を寄せていく先の値（apply_terraform_progress()参照）。地球圏の値を目安にしている。
const ATMOSPHERE_TARGETS := {
	"vacuum": {
		"current": "大気なし（真空）", "target": "大気産生種によるO2/N2産出で新規大気を形成",
		"target_axes": {"pressure": 10.0},
	},
	"thin_co2": {
		"current": "希薄なCO2大気", "target": "大気産生種によるCO2固定・O2産生で地球型大気へ",
		"target_axes": {"pressure": 10.0, "acid": 3.0},
	},
	"thick_toxic": {
		"current": "高圧・有毒ガス大気", "target": "大気圧縮・希釈で呼吸可能濃度へ",
		"target_axes": {"pressure": 10.0, "acid": 3.0},
	},
	"sulfuric": {
		"current": "硫黄・強酸性大気", "target": "硫黄・強酸大気を固定 → 硫酸塩鉱物として地表に沈着",
		"target_axes": {"acid": 3.0},
	},
	"earth_like": {"current": "地球型大気", "target": "改変不要", "target_axes": {}},
}

## 未調査天体をmark_explored()する際、天体クラスごとの軸範囲から乱数で影響値を決定する。
## 範囲はdesign/species.md「天体クラス別の必要軸」を数値化したもの。
## composition_weightsは天体の実際の性質に寄せた組成の出やすさ（M型=metal/S型=rock/C型=ice）。
## 合計が1.0である必要はなく、weighted_composition_key()が比率として扱う。
const AXIS_CLASSES := {
	"mercury": {
		"temp": [60, 80], "pressure": [85, 95], "gravity": [80, 90],
		"radiation": [60, 80], "acid": [0, 5], "atmosphere_type": "vacuum",
		"composition_weights": {"metal": 0.6, "rock": 0.35, "ice": 0.05},  # 核が露出した金属質天体
	},
	"mars": {
		"temp": [30, 50], "pressure": [70, 85], "gravity": [60, 75],
		"radiation": [20, 35], "acid": [0, 10], "atmosphere_type": "thin_co2",
		"composition_weights": {"metal": 0.25, "rock": 0.6, "ice": 0.15},  # 酸化鉄岩石主体、極冠に氷
	},
	"jovian_inner": {
		"temp": [40, 60], "pressure": [85, 95], "gravity": [85, 95],
		"radiation": [90, 100], "acid": [10, 20], "atmosphere_type": "vacuum",
		"composition_weights": {"metal": 0.35, "rock": 0.5, "ice": 0.15},  # イオ＝火山性・岩石質寄り
	},
	"jovian_outer": {
		"temp": [55, 75], "pressure": [85, 95], "gravity": [85, 95],
		"radiation": [30, 60], "acid": [0, 5], "atmosphere_type": "vacuum",
		"composition_weights": {"metal": 0.1, "rock": 0.35, "ice": 0.55},  # ガニメデ・カリスト＝氷衛星
	},
	"belt": {
		"temp": [20, 45], "pressure": [80, 95], "gravity": [80, 95],
		"radiation": [20, 40], "acid": [0, 8], "atmosphere_type": "vacuum",
		"composition_weights": {"metal": 0.2, "rock": 0.4, "ice": 0.4},  # S型・C型が中心、M型は少数派
	},
	"trojan": {
		"temp": [15, 35], "pressure": [80, 95], "gravity": [80, 95],
		"radiation": [15, 25], "acid": [0, 5], "atmosphere_type": "vacuum",
		"composition_weights": {"metal": 0.05, "rock": 0.35, "ice": 0.6},  # D型・P型（炭素質）が大半
	},
}

## 未調査の既知天体id → AXIS_CLASSESのキー。discover_new_body()の群はswarm_id自体を
## AXIS_CLASSESキーとして直接参照する（"belt"・"earth_trojans"→"trojan"等はswarm呼び出し側で解決）。
const AXIS_CLASS_BY_ID := {
	"mercury": "mercury", "mars": "mars",
	"io": "jovian_inner", "ganymede": "jovian_outer", "callisto": "jovian_outer",
}

## static var（constではない）：Godot 4はconstのDictionary/Array literalを自動的に
## read-only化するため、mark_explored()等での実行時書き換えができない。可変にするため
## あえてstatic varで宣言する（値はconst同様、スクリプト全体で1つだけ共有される）。
static var BODIES := [
	{
		"id": "mercury", "name": "水星", "orbit_radius": 70.0, "orbit_months": 2.9,
		"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
		"info": "未調査。組成・環境が判明していない。",
	},
	{
		"id": "venus", "name": "金星", "orbit_radius": 110.0, "orbit_months": 7.4,
		"status": "warning", "eu": -142, "purpose": "改", "explored": true,
		"info": "外殻強化 第2段階・大気上層でCO2固定を継続中。テラフォーミングは長期戦のため継続コストが収入を上回っている。",
		"axes": {"temp": 90, "pressure": 85, "gravity": 0, "radiation": 8, "acid": 80},
		"atmosphere_type": "sulfuric", "terraform_progress": 4, "composition": "rock",
	},
	{
		"id": "chronos", "name": "地球圏（起点）", "orbit_radius": 150.0, "orbit_months": 12.0,
		"status": "origin", "eu": 96, "purpose": "音", "explored": true, "has_trojans": true,
		"info": "菌糸網は安定期。定常脈動を継続収集中。ここから胞子が各圏へ放出されている。",
		"axes": {"temp": 5, "pressure": 5, "gravity": 0, "radiation": 7, "acid": 3},
		"atmosphere_type": "earth_like", "composition": "rock",
	},
	{
		"id": "mars", "name": "火星", "orbit_radius": 190.0, "orbit_months": 22.6,
		"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
		"info": "未調査。組成・環境が判明していない。",
	},
	{
		"id": "belt", "name": "小惑星帯", "orbit_radius": 240.0, "orbit_months": 45.0,
		"kind": "belt", "is_swarm": true, "discovery_prefix": "AB", "discovery_counter": 0, "discovered": [],
		"status": "info", "eu": null, "purpose": "",
		"info": "火星〜木星間に広がる資源クラスター帯。調査のたびに新しい個別天体を発見できる。",
	},
	{
		"id": "jupiter", "name": "木星", "orbit_radius": 300.0, "orbit_months": 142.3,
		# has_moons=trueの天体は個別に定着させられない集約ノード（衛星側で操作する）ため、
		# 天体自身は独立したEU/用途を持たない（旧仕様ではeu=268の固定値を持っていたが、
		# 「ガス採取はエウロパ経由」という説明文と矛盾していたため撤去。実際の産出は
		# エウロパのColonies側計算に一本化した）。
		"status": "info", "eu": null, "purpose": "", "explored": true, "has_trojans": true,
		"has_moons": true,
		"info": "木星本体には固体面がなく、開拓は衛星単位で進む。ガス採取はエウロパ経由。",
		"axes": {"temp": 30, "pressure": 95, "gravity": 0, "radiation": 95, "acid": 40},
		"atmosphere_type": "thick_toxic", "composition": "ice",
		"moons": [
			{
				"id": "io", "name": "イオ", "host_id": "jupiter",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。活火山・高放射線環境と推測される。",
			},
			{
				"id": "europa", "name": "エウロパ", "host_id": "jupiter",
				"status": "healthy", "eu": 45, "purpose": "ガ", "explored": true,
				"info": "ガス資源採取が安定稼働。潮汐熱を利用した浮遊菌糸コロニー。",
				"axes": {"temp": 60, "pressure": 90, "gravity": 90, "radiation": 90, "acid": 3},
				"atmosphere_type": "vacuum", "composition": "ice",
			},
			{
				"id": "ganymede", "name": "ガニメデ", "host_id": "jupiter",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。太陽系最大の衛星・固有磁場あり。",
			},
			{
				"id": "callisto", "name": "カリスト", "host_id": "jupiter",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。放射線帯の外側・比較的静穏と推測される。",
			},
		],
	},
]

## トロヤ群はhas_trojansを持つ天体の軌道に相乗りするため、専用の軌道半径・周期を持たない。
## 太陽・惑星・L4(またはL5)は常に正三角形を保つ（同一軌道上で60度オフセット）。
## 木星・地球のどちらの軌道上かで表示名・データを出し分ける。is_swarm=trueで小惑星帯と同様に扱う。
## BODIESと同じ理由でstatic var（discovered配列への追加等で書き換えるため）。
static var TROJAN_BODIES := {
	"chronos": {
		"id": "earth_trojans", "name": "トロヤ群（地球L4/L5）", "host_id": "chronos",
		"is_swarm": true, "discovery_prefix": "T-地球", "discovery_counter": 0, "discovered": [],
		"status": "speculative", "eu": 0, "purpose": "",
		"info": "地球と同じ軌道上、L4/L5点に存在する共軌道小天体群。実在確認数はごく少数だが長期安定。初期の調査目標として規模感が丁度良い。",
	},
	"jupiter": {
		"id": "jupiter_trojans", "name": "トロヤ群（木星L4/L5）", "host_id": "jupiter",
		"is_swarm": true, "discovery_prefix": "T-木星", "discovery_counter": 0, "discovered": [],
		"status": "speculative", "eu": 0, "purpose": "",
		"info": "木星と同じ軌道上、L4/L5点に存在する共軌道小惑星群。既知1万2千個超・推定数十万個の最大かつ最安定なトロヤ群。",
	},
}

## 衛星ビュー(惑星中心マップ)用のレイアウト。orbit_months は演出用で、
## 実際のガリレオ衛星の共鳴比イオ:エウロパ:ガニメデ=1:2:4におおよそ準拠（カリストのみ比から外れる）。
## get_orbit_months()の輸送日数計算には影響しない（moonにはorbit_monthsキーを持たせず、
## host_id経由で親惑星の実軌道に解決させるため）。
const MOON_LAYOUT := {
	"jupiter": {
		"io": {"orbit_radius": 60.0, "orbit_months": 1.0},
		"europa": {"orbit_radius": 95.0, "orbit_months": 2.0},
		"ganymede": {"orbit_radius": 135.0, "orbit_months": 4.0},
		"callisto": {"orbit_radius": 180.0, "orbit_months": 9.0},
	},
}

static func find_body(id: String) -> Dictionary:
	for body in BODIES:
		if body.id == id:
			return body
		for d in body.get("discovered", []):
			if d.id == id:
				return d
		for m in body.get("moons", []):
			if m.id == id:
				return m
	for host_id in TROJAN_BODIES:
		var swarm: Dictionary = TROJAN_BODIES[host_id]
		if swarm.id == id:
			return swarm
		for d in swarm.get("discovered", []):
			if d.id == id:
				return d
	return {}

## economy.gd等が「恒星系全体」を集計する際に使う。トップレベルのBODIESだけでなく、
## 衛星・発見済み小天体・トロヤ群まで含めた全天体をフラットに返す（find_body()と同じ探索範囲）。
static func all_bodies() -> Array:
	var result: Array = []
	for body in BODIES:
		result.append(body)
		result.append_array(body.get("discovered", []))
		result.append_array(body.get("moons", []))
	for host_id in TROJAN_BODIES:
		var swarm: Dictionary = TROJAN_BODIES[host_id]
		result.append(swarm)
		result.append_array(swarm.get("discovered", []))
	return result

static func get_orbit_months(body: Dictionary) -> float:
	if body.has("orbit_months"):
		return float(body.orbit_months)
	if body.has("host_id"):
		return get_orbit_months(find_body(body.host_id))
	return 12.0

static func is_swarm(id: String) -> bool:
	return find_body(id).get("is_swarm", false)

## class_keyのcomposition_weights（無ければ均等）に従って組成タイプを重み付き抽選する。
## AXIS_CLASSESと同じキー体系を使うことで、天体の実際の性質（水星=金属質寄り等）を反映する。
static func weighted_composition_key(class_key: String) -> String:
	var cls: Dictionary = AXIS_CLASSES.get(class_key, {})
	var weights: Dictionary = cls.get("composition_weights", {})
	if weights.is_empty():
		var keys: Array = COMPOSITION_TYPES.keys()
		return keys[randi() % keys.size()]
	var total: float = 0.0
	for key in weights:
		total += float(weights[key])
	var roll: float = randf() * total
	var cumulative: float = 0.0
	for key in weights:
		cumulative += float(weights[key])
		if roll < cumulative:
			return key
	return weights.keys()[-1]

static func composition_text(comp_key: String) -> String:
	var comp: Dictionary = COMPOSITION_TYPES.get(comp_key, {})
	if comp.is_empty():
		return ""
	return "%s ／ エネルギー%s・金属%s・レアメタル%s" % [comp.label, comp.energy, comp.metal, comp.rare_metal]

## COMPOSITION_TYPES[comp_key][field]（低/中/中〜高/高のテキスト）をColonies側で使う倍率に変換する。
## field は "energy"・"metal"・"rare_metal" のいずれか。
static func composition_resource_multiplier(comp_key: String, field: String) -> float:
	var comp: Dictionary = COMPOSITION_TYPES.get(comp_key, {})
	return RESOURCE_TEXT_MULTIPLIER.get(comp.get(field, "中"), 1.0)

static func composition_energy_multiplier(comp_key: String) -> float:
	return composition_resource_multiplier(comp_key, "energy")

static func composition_metal_multiplier(comp_key: String) -> float:
	return composition_resource_multiplier(comp_key, "metal")

static func composition_rare_metal_multiplier(comp_key: String) -> float:
	return composition_resource_multiplier(comp_key, "rare_metal")

## class_keyの範囲から軸影響値0〜100と大気タイプを乱数決定する。AXIS_CLASSESに無いキーは
## 「小惑星帯」相当の穏やかな汎用範囲にフォールバックする。
static func roll_axes(class_key: String) -> Dictionary:
	var cls: Dictionary = AXIS_CLASSES.get(class_key, AXIS_CLASSES["belt"])
	var axes: Dictionary = {}
	for axis in ["temp", "pressure", "gravity", "radiation", "acid"]:
		var range_arr: Array = cls[axis]
		axes[axis] = randi_range(int(range_arr[0]), int(range_arr[1]))
	return {"axes": axes, "atmosphere_type": cls.get("atmosphere_type", "vacuum")}

## Dictionaryは参照型なので、BODIES/TROJAN_BODIES内の要素をconst配列のまま直接書き換えられる。
static func mark_explored(id: String) -> void:
	var body: Dictionary = find_body(id)
	if body.is_empty():
		return
	# exploredは真っ先に確定させる。以降の抽選処理でエラーが起きても
	# 「調査済なのに❓のまま」にはならないようにするため
	body["explored"] = true
	var class_key: String = AXIS_CLASS_BY_ID.get(id, "belt")
	var comp_key: String = weighted_composition_key(class_key)
	var rolled: Dictionary = roll_axes(class_key)
	body["composition"] = comp_key
	body["axes"] = rolled.axes
	body["atmosphere_type"] = rolled.atmosphere_type
	body["info"] = "調査完了。%s" % composition_text(comp_key)

## 群（小惑星帯・トロヤ群）を調査すると、新しい個別天体を1つ発見する。群自体は何度でも調査できる。
static func discover_new_body(swarm_id: String) -> Dictionary:
	var swarm: Dictionary = find_body(swarm_id)
	if swarm.is_empty():
		return {}
	var counter: int = int(swarm.get("discovery_counter", 0)) + 1
	swarm["discovery_counter"] = counter
	var prefix: String = swarm.get("discovery_prefix", "X")
	var axis_class: String = "trojan" if swarm.has("host_id") else "belt"
	var comp_key: String = weighted_composition_key(axis_class)
	var rolled: Dictionary = roll_axes(axis_class)
	var new_id: String = "%s-%03d" % [prefix, counter]
	var new_body := {
		"id": new_id, "name": new_id, "host_id": swarm_id,
		"status": "uncolonized", "eu": null, "purpose": "", "explored": true,
		"composition": comp_key, "axes": rolled.axes, "atmosphere_type": rolled.atmosphere_type,
		"info": "新規発見天体。%s" % composition_text(comp_key),
	}
	if not swarm.has("discovered"):
		swarm["discovered"] = []
	swarm["discovered"].append(new_body)
	return new_body

## design/species.md「適合率の算出式」参照テーブルに沿った、軸値0〜100→テキストラベル変換。
static func axis_label(axis: String, value: int) -> String:
	match axis:
		"temp":
			if value < 20: return "温度：%d（穏やか）" % value
			if value < 50: return "温度：%d（やや過酷）" % value
			return "温度：%d（極端）" % value
		"pressure":
			if value < 20: return "気圧：%d（標準的）" % value
			if value < 50: return "気圧：%d（厳しい）" % value
			return "気圧：%d（真空/高圧が極端）" % value
		"gravity":
			if value < 20: return "重力：%d（標準重力）" % value
			if value < 50: return "重力：%d（低重力寄り）" % value
			return "重力：%d（極低重力）" % value
		"radiation":
			if value < 10: return "放射線：%d（地球圏水準）" % value
			if value < 25: return "放射線：%d（中程度）" % value
			if value < 60: return "放射線：%d（高い）" % value
			return "放射線：%d（極めて高い）" % value
		"acid":
			if value < 5: return "酸性：%d（中性）" % value
			if value < 30: return "酸性：%d（弱酸性）" % value
			if value < 60: return "酸性：%d（ガス性・中程度）" % value
			return "酸性：%d（強酸性）" % value
	return "%s：%d" % [axis, value]

## 天体のatmosphere_typeから、テラフォーミング用の「現状 → 目標」テキストを返す。
## 硫黄・強酸大気は固形の鉱物として地表に固定する方針（金星の既存フレーバー文・
## species.mdの大気産生種＝CO2固定の記述と整合させた延長）。
static func terraform_target_text(body: Dictionary) -> String:
	var atmo_key: String = body.get("atmosphere_type", "")
	var atmo: Dictionary = ATMOSPHERE_TARGETS.get(atmo_key, {})
	if atmo.is_empty():
		return ""
	return "現状：%s ／ 目標：%s" % [atmo.current, atmo.target]

## テラフォーミング進捗(0〜100)を実際の軸影響値に反映する。進捗0%時点の軸を基準
## （初回呼び出し時にaxes_originalとしてスナップショット）にして目標値へ線形補間するため、
## 何度呼んでも安定する（呼ぶたびに前回値へ加算していく方式だと二重反映してしまうため）。
## 進捗100%に達すると大気タイプもearth_likeへ切り替える。
static func apply_terraform_progress(body: Dictionary, progress: float) -> void:
	if not body.has("axes"):
		return
	var atmo_key: String = body.get("atmosphere_type", "")
	var targets: Dictionary = ATMOSPHERE_TARGETS.get(atmo_key, {}).get("target_axes", {})
	if targets.is_empty():
		return

	if not body.has("axes_original"):
		body["axes_original"] = body.axes.duplicate()

	var t: float = clamp(progress / 100.0, 0.0, 1.0)
	var original: Dictionary = body.axes_original
	for axis in targets:
		if not original.has(axis):
			continue
		body.axes[axis] = roundi(lerp(float(original[axis]), float(targets[axis]), t))

	if progress >= 100.0 and atmo_key != "earth_like":
		body["atmosphere_type"] = "earth_like"

static func mark_colonized(id: String, species_label: String) -> void:
	var body: Dictionary = find_body(id)
	if body.is_empty():
		return
	var comp_note: String = composition_text(body.get("composition", "")) if body.has("composition") else ""
	body["status"] = "healthy"
	body["explored"] = true
	body["info"] = "%s を定着させた（%s）。継続的な運用にはさらなる投資が必要。" % [species_label, comp_note]

## 既に定着済みの天体への増援。mark_colonized()と違い、既存のstatus/explored等はそのままにする
## （既に定着済みという事実は変わらないため、初回定着扱いのテキストで上書きしない）。
static func mark_reinforced(id: String, species_label: String) -> void:
	var body: Dictionary = find_body(id)
	if body.is_empty():
		return
	body["info"] = "%s を増援として送り込んだ。" % species_label
