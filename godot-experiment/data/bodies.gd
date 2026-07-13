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

## 実在の小惑星スペクトル分類に準拠（M型=金属質、S型=岩石質、C型=炭素質・揮発性物質含む）。
const COMPOSITION_TYPES := {
	"metal": {"label": "M型（金属質）", "energy": "低", "metal": "高", "rare_metal": "中〜高"},
	"rock": {"label": "S型（岩石質）", "energy": "中", "metal": "中", "rare_metal": "低"},
	"ice": {"label": "C型（炭素質・揮発性物質含む）", "energy": "中〜高", "metal": "低", "rare_metal": "低"},
}

const BODIES := [
	{
		"id": "mercury", "name": "水星", "orbit_radius": 70.0, "orbit_months": 2.9,
		"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
		"info": "未調査。組成・環境が判明していない。",
	},
	{
		"id": "venus", "name": "金星", "orbit_radius": 110.0, "orbit_months": 7.4,
		"status": "warning", "eu": -142, "purpose": "改", "explored": true,
		"info": "外殻強化 第2段階・大気上層でCO2固定を継続中。テラフォーミングは長期戦のため継続コストが収入を上回っている。",
	},
	{
		"id": "chronos", "name": "地球圏（起点）", "orbit_radius": 150.0, "orbit_months": 12.0,
		"status": "origin", "eu": 96, "purpose": "音", "explored": true, "has_trojans": true,
		"info": "菌糸網は安定期。定常脈動を継続収集中。ここから胞子が各圏へ放出されている。",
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
		"status": "healthy", "eu": 268, "purpose": "ガ", "explored": true, "has_trojans": true,
		"has_moons": true,
		"info": "木星本体には固体面がなく、開拓は衛星単位で進む。ガス採取はエウロパ経由。",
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
const TROJAN_BODIES := {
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

static func get_orbit_months(body: Dictionary) -> float:
	if body.has("orbit_months"):
		return float(body.orbit_months)
	if body.has("host_id"):
		return get_orbit_months(find_body(body.host_id))
	return 12.0

static func is_swarm(id: String) -> bool:
	return find_body(id).get("is_swarm", false)

static func random_composition_key() -> String:
	var keys: Array = COMPOSITION_TYPES.keys()
	return keys[randi() % keys.size()]

static func composition_text(comp_key: String) -> String:
	var comp: Dictionary = COMPOSITION_TYPES.get(comp_key, {})
	if comp.is_empty():
		return ""
	return "%s ／ エネルギー%s・金属%s・レアメタル%s" % [comp.label, comp.energy, comp.metal, comp.rare_metal]

## Dictionaryは参照型なので、BODIES/TROJAN_BODIES内の要素をconst配列のまま直接書き換えられる。
static func mark_explored(id: String) -> void:
	var body: Dictionary = find_body(id)
	if body.is_empty():
		return
	var comp_key: String = random_composition_key()
	body["explored"] = true
	body["composition"] = comp_key
	body["info"] = "調査完了。%s" % composition_text(comp_key)

## 群（小惑星帯・トロヤ群）を調査すると、新しい個別天体を1つ発見する。群自体は何度でも調査できる。
static func discover_new_body(swarm_id: String) -> Dictionary:
	var swarm: Dictionary = find_body(swarm_id)
	if swarm.is_empty():
		return {}
	var counter: int = int(swarm.get("discovery_counter", 0)) + 1
	swarm["discovery_counter"] = counter
	var prefix: String = swarm.get("discovery_prefix", "X")
	var comp_key: String = random_composition_key()
	var new_id: String = "%s-%03d" % [prefix, counter]
	var new_body := {
		"id": new_id, "name": new_id, "host_id": swarm_id,
		"status": "uncolonized", "eu": null, "purpose": "", "explored": true,
		"composition": comp_key,
		"info": "新規発見天体。%s" % composition_text(comp_key),
	}
	if not swarm.has("discovered"):
		swarm["discovered"] = []
	swarm["discovered"].append(new_body)
	return new_body

static func mark_colonized(id: String, species_label: String) -> void:
	var body: Dictionary = find_body(id)
	if body.is_empty():
		return
	var comp_note: String = composition_text(body.get("composition", "")) if body.has("composition") else ""
	body["status"] = "healthy"
	body["eu"] = 20
	body["explored"] = true
	body["info"] = "%s を定着させた（%s）。継続的な運用にはさらなる投資が必要。" % [species_label, comp_note]
