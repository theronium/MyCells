extends Node

## design/ui.md の恒星系マップ相当。天体データ（簡略版・代表天体のみ）。
## orbit_months は地球を12か月とした場合の公転周期（実際の比率におおよそ準拠）。
## explored=false の天体は「調査船を送る」対象。未指定はtrue（探査済み扱い）。
## is_swarm=true の天体（小惑星帯・トロヤ群）は調査するたびに新しい個別天体を発見する
## （群自体は探査済み/未探査の二値ではなく「発見の母集団」として扱う）。

## スノーライン（environment.md「組成」の境界の目安、火星〜小惑星帯の間）。orbit_map.gdの
## 描画（破線円）と、Compat.effective_compatibility()の菌強化Lv3ボーナス判定の両方が
## 参照するため、UI側ではなくデータ層に置く。
const SNOW_LINE_RADIUS := 210.0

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
## 各軸は{value, group}を持つ：valueが収束先の影響値、groupはどの進化種（evolved_species.gd
## のterraform_axis_group）が担当するかのタグ。groupごとに進捗が独立して進むため、
## 該当する進化種が存在しない軸グループは収束が止まる（species.mdの「役割ごとに完了条件の
## 担当が分かれている」設計をデータ側で表現する）。今のところ"atmosphere"（大気産生種＝
## 気温・気圧）と"sulfur"（硫黄代謝種＝酸性、金星のみ）の2グループ。
const ATMOSPHERE_TARGETS := {
	"vacuum": {
		"current": "大気なし（真空）", "target": "大気産生種によるO2/N2産出で新規大気を形成",
		"target_axes": {"pressure": {"value": 10.0, "group": "atmosphere"}},
	},
	"thin_co2": {
		"current": "希薄なCO2大気", "target": "大気産生種によるCO2固定・O2産生で地球型大気へ",
		"target_axes": {
			"pressure": {"value": 10.0, "group": "atmosphere"},
			"acid": {"value": 3.0, "group": "atmosphere"},
		},
	},
	"thick_toxic": {
		"current": "高圧・有毒ガス大気", "target": "大気圧縮・希釈で呼吸可能濃度へ",
		"target_axes": {
			"pressure": {"value": 10.0, "group": "atmosphere"},
			"acid": {"value": 3.0, "group": "atmosphere"},
		},
	},
	"sulfuric": {
		"current": "硫黄・強酸性大気", "target": "硫黄・強酸大気を固定 → 硫酸塩鉱物として地表に沈着。温室効果の低下で気温・気圧も地球圏水準へ収束する",
		"target_axes": {
			"temp": {"value": 0.0, "group": "atmosphere"},
			"pressure": {"value": 10.0, "group": "atmosphere"},
			"acid": {"value": 3.0, "group": "sulfur"},
		},
	},
	"earth_like": {"current": "地球型大気", "target": "改変不要", "target_axes": {}},
}

## 未調査天体をmark_explored()する際、天体クラスごとの軸範囲から乱数で影響値を決定する。
## 範囲はdesign/species.md「天体クラス別の必要軸」を数値化したもの。
## composition_weightsは天体の実際の性質に寄せた組成の出やすさ（M型=metal/S型=rock/C型=ice）。
## 合計が1.0である必要はなく、weighted_composition_key()が比率として扱う。
## thermal_leaning："hot"＝温度influence>0は高温側（275K超）、"cold"＝低温側（275K未満）と
## 解釈して_temp_label()が実温度を逆算する方向のヒント（気圧軸のatmosphere_typeと同じ役割）。
## 実際の熱源（恒星距離・潮汐加熱等）を簡略化した設定であり、厳密な軌道計算ではない。
const AXIS_CLASSES := {
	"mercury": {
		"temp": [60, 80], "pressure": [85, 95], "gravity": [80, 90],
		"radiation": [60, 80], "acid": [0, 5], "atmosphere_type": "vacuum", "thermal_leaning": "hot",
		"composition_weights": {"metal": 0.6, "rock": 0.35, "ice": 0.05},  # 核が露出した金属質天体
	},
	# 地球唯一の衛星。真空・低重力だが、フォボス・ダイモスのような捕獲小惑星と違い
	# 十分な質量を持つ天体のため、重力影響値はmartian_moonほど上限に近づけない。
	# さらに火星（gravity 60〜75）よりも意図的に緩めてある──地球から最も近く、
	# 「最初の移民先」として火星より手前に置く設計（events.gd moon_0x系チェーン参照）の
	# ため、重力順応さえ済めば定着しやすい入門天体として扱う（実際のスケール感〈月0.166G・
	# 火星0.378G〉とは逆転するが、ゲームバランス上の意図的な簡略化。水星・火星も同様に
	# 実測値そのままではなく難易度帯で決めている前例に倣う）。
	# レゴリスの鉄・チタン分と極域永久影の水氷を反映し、水星ほど極端でない金属寄りの組成を想定。
	"luna": {
		"temp": [10, 25], "pressure": [85, 95], "gravity": [35, 50],
		"radiation": [20, 35], "acid": [0, 5], "atmosphere_type": "vacuum", "thermal_leaning": "cold",
		"composition_weights": {"metal": 0.35, "rock": 0.55, "ice": 0.1},
	},
	"mars": {
		"temp": [30, 50], "pressure": [70, 85], "gravity": [60, 75],
		## radiationの下限をevolved_species.gd ADAPTATIONS.radiation.threshold（30）未満に
		## すると、ロールによっては放射線適応が一切アンロックされないまま個体数・他の適応が
		## 全て上限に達し、大気産生種の発現に必要なcompat 0.5に永久に届かなくなる
		## （火星テラフォーミングがクリア不能になる）実際の不具合があった。temp軸の下限が
		## 既にthreshold(30)ちょうどになっているのと同じパターンで、下限をthreshold以上にする。
		"radiation": [30, 35], "acid": [0, 10], "atmosphere_type": "thin_co2", "thermal_leaning": "cold",
		"composition_weights": {"metal": 0.25, "rock": 0.6, "ice": 0.15},  # 酸化鉄岩石主体、極冠に氷
	},
	# フォボス・ダイモスは火星本体と違い大気を持たず（真空）、捕獲小惑星説が有力なため
	# 火星よりC型小惑星に近い組成を想定。極小天体のため重力影響値はほぼ上限に近い。
	"martian_moon": {
		"temp": [25, 45], "pressure": [88, 96], "gravity": [96, 99],
		"radiation": [15, 30], "acid": [0, 8], "atmosphere_type": "vacuum", "thermal_leaning": "cold",
		"composition_weights": {"metal": 0.15, "rock": 0.55, "ice": 0.3},
	},
	"jovian_inner": {
		"temp": [40, 60], "pressure": [85, 95], "gravity": [85, 95],
		"radiation": [90, 100], "acid": [10, 20], "atmosphere_type": "vacuum", "thermal_leaning": "hot",
		"composition_weights": {"metal": 0.35, "rock": 0.5, "ice": 0.15},  # イオ＝火山性・岩石質寄り（潮汐加熱で高温）
	},
	"jovian_outer": {
		"temp": [55, 75], "pressure": [85, 95], "gravity": [85, 95],
		"radiation": [30, 60], "acid": [0, 5], "atmosphere_type": "vacuum", "thermal_leaning": "cold",
		"composition_weights": {"metal": 0.1, "rock": 0.35, "ice": 0.55},  # ガニメデ・カリスト＝氷衛星
	},
	"belt": {
		"temp": [20, 45], "pressure": [80, 95], "gravity": [80, 95],
		"radiation": [20, 40], "acid": [0, 8], "atmosphere_type": "vacuum", "thermal_leaning": "cold",
		"composition_weights": {"metal": 0.2, "rock": 0.4, "ice": 0.4},  # S型・C型が中心、M型は少数派
		"radius_range": [5, 300],  # ケレス(470km)は個別の実測値を持つため、この範囲には含めない
	},
	"trojan": {
		"temp": [15, 35], "pressure": [80, 95], "gravity": [80, 95],
		"radiation": [15, 25], "acid": [0, 5], "atmosphere_type": "vacuum", "thermal_leaning": "cold",
		"composition_weights": {"metal": 0.05, "rock": 0.35, "ice": 0.6},  # D型・P型（炭素質）が大半
		"radius_range": [5, 100],
	},
	"kuiper": {
		"temp": [35, 55], "pressure": [88, 97], "gravity": [90, 98],
		"radiation": [10, 25], "acid": [0, 5], "atmosphere_type": "vacuum", "thermal_leaning": "cold",
		"composition_weights": {"metal": 0.02, "rock": 0.13, "ice": 0.85},  # 太陽系最遠部、氷天体がほぼ全て
		"radius_range": [10, 600],  # 冥王星(1188km)・カロン(606km)は個別の実測値を持つため除く
	},
	# タイタンは土星の他の氷衛星（jovian_outerを流用）と違い、濃い窒素・メタン大気を持つため
	# 専用クラスを設ける。気圧は実際の値（約1.45atm）が地球に近く低めな一方、
	# 気温は地球圏基準から大きく外れるため過酷寄りの表示になる。
	"titan": {
		"temp": [30, 40], "pressure": [3, 12], "gravity": [80, 90],
		"radiation": [5, 15], "acid": [10, 25], "atmosphere_type": "thick_toxic", "thermal_leaning": "cold",
		"composition_weights": {"ice": 0.7, "rock": 0.25, "metal": 0.05},
	},
}

## 未調査の既知天体id → AXIS_CLASSESのキー。discover_new_body()の群はswarm_id自体を
## AXIS_CLASSESキーとして直接参照する（"belt"・"earth_trojans"→"trojan"等はswarm呼び出し側で解決）。
const AXIS_CLASS_BY_ID := {
	"mercury": "mercury", "luna": "luna", "mars": "mars",
	"io": "jovian_inner", "ganymede": "jovian_outer", "callisto": "jovian_outer",
	"janus": "jovian_outer", "epimetheus": "jovian_outer",
	"mimas": "jovian_outer", "enceladus": "jovian_outer", "rhea": "jovian_outer",
	"iapetus": "jovian_outer", "titan": "titan",
	"miranda": "jovian_outer", "ariel": "jovian_outer", "umbriel": "jovian_outer",
	"titania": "jovian_outer", "oberon": "jovian_outer",
	"triton": "jovian_outer",
	"pluto": "kuiper", "charon": "kuiper",
	"phobos": "martian_moon", "deimos": "martian_moon",
	"ceres": "belt",
}

## BODIES_TEMPLATEは不変の初期状態、BODIESが実行時に書き換わる作業用コピー。
## Godot 4はconstのDictionary/Array literalを自動的にread-only化するため、
## mark_explored()等での実行時書き換えにはstatic varが要る。だが「ニューゲーム」
## （reset()）で初期状態に戻すには、書き換わっていない原本をどこかに残しておく必要が
## あるため、原本をconst（BODIES_TEMPLATE）として持ち、BODIESはその複製として初期化する。
const BODIES_TEMPLATE := [
	{
		"id": "mercury", "name": "水星", "orbit_radius": 70.0, "orbit_months": 2.9,
		## purpose="改"（火星・金星と同じテラフォーミング対象）。以前は""のままで、
		## mercury_00_heat_warning（events.gd）が案内する「テラフォーミングで気温を
		## 下げるまで待つ」という選択肢が実際には機能しない状態だった（Colonies.
		## _advance_terraform()はpurpose=="改"の天体だけ動くため）。atmosphere_type
		## "vacuum"用のATMOSPHERE_TARGETS（大気産生種による新規大気形成）は既に汎用実装
		## 済みのため、火星と同様この1フィールドの変更だけで有効化できる。
		"status": "uncolonized", "eu": null, "purpose": "改", "explored": false,
		"info": "未調査。組成・環境が判明していない。", "radius_km": 2440.0,
	},
	{
		"id": "venus", "name": "金星", "orbit_radius": 110.0, "orbit_months": 7.4,
		"status": "warning", "eu": -142, "purpose": "改", "explored": true,
		"info": "外殻強化 第2段階・大気上層でCO2固定を継続中。テラフォーミングは長期戦のため継続コストが収入を上回っている。",
		"axes": {"temp": 90, "pressure": 85, "gravity": 0, "radiation": 8, "acid": 80},
		"atmosphere_type": "sulfuric", "thermal_leaning": "hot", "terraform_progress": 4,
		"terraform_progress_by_group": {"atmosphere": 4.0, "sulfur": 4.0}, "composition": "rock",
		"radius_km": 6052.0,
	},
	{
		"id": "chronos", "name": "地球圏（起点）", "orbit_radius": 150.0, "orbit_months": 12.0,
		"status": "origin", "eu": 96, "purpose": "音", "explored": true, "has_trojans": true, "has_moons": true,
		"info": "菌糸網は安定期。定常脈動を継続収集中。ここから胞子が各圏へ放出されている。",
		# temp:0 ＝ species.md「ハビタブルゾーン（200〜350K、中心275K）から±75Kまでは影響値0」の
		# 範囲内（実際の地球平均気温 約288K/15℃はこの範囲に収まる）。以前は5だったが、この式に
		# 従うと5は「275Kから90K以上外れている」ことを意味してしまい(365K/92℃または185K/-88℃)、
		# 起点であるはずの地球圏の気温として矛盾していたため0へ修正。
		"axes": {"temp": 0, "pressure": 5, "gravity": 0, "radiation": 7, "acid": 3},
		"atmosphere_type": "earth_like", "thermal_leaning": "cold", "composition": "rock",
		"radius_km": 6371.0,
		# エリアに施設が既に建った状態でのスタートを想定（habitation.md「エリア」）。
		# 重力順応技術の研究状況に関わらずテラスフィアの重力軸を満たした扱いにし、
		# 稼働中の施設群が生む汚染濃度にも十分な余裕を持たせる（is_natural_terasphere参照）。
		"gravity_adapted": true, "terasphere_pollution_threshold": 50.0,
		"moons": [
			{
				"id": "luna", "name": "月", "host_id": "chronos",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。真空・低重力の衛星、極域に水氷を含むと推測される。",
				"radius_km": 1737.4,
			},
		],
	},
	{
		"id": "mars", "name": "火星", "orbit_radius": 190.0, "orbit_months": 22.6,
		"status": "uncolonized", "eu": null, "purpose": "改", "explored": false, "has_moons": true,
		"info": "未調査。組成・環境が判明していない（希薄なCO2大気――将来のテラフォーミング候補）。",
		"radius_km": 3390.0,
		"moons": [
			{
				"id": "phobos", "name": "フォボス", "host_id": "mars",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。捕獲小惑星説が有力な、火星に最も近い衛星と推測される。",
				"radius_km": 11.0,
			},
			{
				"id": "deimos", "name": "ダイモス", "host_id": "mars",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。フォボスよりさらに小さい、火星の外側の衛星と推測される。",
				"radius_km": 6.0,
			},
		],
	},
	{
		"id": "ceres", "name": "ケレス", "orbit_radius": 240.0, "orbit_months": 55.3,
		"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
		"info": "未調査。小惑星帯唯一の準惑星、水を含む地殻を持つと推測される。", "radius_km": 470.0,
	},
	{
		"id": "belt", "name": "小惑星帯", "orbit_radius": 240.0, "orbit_months": 45.0,
		"kind": "belt", "is_swarm": true, "discovery_prefix": "AB", "discovery_counter": 0, "discovered": [],
		"status": "info", "eu": null, "purpose": "",
		"info": "火星〜木星間に広がる資源クラスター帯。調査のたびに新しい個別天体を発見できる。",
	},
	{
		"id": "jupiter", "name": "木星", "orbit_radius": 300.0, "orbit_months": 142.3,
		# has_moons=trueの天体（固体面を持たないガス/氷惑星）も、衛星ビューでの個別開拓とは別に
		# 大気圏内の浮遊菌糸拠点として直接派遣できる（Colonies/Economy側は天体idベースで完全に
		# 汎用のため、他の天体と同じ扱いで動く。UI側の派遣ボタン表示だけが専用条件だった）。
		# eu:nullは「まだ未定着」を表すだけで、他の未定着天体と同じ意味（旧仕様ではeu=268の
		# 固定値を持っていたが「ガス採取はエウロパ経由」という説明文と矛盾していたため撤去した
		# 経緯がある。今は木星自身にも派遣できるため矛盾は解消している）。
		"status": "info", "eu": null, "purpose": "", "explored": true, "has_trojans": true,
		"has_moons": true,
		"info": "木星本体に固体面はないが、大気圏内の浮遊菌糸拠点によるガス採取が可能。衛星単位の開拓も並行して進められる。",
		"axes": {"temp": 30, "pressure": 95, "gravity": 0, "radiation": 95, "acid": 40},
		"atmosphere_type": "thick_toxic", "thermal_leaning": "cold", "composition": "ice",
		"moons": [
			{
				"id": "io", "name": "イオ", "host_id": "jupiter",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。活火山・高放射線環境と推測される。", "radius_km": 1822.0,
			},
			{
				"id": "europa", "name": "エウロパ", "host_id": "jupiter",
				"status": "healthy", "eu": 45, "purpose": "ガ", "explored": true,
				"info": "ガス資源採取が安定稼働。潮汐熱を利用した浮遊菌糸コロニー。",
				"axes": {"temp": 60, "pressure": 90, "gravity": 90, "radiation": 90, "acid": 3},
				"atmosphere_type": "vacuum", "thermal_leaning": "cold", "composition": "ice",
				"radius_km": 1560.0,
			},
			{
				"id": "ganymede", "name": "ガニメデ", "host_id": "jupiter",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。太陽系最大の衛星・固有磁場あり。", "radius_km": 2634.0,
			},
			{
				"id": "callisto", "name": "カリスト", "host_id": "jupiter",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。放射線帯の外側・比較的静穏と推測される。", "radius_km": 2410.0,
			},
		],
	},
	{
		"id": "saturn", "name": "土星", "orbit_radius": 370.0, "orbit_months": 353.5,
		"status": "info", "eu": null, "purpose": "", "explored": true, "has_moons": true,
		"info": "土星本体に固体面はないが、大気圏内の浮遊菌糸拠点運用が可能。環はまだ手つかずの資源帯。衛星単位の開拓も並行して進められる。",
		"axes": {"temp": 35, "pressure": 90, "gravity": 0, "radiation": 60, "acid": 35},
		"atmosphere_type": "thick_toxic", "thermal_leaning": "cold", "composition": "ice",
		"moons": [
			{
				"id": "janus", "name": "ヤヌス", "host_id": "saturn",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。エピメテウスとほぼ同じ軌道を共有し、数年おきに軌道を入れ替える馬蹄型軌道の片割れと推測される。",
				"radius_km": 90.0,
			},
			{
				"id": "epimetheus", "name": "エピメテウス", "host_id": "saturn",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。ヤヌスとほぼ同じ軌道を共有し、数年おきに軌道を入れ替える馬蹄型軌道の片割れと推測される。",
				"radius_km": 58.0,
			},
			{
				"id": "mimas", "name": "ミマス", "host_id": "saturn",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。巨大クレーターが目立つ小型の氷衛星と推測される。", "radius_km": 198.0,
			},
			{
				"id": "enceladus", "name": "エンケラドゥス", "host_id": "saturn",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。氷火山による水噴出が観測されている氷衛星と推測される。", "radius_km": 252.0,
			},
			{
				"id": "rhea", "name": "レア", "host_id": "saturn",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。土星第二の大きさを持つ氷衛星と推測される。", "radius_km": 764.0,
			},
			{
				"id": "titan", "name": "タイタン", "host_id": "saturn",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。濃い窒素大気とメタンの海を持つ衛星と推測される。", "radius_km": 2575.0,
			},
			{
				"id": "iapetus", "name": "イアペトゥス", "host_id": "saturn",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。両半球で明暗が極端に異なる氷衛星と推測される。", "radius_km": 735.0,
			},
		],
	},
	{
		"id": "uranus", "name": "天王星", "orbit_radius": 440.0, "orbit_months": 1008.2,
		"status": "info", "eu": null, "purpose": "", "explored": true, "has_moons": true,
		"info": "天王星本体に固体面はないが、大気圏内の浮遊菌糸拠点運用が可能。自転軸が大きく傾き、極端な季節変化を持つ。",
		"axes": {"temp": 45, "pressure": 90, "gravity": 0, "radiation": 30, "acid": 30},
		"atmosphere_type": "thick_toxic", "thermal_leaning": "cold", "composition": "ice",
		"moons": [
			{
				"id": "miranda", "name": "ミランダ", "host_id": "uranus",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。断崖絶壁が入り組む複雑な地形を持つ衛星と推測される。", "radius_km": 236.0,
			},
			{
				"id": "ariel", "name": "アリエル", "host_id": "uranus",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。比較的明るい氷質の地表を持つ衛星と推測される。", "radius_km": 579.0,
			},
			{
				"id": "umbriel", "name": "ウンブリエル", "host_id": "uranus",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。天王星の衛星の中でも特に暗い地表を持つと推測される。", "radius_km": 585.0,
			},
			{
				"id": "titania", "name": "チタニア", "host_id": "uranus",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。天王星最大の衛星、峡谷地形が広がると推測される。", "radius_km": 789.0,
			},
			{
				"id": "oberon", "name": "オベロン", "host_id": "uranus",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。天王星の衛星群の最外周、クレーターが目立つと推測される。", "radius_km": 761.0,
			},
		],
	},
	{
		"id": "neptune", "name": "海王星", "orbit_radius": 510.0, "orbit_months": 1977.5,
		"status": "info", "eu": null, "purpose": "", "explored": true, "has_moons": true,
		"info": "海王星本体に固体面はないが、大気圏内の浮遊菌糸拠点運用が可能。太陽系最速の風が吹き荒れる。",
		"axes": {"temp": 50, "pressure": 90, "gravity": 0, "radiation": 25, "acid": 30},
		"atmosphere_type": "thick_toxic", "thermal_leaning": "cold", "composition": "ice",
		"moons": [
			{
				"id": "triton", "name": "トリトン", "host_id": "neptune",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。逆行軌道を持つ、カイパーベルト起源の捕獲天体と推測される。", "radius_km": 1353.0,
			},
		],
	},
	{
		"id": "kuiper", "name": "カイパーベルト", "orbit_radius": 580.0, "orbit_months": 3200.0,
		"kind": "belt", "is_swarm": true, "discovery_prefix": "KB", "discovery_counter": 0, "discovered": [],
		"axis_class": "kuiper",
		"status": "info", "eu": null, "purpose": "",
		"info": "海王星以遠に広がる氷天体クラスター帯。調査のたびに新しい個別天体を発見できる。",
	},
	{
		"id": "pluto", "name": "冥王星", "orbit_radius": 595.0, "orbit_months": 2977.1,
		"status": "uncolonized", "eu": null, "purpose": "", "explored": false, "has_moons": true,
		"info": "未調査。カイパーベルト内縁の準惑星、カロンとほぼ同サイズの二重天体を成すと推測される。",
		"radius_km": 1188.0,
		## カロンは冥王星とほぼ同サイズで共通重心が冥王星の外にある珍しい二重天体だが、
		## ゲーム内の扱いとしては他の衛星（フォボス・ダイモス等）と同じhost_id方式で
		## 統一する。以前はcharonをBODIES直下の独立エントリにしていたため、太陽系マップに
		## 冥王星と別々の点として現れ、公転周期が同じ(2977.1)にもかかわらずorbiterの初期
		## 回転角(_add_body()のrandf()*TAU)が独立に決まるせいで、冥王星の周りを回っている
		## ようには見えず「独立して動いている」ように見える不具合があった。
		"moons": [
			{
				"id": "charon", "name": "カロン", "host_id": "pluto",
				"status": "uncolonized", "eu": null, "purpose": "", "explored": false,
				"info": "未調査。冥王星とほぼ同サイズの衛星（準惑星）、共通重心は冥王星の外にあると推測される。",
				"radius_km": 606.0,
			},
		],
	},
]

## Array.duplicate(true)は再帰的に子Array/Dictionaryも複製する（moons/discovered等の
## ネストも含めて安全にコピーされる）ため、これがBODIESの実行時作業用コピーになる。
static var BODIES: Array = BODIES_TEMPLATE.duplicate(true)

## トロヤ群はhas_trojansを持つ天体の軌道に相乗りするため、専用の軌道半径・周期を持たない。
## 太陽・惑星・L4(またはL5)は常に正三角形を保つ（同一軌道上で60度オフセット）。
## 木星・地球のどちらの軌道上かで表示名・データを出し分ける。is_swarm=trueで小惑星帯と同様に扱う。
## BODIES_TEMPLATEと同じ理由でconst＋作業用コピーに分ける（discovered配列への追加等で書き換えるため）。
const TROJAN_BODIES_TEMPLATE := {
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

static var TROJAN_BODIES: Dictionary = TROJAN_BODIES_TEMPLATE.duplicate(true)

## 「ニューゲーム」用。天体側の可変状態をすべて初期状態に巻き戻す。Colonies/Economy/
## Research/Missions/Eventsの各reset()と合わせてmain.gdから呼ばれ、その後シーンを
## 再読み込みすることでUI側（orbit_map.gdの経過日数等）も新規ゲーム相当に揃う。
static func reset() -> void:
	BODIES = BODIES_TEMPLATE.duplicate(true)
	TROJAN_BODIES = TROJAN_BODIES_TEMPLATE.duplicate(true)

## 衛星ビュー(惑星中心マップ)用のレイアウト。orbit_months は演出用で、
## 実際のガリレオ衛星の共鳴比イオ:エウロパ:ガニメデ=1:2:4におおよそ準拠（カリストのみ比から外れる）。
## get_orbit_months()の輸送日数計算には影響しない（moonにはorbit_monthsキーを持たせず、
## host_id経由で親惑星の実軌道に解決させるため）。
const MOON_LAYOUT := {
	"chronos": {
		"luna": {"orbit_radius": 60.0, "orbit_months": 0.9},  # 実際の朔望月（約29.5日）にほぼ準拠
	},
	"mars": {
		"phobos": {"orbit_radius": 45.0, "orbit_months": 0.4},
		"deimos": {"orbit_radius": 70.0, "orbit_months": 0.9},
	},
	"jupiter": {
		"io": {"orbit_radius": 60.0, "orbit_months": 1.0},
		"europa": {"orbit_radius": 95.0, "orbit_months": 2.0},
		"ganymede": {"orbit_radius": 135.0, "orbit_months": 4.0},
		"callisto": {"orbit_radius": 180.0, "orbit_months": 9.0},
	},
	"saturn": {
		"mimas": {"orbit_radius": 55.0, "orbit_months": 0.7},
		"enceladus": {"orbit_radius": 75.0, "orbit_months": 1.0},
		"rhea": {"orbit_radius": 105.0, "orbit_months": 1.8},
		"titan": {"orbit_radius": 150.0, "orbit_months": 4.0},
		"iapetus": {"orbit_radius": 205.0, "orbit_months": 12.0},
	},
	"uranus": {
		"miranda": {"orbit_radius": 55.0, "orbit_months": 0.5},
		"ariel": {"orbit_radius": 85.0, "orbit_months": 1.0},
		"umbriel": {"orbit_radius": 115.0, "orbit_months": 1.4},
		"titania": {"orbit_radius": 155.0, "orbit_months": 2.8},
		"oberon": {"orbit_radius": 195.0, "orbit_months": 4.5},
	},
	"neptune": {
		"triton": {"orbit_radius": 90.0, "orbit_months": 2.0},
	},
	"pluto": {
		"charon": {"orbit_radius": 55.0, "orbit_months": 0.3},
	},
}

## 馬蹄型軌道（共回転フレームでの疑似近似・厳密な三体力学ではない）。2天体がほぼ同じ半径を
## 共有し、平均角度は通常の公転と同じ速度で進みつつ、2天体間の角度差だけが別途振動する
## （振動が0に近い＝接近、折り返すたびに互いの前後関係が入れ替わる＝実際のヤヌス・
## エピメテウスの軌道交換を模した見た目の演出）。該当する2天体はMOON_LAYOUTには含めず、
## orbit_map.gdの_add_horseshoe_pair()が専用に描画する。
const HORSESHOE_PAIRS := {
	"saturn": {
		"a_id": "janus", "b_id": "epimetheus",
		"orbit_radius": 40.0, "orbit_months": 0.6, "swap_period_months": 8.0,
		"separation_amplitude_deg": 160.0,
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

## get_orbit_months()と同じ考え方。衛星はorbit_radiusを持たず、host_id経由で
## 親天体（実際の太陽からの距離）に解決する（MOON_LAYOUTの座標は衛星ビュー内の演出用の
## 別スケールなので、ここでは使わない）。
static func get_orbit_radius(body: Dictionary) -> float:
	if body.has("orbit_radius"):
		return float(body.orbit_radius)
	if body.has("host_id"):
		return get_orbit_radius(find_body(body.host_id))
	return 0.0

## design/gameloop.md「航続距離」の判定に使う、地球からの実距離（AU、最接近時の目安）。
## ほとんどの天体はorbit_monthsが既に実比率に準拠している（コメント冒頭参照）ため、
## ケプラーの第3法則（軌道長半径a[AU] = 公転周期T[年]の2/3乗）で逆算し、地球(1AU)との
## 差を取るだけで求まる——追加のデータを持たせる必要が無い。ただし以下の3件は
## 「公転周期が同じ＝距離が同じ」という単純化が成り立たないため実値を直接指定する：
## トロヤ群は正三角形配置で公転周期こそ母天体と同じだが実距離は別（地球トロヤ群は
## 太陽-地球と正三角形なので地球からも1AU）、月は地球のごく近傍（軌道長半径という
## 概念自体が馴染まない）。
static func get_distance_from_earth_au(body: Dictionary) -> float:
	if body.id == "chronos":
		return 0.0
	if body.id == "luna":
		return 0.0026  # 実距離 約38万km
	if body.id == "earth_trojans":
		return 1.0  # 太陽-地球と正三角形配置のため、地球からの距離も太陽と同じ1AU
	if body.id == "jupiter_trojans":
		return 4.5  # 木星の軌道長半径とほぼ同程度（L4/L5の位相により変動する目安値）
	if body.has("host_id"):
		return get_distance_from_earth_au(find_body(body.host_id))
	var semi_major_au: float = pow(get_orbit_months(body) / 12.0, 2.0 / 3.0)
	return abs(semi_major_au - 1.0)

## get_distance_au()専用の内部ヘルパー：太陽からの軌道半径（AU）の近似値。トロヤ群は
## 正確には母天体と同じ半径・別角度（get_distance_from_earth_au()の特例値参照）だが、
## 母天体以外を出発点にした距離計算では実際の角度データを持たないため、母天体と同じ
## 半径として近似する（既存のorbit_months準拠の距離計算と同じ「目安」の精度水準）。
static func _orbit_radius_au(body: Dictionary) -> float:
	if body.id == "chronos" or body.id == "earth_trojans":
		return 1.0
	if body.id == "jupiter_trojans":
		return _orbit_radius_au(find_body("jupiter"))
	if body.has("host_id"):
		return _orbit_radius_au(find_body(body.host_id))
	return pow(get_orbit_months(body) / 12.0, 2.0 / 3.0)

static func _is_trojan_swarm(body: Dictionary) -> bool:
	return body.id == "earth_trojans" or body.id == "jupiter_trojans"

## 天体間の実距離（AU、最接近時の目安）。missions.gd in_cruising_range()が、造船所が
## あればそこを出発点として航続距離を判定する（design/gameloop.md「航続距離」、
## design/habitation.md「造船所と出発点」）ために使う一般化版──「造船所の意味を
## 考えれば、そこからの航続距離とみなすべき」というユーザー指摘（2026-08-10）への対応。
## from_bodyが地球（chronos）の場合は既存のget_distance_from_earth_au()（月・トロヤ群の
## 実測値による特例込み）へそのまま委譲し、従来どおりの数値を返す（造船所が無い場合の
## 挙動を一切変えない）。地球以外が出発点の場合は_orbit_radius_au()の差で近似する。
## ただしトロヤ群は母天体と同じ軌道半径を持つため、この単純な差では母天体自身やその
## 衛星との距離が0になってしまう（トロヤ群は正三角形配置で公転位相が60度ずれている、
## という前提が単純差では表現できないため）。片方だけがトロヤ群の場合は余弦定理
## （母天体との60度分離を仮定）で近似し、この崩壊を避ける。
static func get_distance_au(from_body: Dictionary, to_body: Dictionary) -> float:
	if from_body.id == "chronos":
		return get_distance_from_earth_au(to_body)
	var r1: float = _orbit_radius_au(from_body)
	var r2: float = _orbit_radius_au(to_body)
	if _is_trojan_swarm(from_body) != _is_trojan_swarm(to_body):
		return sqrt(r1 * r1 + r2 * r2 - r1 * r2)
	return abs(r1 - r2)

## Research「菌強化」Lv3のスノーライン以遠ボーナス判定に使う。
static func is_beyond_snow_line(body: Dictionary) -> bool:
	return get_orbit_radius(body) > SNOW_LINE_RADIUS

const AREA_RADIUS_DIVISOR := 400.0
const AREA_COUNT_MIN := 1
const AREA_COUNT_MAX := 20

## habitation.md「エリア数の算出（半径ベース）」。radius_kmを持たない天体（固体面の無い
## ガス惑星等）はエリア概念自体が無いためAREA_COUNT_MINを返す。研究ツリーによる拡張分は
## この初期値に別途加算する（habitation.md参照、本関数はベース値のみ）。
static func area_count(body: Dictionary) -> int:
	var radius: float = float(body.get("radius_km", 0.0))
	if radius <= 0.0:
		return AREA_COUNT_MIN
	return clampi(roundi(radius / AREA_RADIUS_DIVISOR), AREA_COUNT_MIN, AREA_COUNT_MAX)

const TERASPHERE_AXIS_THRESHOLD := 10.0
const TERASPHERE_POLLUTION_THRESHOLD := 10.0
const TERASPHERE_TARGET_RADIATION := 7.0  # chronosの実測値に合わせる

## environment.md「テラスフィア」。天体の自然環境（axes）が全軸で閾値以内、かつ汚染濃度も
## 閾値以内であることを指す。ジオデシックドーム・コスモシェルが提供する人工的な同等効果とは
## 別枠（habitation.md参照）──建造物側のプロパティはこの関数を経由せず別途判定する。
##
## chronosは「エリアに既に施設が建った状態でのスタート」を想定しているため2点の例外を持つ：
## (1) gravity_adapted=trueで重力順応技術の研究状況とは無関係に重力軸を満たした扱いにする
##     （地球の重力対策は前提として既に確立している、という設定）
## (2) terasphere_pollution_thresholdで汚染濃度の許容閾値を天体ごとに上書きできるようにし、
##     chronosには最初から稼働している施設群の汚染濃度に対して十分な余裕を持たせる
## どちらも判定自体は動的なまま（固定でtrueを返す特別扱いにはしない）――将来、汚染濃度が
## 極端に悪化すればchronosでもテラスフィアを失いうる、という一貫性を保つため。
static func is_natural_terasphere(body: Dictionary) -> bool:
	var axes: Dictionary = body.get("axes", {})
	if axes.is_empty():
		return false
	for axis in ["temp", "pressure", "radiation", "acid"]:
		if float(axes.get(axis, 100.0)) > TERASPHERE_AXIS_THRESHOLD:
			return false
	# 重力は惑星質量を変える手段が無いため、研究（重力順応技術）を前提技術として扱う
	# （habitation.md「重力順応技術」参照）。未研究の間は実際のgravity値に関わらず常に
	# 未達成とする（body.gravity_adaptedがtrueの天体はこの限りでない）。
	if Research.level_of("gravity_adaptation") <= 0 and not body.get("gravity_adapted", false):
		return false
	var pollution_threshold: float = float(body.get("terasphere_pollution_threshold", TERASPHERE_POLLUTION_THRESHOLD))
	if float(body.get("pollution", 0.0)) > pollution_threshold:
		return false
	return true

## 磁場生成種（species.md「防護系」）による放射線軸の収束。ATMOSPHERE_TARGETS／
## atmosphere_typeの判定とは完全に独立させる──放射線・重力はテラスフィア専用の上乗せ
## 要素であり、既存のテラフォーミング完了（atmosphere_typeがearth_likeになるか）の必須
## 条件には含めない、という設計上の区別のため（environment.md「テラスフィア」参照）。
static func apply_radiation_shielding(body: Dictionary) -> void:
	if not body.has("axes") or not body.axes.has("radiation"):
		return
	if not body.has("radiation_original"):
		body["radiation_original"] = body.axes.radiation
	var progress: float = float(body.get("terraform_progress_by_group", {}).get("radiation", 0.0))
	var t: float = clamp(progress / 100.0, 0.0, 1.0)
	body.axes["radiation"] = roundi(lerp(float(body.radiation_original), TERASPHERE_TARGET_RADIATION, t))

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
	return {
		"axes": axes,
		"atmosphere_type": cls.get("atmosphere_type", "vacuum"),
		"thermal_leaning": cls.get("thermal_leaning", "cold"),
	}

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
	body["thermal_leaning"] = rolled.thermal_leaning
	body["info"] = "調査完了。%s" % composition_text(comp_key)

## 群（小惑星帯・トロヤ群）を調査すると、新しい個別天体を1つ発見する。群自体は何度でも調査できる。
static func discover_new_body(swarm_id: String) -> Dictionary:
	var swarm: Dictionary = find_body(swarm_id)
	if swarm.is_empty():
		return {}
	var counter: int = int(swarm.get("discovery_counter", 0)) + 1
	swarm["discovery_counter"] = counter
	var prefix: String = swarm.get("discovery_prefix", "X")
	# トロヤ群はhost_idを持つため自動的に"trojan"、それ以外の群（小惑星帯・カイパーベルト等）は
	# 既定で"belt"にフォールバックしつつ、群自身がaxis_classを明示していればそちらを優先する
	# （カイパーベルトは小惑星帯と同じ"belt"の組成・気候にしたくないため）。
	var axis_class: String = swarm.get("axis_class", "trojan" if swarm.has("host_id") else "belt")
	var comp_key: String = weighted_composition_key(axis_class)
	var rolled: Dictionary = roll_axes(axis_class)
	var radius_range: Array = AXIS_CLASSES.get(axis_class, {}).get("radius_range", [5, 100])
	var new_id: String = "%s-%03d" % [prefix, counter]
	var new_body := {
		"id": new_id, "name": new_id, "host_id": swarm_id,
		"status": "uncolonized", "eu": null, "purpose": "", "explored": true,
		"composition": comp_key, "axes": rolled.axes, "atmosphere_type": rolled.atmosphere_type,
		"thermal_leaning": rolled.thermal_leaning,
		"radius_km": float(randi_range(int(radius_range[0]), int(radius_range[1]))),
		"info": "新規発見天体。%s" % composition_text(comp_key),
	}
	if not swarm.has("discovered"):
		swarm["discovered"] = []
	swarm["discovered"].append(new_body)
	return new_body

## design/species.md「適合率の算出式」参照テーブルに沿った、軸値0〜100→テキストラベル変換。
## 温度・気圧・重力は「影響値」（0〜100、過酷さの絶対値）だけでは方向が伝わらない
## （気圧90は真空90なのか高圧90なのか区別できない、重力90は実際には低重力を意味するが
## 数字だけ見ると高重力に見えてしまう、温度90も高温90か低温90か分からない）ため、
## species.mdの逆算式で℃・atm・Gの物理量に戻してから表示する。方向のヒントは
## atmosphere_type（気圧）・thermal_leaning（温度）で別途持つ。気圧は常に地表（大気圏）
## 基準の値——木星のようなガス惑星でも採取が行われる上層大気の値であり、内部・中心核の
## 圧力ではない（environment.md「気圧」「大気組成」、ガス採取はシェルマイセリウム化の上層大気操作）。
static func axis_label(axis: String, value: int, atmosphere_type: String = "", thermal_leaning: String = "") -> String:
	match axis:
		"temp":
			return _temp_label(value, thermal_leaning)
		"pressure":
			return _pressure_label(value, atmosphere_type)
		"gravity":
			# 影響値(重力) = clamp(0,100,(1-G/1G)×100) の逆算。値が大きいほど実際のGは低い
			# （＝低重力が過酷、の意味。1G超の高重力は現状未定義：species.md参照）。
			var g: float = clamp(1.0 - value / 100.0, 0.0, 1.0)
			if value < 20: return "重力：%.2fG（標準重力）" % g
			if value < 50: return "重力：%.2fG（低重力寄り）" % g
			return "重力：%.2fG（極低重力）" % g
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

## 影響値(気圧) = clamp(0,100, |log10(atm) − log10(1atm)| × 43) の逆算。真空側か高圧側かは
## 影響値だけでは分からないため、atmosphere_typeで方向を決める
## （vacuum/thin_co2＝真空寄り、thick_toxic/sulfuric＝高圧寄り）。earth_like等・方向不明な
## 場合も数値そのものはatm換算して表示する（以前はここだけ換算せず生の影響値のまま
## 表示されており、地球圏の気圧が他天体と表記が揃わない原因になっていた）。方向が不明な分、
## 「真空寄り」等の文言だけ省略し、符号は真空側（atm≤1）で近似する
## ──earth_likeは値が低く保たれる想定のため誤差は小さい。
static func _pressure_label(value: int, atmosphere_type: String) -> String:
	var vacuum_leaning: bool = atmosphere_type in ["vacuum", "thin_co2"]
	var thick_leaning: bool = atmosphere_type in ["thick_toxic", "sulfuric"]

	var exponent: float = value / 43.0
	var atm: float = pow(10.0, exponent if thick_leaning else -exponent)
	var atm_text: String
	if atm >= 10.0:
		atm_text = "%.1fatm" % atm
	elif atm >= 0.01:
		atm_text = "%.2fatm" % atm
	else:
		atm_text = "%.4fatm" % atm

	if not vacuum_leaning and not thick_leaning:
		if value < 20: return "気圧：%s（標準的）" % atm_text
		if value < 50: return "気圧：%s（厳しい）" % atm_text
		return "気圧：%s（極端）" % atm_text

	var direction: String = "真空" if vacuum_leaning else "高圧"
	if value < 20: return "気圧：%s（標準的）" % atm_text
	if value < 50: return "気圧：%s（%s寄り・厳しい）" % [atm_text, direction]
	return "気圧：%s（%s・極端）" % [atm_text, direction]

## 影響値(温度) = clamp(0,100, (｜体感温度－275K｜－75)/3) の逆算。ハビタブルゾーン
## （200〜350K、中心275K）から±75Kまでは影響値0に潰れるため、value==0は
## 「200〜350Kのどこか」としか言えず具体的な℃は逆算できない（穏やかとだけ表示する）。
## value>0はハビタブルゾーンの外にいることが確定するので、275Kからのズレを
## thermal_leaningの方向（"hot"＝高温側／"cold"＝低温側）へ足し引きしてから℃に変換する。
static func _temp_label(value: int, thermal_leaning: String) -> String:
	if value <= 0:
		return "温度：穏やか（生存に適した気温帯）"
	var offset_k: float = 3.0 * value + 75.0
	var kelvin: float = 275.0 + offset_k if thermal_leaning == "hot" else 275.0 - offset_k
	var celsius_text: String = "%d℃" % roundi(kelvin - 273.15)
	var direction: String = "高温" if thermal_leaning == "hot" else "低温"
	if value < 20: return "温度：%s（%s寄り・やや過酷）" % [celsius_text, direction]
	if value < 50: return "温度：%s（%s・過酷）" % [celsius_text, direction]
	return "温度：%s（%s・極端）" % [celsius_text, direction]

## 天体のatmosphere_typeから、テラフォーミング用の「現状 → 目標」テキストを返す。
## 硫黄・強酸大気は固形の鉱物として地表に固定する方針（金星の既存フレーバー文・
## species.mdの大気産生種＝CO2固定の記述と整合させた延長）。
static func terraform_target_text(body: Dictionary) -> String:
	var atmo_key: String = body.get("atmosphere_type", "")
	var atmo: Dictionary = ATMOSPHERE_TARGETS.get(atmo_key, {})
	if atmo.is_empty():
		return ""
	return "現状：%s ／ 目標：%s" % [atmo.current, atmo.target]

## ATMOSPHERE_TARGETS[atmo_key].target_axesが参照するgroup名の集合を返す（重複無し）。
## colonies.gdが天体ごとに「どのterraform_axis_group（evolved_species.gd）の評価が
## 必要か」を判定するのに使う。earth_like等、target_axesが空の天体は空配列を返す。
static func terraform_groups_for(body: Dictionary) -> Array:
	var atmo_key: String = body.get("atmosphere_type", "")
	var targets: Dictionary = ATMOSPHERE_TARGETS.get(atmo_key, {}).get("target_axes", {})
	var groups: Array = []
	for axis in targets:
		var group: String = targets[axis].get("group", "atmosphere")
		if group not in groups:
			groups.append(group)
	return groups

## グループ別テラフォーミング進捗(0〜100)を実際の軸影響値に反映する。進捗0%時点の軸を基準
## （初回呼び出し時にaxes_originalとしてスナップショット）にして目標値へ線形補間するため、
## 何度呼んでも安定する（呼ぶたびに前回値へ加算していく方式だと二重反映してしまうため）。
## progress_by_groupは{group: 0〜100}。軸ごとにtarget_axes[axis].groupで参照するグループの
## 進捗を使う（大気産生種＝"atmosphere"、硫黄代謝種＝"sulfur"等、species.mdの「役割ごとに
## 完了条件の担当が分かれている」設計を反映）。全グループが100%に達すると大気タイプも
## earth_likeへ切り替える。
static func apply_terraform_progress(body: Dictionary, progress_by_group: Dictionary) -> void:
	if not body.has("axes"):
		return
	var atmo_key: String = body.get("atmosphere_type", "")
	var targets: Dictionary = ATMOSPHERE_TARGETS.get(atmo_key, {}).get("target_axes", {})
	if targets.is_empty():
		return

	if not body.has("axes_original"):
		body["axes_original"] = body.axes.duplicate()

	var original: Dictionary = body.axes_original
	var all_complete: bool = true
	for axis in targets:
		if not original.has(axis):
			continue
		var target_info: Dictionary = targets[axis]
		var group_progress: float = float(progress_by_group.get(target_info.get("group", "atmosphere"), 0.0))
		if group_progress < 100.0:
			all_complete = false
		var t: float = clamp(group_progress / 100.0, 0.0, 1.0)
		body.axes[axis] = roundi(lerp(float(original[axis]), float(target_info.value), t))

	if all_complete and atmo_key != "earth_like":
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
