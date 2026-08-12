extends Node

## design/habitation.md「管理区域」相当のオートロード。Coloniesが菌側のコロニーを
## body_idごとに管理するのと対称に、人間側の構造物・エリア施設・人口・政情値を管理する。
##
## ジオデシックドーム・コスモシェルは「テラスフィア環境を提供するプロパティを持つ建造物」
## として扱い、天体の環境データ（Bodies側のaxes）は一切書き換えない
## （environment.md「テラスフィア」のデータ設計上の注意を参照）。

signal zone_changed(body_id: String)
## 暴動が発生した瞬間（riot_activeがfalse→trueに転じた月）だけ発火する。detail_panel.gdの
## 警告表示は該当天体を開いていないと気付けない（実際にプレイヤーから「不満/政情値起因の
## 暴動に気付かなかった」という指摘があった）ため、event_panel.gdがこれを聞いて
## ポップアップ通知する（monthly_tick()参照）。解除時の通知は無い（汚染イベントと同じく
## 巻き戻しの演出は付けない、design/habitation.md「暴動イベント」）。
signal riot_started(body_id: String, reason: String)

## 居住区1つあたりの人口上限。旧値100だと移民船Lv2(100人/隻)以降が1隻で即100%に達し、
## 「居住区不足」暴動条件（RIOT_HOUSING_RATIO_THRESHOLD）がチュートリアル直後の最初の
## 移民でほぼ確実に発火してしまっていたため300に引き上げた（design/habitation.md
## 「人口の自然増減」参照）。
const HABITAT_POPULATION_CAPACITY := 300.0

## label：表示名。requires_tech：Research.level_of(tech_id)>0が建設条件（""は常時可）。
## cost/upkeep：EU一括（建設）＋月次継続コスト。pollution_per_month/pollution_reduction_
## per_month/stability_per_month：monthly_tick()が使う効果値。discontent_per_month/
## discontent_reduction_per_month：不満（discontent、下記「政情・不満・汚染・人口の係数」
## 参照）への月次効果。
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
	## 治安機構：以前は政情値に直接+4/月だったが、議会との違いが「同じ加算の弱い版」
	## でしかなく質的な差が無かったため、不満（discontent）経由の間接効果に置き換えた。
	## 力による統制は暴動そのものは抑えるが、不満は溜まり続ける（下記「政情・不満・汚染・
	## 人口の係数」・_riot_reason_key()参照）。
	"stabilizer": {
		"label": "治安機構", "requires_tech": "migrant_ship",
		"cost": 3000.0, "upkeep": 15.0, "discontent_per_month": 2.0,
		"metal_cost": 90.0, "rare_cost": 15.0,
		## 建造物図鑑（overlay_panel.gd show_facilities()）用の補足。discontent_per_month
		## だけを見ると「不満を増やすだけで意味が無い」ように見えてしまう（ユーザー指摘
		## 2026-08-12）が、主効果は暴動の発火自体の抑制（monthly_tick()のstabilizer_count==0
		## 判定、上のコメント参照）で、数値フィールドでは表現できないためテキストで補足する。
		"effect_note": "暴動の発火自体を抑制する（不満の蓄積そのものは止まらない）",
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
	## （物理的な抑制、暴動は防ぐが不満は逃さない）とは対照的に、統治の正統性で不満
	## そのものを解消する（discontent_reduction_per_month）。加えて、政情不信（下記
	## RIOT_REASON_TEXT["stability"]）による暴動が発火すると、その-3/月が農場・発電所等
	## 他の悪化要因をすべて解消した後も不満0のところで恒久的に相殺されず、政情値が
	## 二度と回復しない罠になっていた（治安機構は暴動の発火自体を止められるが、議会には
	## それを直接押し返す手段が無かったため）。stability_per_monthを小さく復活させ、
	## 「議会があれば政治不信の底からでも漸増できる」という統治の正統性らしい役割を持たせる
	## （stabilizerには同様の直接効果を与えない、design/habitation.md「暴動イベント」参照）。
	"parliament": {
		"label": "議会", "requires_tech": "migrant_ship",
		"cost": 6000.0, "upkeep": 25.0, "discontent_reduction_per_month": 6.0, "stability_per_month": 4.0,
		"metal_cost": 180.0, "rare_cost": 30.0,
	},
	## 光熱反射メガストラクチャー（design/habitation.md「光熱反射メガストラクチャー」）。
	## ミラー3基＋制御装置1基の計4枠1セットで、スノーライン以遠の寒冷天体1つへ日照を
	## 集光・照射し、Compatibility.effective_compatibility()に適合率ボーナスを与える
	## （THERMAL_REFLECTOR_COMPAT_MULTIPLIER）。近日点の高温天体（水星等）に建てるのが
	## 理にかなっている（集光効率が良い）という想定だが、天体を限定する特別ルールは
	## 設けず、他の施設と同じ汎用のcan_build_at()判定（探査済み・コロニーあり・
	## テラスフィア環境）に従う。requires_techはradiative_cooling（放熱工学の理解を
	## 前提にする、という位置づけ。新規の技術ノードは増やさない）。
	"thermal_reflector": {
		"label": "光熱反射鏡", "requires_tech": "radiative_cooling",
		"cost": 8000.0, "upkeep": 20.0,
		"metal_cost": 200.0, "rare_cost": 40.0,
	},
	## 制御装置は同じ天体にミラーが3基（THERMAL_CONTROL_REFLECTOR_REQUIREMENT）揃うまで
	## can_build_at()が建設を許可しない。建設時に照射先の天体（target_body_id）を1つ
	## 選び、以後変更不可にする（galaxy.md「コズミックマイス空間展開」の「型の選択は
	## 展開開始時に固定」と同じ排他ロック、detail_panel.gd「照射先選択」参照）。制御装置を
	## 複数建てれば、それぞれ別の天体を同時に照射できる──水星だけで4枠×2セット分の
	## 余地は無いため、複数照射には別の高温天体への追加展開が要る（ユーザー提案
	## 2026-08-10：「将来的に複数天体へ同時照射も視野に」）。
	"thermal_control": {
		"label": "反射制御装置", "requires_tech": "radiative_cooling",
		"cost": 15000.0, "upkeep": 40.0,
		"metal_cost": 300.0, "rare_cost": 80.0,
	},
}
const THERMAL_CONTROL_REFLECTOR_REQUIREMENT := 3
## 適合率への掛け算ボーナス（Compatibility.effective_compatibility()参照）。天体の
## axes自体は書き換えない（habitation.md「テラスフィア」と同じ「建造物がプロパティを
## 提供する」方針）。初期案の仮値。
const THERMAL_REFLECTOR_COMPAT_MULTIPLIER := 1.25

## 政情・不満・汚染・人口の係数（design/habitation.md「不満」「暴動イベント」「汚染濃度」
## 「人口の自然増減」参照）。初期案の仮値でバランス調整対象、他の月次係数（既存の
## 汚染濃度→政情値の0.05倍等）と桁を揃えてある。
## 汚染の「深刻度」はテラスフィア阻害基準値（Bodies.TERASPHERE_POLLUTION_THRESHOLD=10）を
## 1単位とする正規化値（severity = pollution / 10.0）で、人口・不満への効果はここに揃える。
const POLLUTION_SEVERITY_UNIT := 10.0
## 汚染イベント：閾値を跨いだ瞬間だけ政情値に一括ペナルティを与える（跨いでいる間
## 毎月ではない、既存の`-0.05*pollution`の連続減点と役割を分ける）。テラスフィア阻害の
## 基準値10.0の少し手前で発動させ、「テラスフィア達成不可になる前の警告」として機能させる。
const POLLUTION_CRISIS_THRESHOLD := 8.0
const POLLUTION_CRISIS_STABILITY_HIT := 10.0
## 汚染の蓄積速度が天体の環境（気温・放射線・酸性度、bodies.gd AXIS_CLASSES由来のbody.axes）
## に応じて増える倍率。乱立しなければ他の低減要因で相殺できる、という既存バランス方針
## （design/habitation.md「汚染濃度」）を崩さないよう、上乗せ加算ではなく基礎値への倍率にする。
const POLLUTION_ENV_MULTIPLIER_COEFFICIENT := 0.01
const DISCONTENT_PER_STABILIZER := 2.0
const DISCONTENT_REDUCTION_PER_PARLIAMENT := 6.0
## 政治不信（RIOT_REASON_TEXT["stability"]）による暴動が発火するとRIOT_STABILITY_PENALTY
## (-3/月)が政情値に居座り続けるが、これを直接押し返せるのは議会のこの効果だけ（治安機構は
## 発火自体を止める側で、直接値を押し上げはしない）。FACILITIES["parliament"]の
## stability_per_monthコメント参照。
const PARLIAMENT_STABILITY_PER_MONTH := 4.0
const POLLUTION_DISCONTENT_COEFFICIENT := 0.3
## 人口の自然増加は農場が無ければゼロ（食料不足暴動の理由付けと直結）。容量に近づくほど
## 鈍るロジスティック曲線。減少側は農場の有無に関わらず汚染の深刻度に比例して常に効く。
const POPULATION_GROWTH_RATE := 0.02
const POPULATION_DECLINE_RATE := 0.01
## 暴動：5条件のいずれかで発火する天体ごとの状態（riot_active）。治安機構が1つ以上あれば
## 発火自体は抑制するが、不満は条件が満たされている間そのまま蓄積し続ける。
const RIOT_STABILITY_PENALTY := 3.0
const RIOT_DISCONTENT_PENALTY := 3.0
const RIOT_DISCONTENT_THRESHOLD := 60.0
const RIOT_STABILITY_THRESHOLD := 20.0
const RIOT_HOUSING_RATIO_THRESHOLD := 0.9
const RIOT_TRUST_THRESHOLD := 30.0
## 食料不足条件（RIOT_REASON_TEXT["food"]）だけは、移民直後の猶予期間を設ける。移民の
## 月にはまだ農場を建てる時間が無いため、猶予期間内は暴動として発火させず
## FARM_REMINDER_TEXTのリマインダー表示に留める（design/habitation.md「暴動イベント」）。
const FARM_GRACE_PERIOD_MONTHS := 6.0
const FARM_REMINDER_TEXT := "食料不足が懸念されています。あと%dヶ月以内に%sへ農場を建設してください。"
## 優先順位（食料不足＞不満過多＞政情不信＞居住区不足＞連盟信頼度低下）で表示文言を選ぶ。
## 食料不足が最優先なのは他条件と独立した構造的原因で最もactionable（農場を建てれば
## 直る）なため。不満>政情値なのは、`stability -= 0.05*discontent`の関係上、不満が高ければ
## 政情値も連動して下がりやすく、両方成立時は不満が原因・政情値低下が結果という因果関係の
## 根本側を優先するため。
const RIOT_REASON_TEXT := {
	"food": "食料に対する不安から、%sで暴動が発生しました",
	"discontent": "度重なる不満から、%sで暴動が発生しました",
	"stability": "重度の政治不信により、%sで暴動が発生しました",
	"housing": "居住区の不足により、%sで暴動が発生しました",
	"federation": "連盟への信頼低下により、%sで暴動が発生しました",
}
## riot_started通知（event_panel.gd）用の対処ガイダンス。RIOT_REASON_TEXTが「何が起きたか」
## なのに対し、こちらは「どうすればよいか」。
const RIOT_GUIDANCE_TEXT := {
	"food": "管理区域に農場を1つ建設してください。",
	"discontent": "議会を建設して不満を解消するか、治安機構で暴動の発生自体を抑制してください。",
	"stability": "治安機構・議会の建設、農場・発電所の整備など、政情値を押し上げる対策が必要です。",
	"housing": "居住区を増設し、人口に対する容量の余裕を確保してください。",
	"federation": "通信中継施設を整備し、連盟の通信網を回復させてください。",
}

const GEODESIC_COST := 4000.0
const GEODESIC_UPKEEP := 20.0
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

## 維持費も建設コストと同じ「GEODESIC_UPKEEP×エリア数×COSMO_SHELL_DISCOUNT」に揃える。
## 以前は固定200EUだったため、エリア数が10未満（200÷GEODESIC_UPKEEP(20)が損益分岐点）の
## 天体では、ジオデシックを個別に建てるより維持費が高くつき、コスモシェルの「一括投資で
## 15%割安」という建設コスト側の設計意図と矛盾していた（ユーザー指摘2026-08-11：
## ガニメデ7枠ドーム5建物1100 vs カリスト6枠シェル4建物1325で、シェルの方が高くつき
## EU節約の動機が無かった）。
func cosmo_shell_upkeep(body_id: String) -> float:
	var area_count: int = Bodies.area_count(Bodies.find_body(body_id))
	return GEODESIC_UPKEEP * float(area_count) * COSMO_SHELL_DISCOUNT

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
				if entry.has("facility_target"):
					zone.areas[entry.area_index].facility_target = entry.facility_target
			"cosmo_shell":
				zone.cosmo_shell = true
		zone_changed.emit(entry.body_id)

## 存在しなければ天体のarea_countぶんの空きエリアで新規作成する。既存分もarea_countが
## 増えていれば（研究等での将来拡張）追いエリアを補充する。減ることは無い前提。
func get_zone(body_id: String) -> Dictionary:
	if not zones.has(body_id):
		zones[body_id] = {
			"cosmo_shell": false, "areas": [], "population": 0.0, "stability": 100.0,
			"discontent": 0.0, "riot_active": false, "riot_reason": "",
			"months_since_migration": 0.0, "farm_reminder_active": false, "farm_reminder_months_left": 0.0,
		}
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
## ドーム・コスモシェルは「テラスフィア環境を提供する建造物」（天体の環境データは
## 書き換えない）だが、建設という作業自体は現地の環境に左右される、という考え方
## （実プレイでの指摘：「金星の酸は何とかしないとそもそも建てる事が困難」）。気圧・重力は
## 対象外にする──火星・月を含む多くの天体で常に閾値を超えてしまい、建設を事実上
## ブロックしてしまうため（重力はgeodesic_dome技術が既にgravity_adaptation技術を
## 前提にしており別途担保済み）。酸性度だけを見る：火星[0,10]・月[0,5]は
## 閾値(TERASPHERE_AXIS_THRESHOLD=10)以下に収まる一方、金星[80]は極端に強酸性のため、
## 結果としてテラフォーミングで酸性度を下げるまで金星だけドーム・コスモシェルが
## 建てられなくなる（ジオデシックドームで移民条件のテラスフィアを即座に満たす、という
## 抜け道自体は月・火星ではそのまま残す）。温度は下記construction_blocked_by_heat()で
## 別枠として扱う（酸と違い放射冷却技術で迂回できる、という非対称な設計のため）。
func construction_blocked_by_acid(body_id: String) -> bool:
	var axes: Dictionary = Bodies.find_body(body_id).get("axes", {})
	return float(axes.get("acid", 0.0)) > Bodies.TERASPHERE_AXIS_THRESHOLD

## 高温による建設ブロック（水星「外殻の耐熱温度もですが球殻内温度を逃す先がない」という
## 指摘への対応）。酸性度と違い、こちらはRadiative Cooling技術（放射冷却技術）で常時
## 無視できる──排熱は工学的解決（ラジエーター）が現実的に成立する動的な熱収支の問題で、
## 建設資材自体が腐食する酸性度（静的な耐久性の問題）とは性質が違うため。閾値は
## EXTREME_HEAT_THRESHOLD＝55（火星の温度上限50・水星の温度下限60の間）で、火星・月を
## 巻き込まない。thermal_leaning=="hot"の場合だけ対象にする（寒冷側は原理的に対処しやすい
## ため対象外、design/habitation.md参照）。
const EXTREME_HEAT_THRESHOLD := 55.0

func construction_blocked_by_heat(body_id: String) -> bool:
	if Research.level_of("radiative_cooling") > 0:
		return false
	var body: Dictionary = Bodies.find_body(body_id)
	if body.get("thermal_leaning", "") != "hot":
		return false
	var axes: Dictionary = body.get("axes", {})
	return float(axes.get("temp", 0.0)) > EXTREME_HEAT_THRESHOLD

## エリア施設・ジオデシックドーム・コスモシェルの建設可否に共通する前提条件
## （探査済み・コロニーあり・航続距離内）。エウロパ・金星のように最初から菌が定着済みの
## 天体は、探査・派遣を経由しないためMissions.in_cruising_range()を一度も通らない。
## 航続距離拡張が追いついていない段階でもドーム・造船所を建ててしまえる抜け穴だった
## （ユーザー報告2026-08-11：「エウロパは菌が定住していてジオデシックドームイベント後
## すぐに造船所が作れてしまう」）ため、建設可否を判定する全関数がこのチェックを通す
## 必要がある――過去に一部の関数だけ抜けていたことがあるため、共通ヘルパーに切り出した。
func _construction_prereqs_met(body_id: String) -> bool:
	if not Bodies.find_body(body_id).get("explored", false):
		return false
	if not Colonies.has_colony(body_id):
		return false
	return Missions.in_cruising_range(Bodies.find_body(body_id))

func can_build_geodesic_at(body_id: String, area_index: int) -> bool:
	if not _construction_prereqs_met(body_id):
		return false
	if Research.level_of("geodesic_dome") <= 0:
		return false
	if construction_blocked_by_acid(body_id):
		return false
	if construction_blocked_by_heat(body_id):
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
## target_body_idはfacility_key=="thermal_control"の時だけ意味を持つ（照射先の天体）。
## 空文字列で呼ぶとボタンの有効/無効判定用（対象未選択でもミラー3基・アフォード等は
## 判定できる）になり、対象天体の妥当性チェックはスキップする──実際の建設
## （build_at()）では必ず有効な対象を渡す必要がある。
func can_build_at(body_id: String, area_index: int, facility_key: String, target_body_id: String = "") -> bool:
	if not FACILITIES.has(facility_key):
		return false
	if not _construction_prereqs_met(body_id):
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
	if facility_key == "thermal_control":
		if _thermal_reflector_count(body_id) < THERMAL_CONTROL_REFLECTOR_REQUIREMENT:
			return false
		## design/habitation.md「複数天体への同時照射」：追加の照射先には別の高温天体への
		## 追加展開が要る、という設計のため、1天体につき制御装置は1基まで。これが無いと
		## 同じミラー3基を使い回して2基目の制御装置を建てられ、1セットのミラー投資だけで
		## 複数天体に同時照射できてしまう。
		if _thermal_control_count(body_id) > 0:
			return false
		if target_body_id != "" and not _is_thermal_target_eligible(target_body_id, body_id):
			return false
	return Economy.can_afford(float(spec.cost), float(spec.get("metal_cost", 0.0)), float(spec.get("rare_cost", 0.0)))

func build_at(body_id: String, area_index: int, facility_key: String, target_body_id: String = "") -> bool:
	if facility_key == "thermal_control" and not _is_thermal_target_eligible(target_body_id, body_id):
		return false
	if not can_build_at(body_id, area_index, facility_key, target_body_id):
		return false
	var spec: Dictionary = FACILITIES[facility_key]
	if not Economy.spend_all(float(spec.cost), float(spec.get("metal_cost", 0.0)), float(spec.get("rare_cost", 0.0))):
		return false
	var entry: Dictionary = {
		"body_id": body_id, "kind": "facility", "area_index": area_index,
		"facility_key": facility_key, "days_left": FACILITY_BUILD_DAYS, "total_days": FACILITY_BUILD_DAYS,
	}
	if facility_key == "thermal_control":
		entry["facility_target"] = target_body_id
	in_progress[_area_build_key(body_id, area_index, "facility")] = entry
	zone_changed.emit(body_id)
	return true

func _thermal_reflector_count(body_id: String) -> int:
	var count := 0
	for a in get_zone(body_id).areas:
		if a.facility == "thermal_reflector":
			count += 1
	return count

func _thermal_control_count(body_id: String) -> int:
	var count := 0
	for a in get_zone(body_id).areas:
		if a.facility == "thermal_control":
			count += 1
	return count

## exclude_body_idは制御装置を建設する天体自身──ミラー・制御装置は照射先の天体に
## 光を届けるためのものなので、建設先と照射先が同じ天体になるのは意味を成さない。
func _is_thermal_target_eligible(target_body_id: String, exclude_body_id: String = "") -> bool:
	if target_body_id == "" or target_body_id == exclude_body_id:
		return false
	var body: Dictionary = Bodies.find_body(target_body_id)
	if body.is_empty():
		return false
	if body.get("thermal_leaning", "") != "cold":
		return false
	return Bodies.is_beyond_snow_line(body)

## Compatibility.effective_compatibility()用：target_body_idを照射先に選んだ
## 反射制御装置が（どこかの天体に）1つでもあればボーナス倍率を返す。複数の制御装置が
## 同じ天体を狙っていても重複適用はしない（同じ天体を二重に選ぶ理由が無いため単純な
## 判定にする）。
func thermal_reflector_bonus(target_body_id: String) -> float:
	for body_id in zones.keys():
		for a in zones[body_id].areas:
			if a.facility == "thermal_control" and a.get("facility_target", "") == target_body_id:
				return THERMAL_REFLECTOR_COMPAT_MULTIPLIER
	return 1.0

## コスモシェルはエリアを消費しない天体単位のメガストラクチャー（habitation.md
## 「トリガー条件・コスモシェルの規模」）。既存のジオデシックへの投資は持ち越されない
## （アップグレード時の扱い＝A案、コスト減免ロジックは作らない）。
func can_build_cosmo_shell(body_id: String) -> bool:
	if not _construction_prereqs_met(body_id):
		return false
	if Research.level_of("cosmo_shell") <= 0:
		return false
	if construction_blocked_by_acid(body_id):
		return false
	if construction_blocked_by_heat(body_id):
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

## 移民の月間収支に必要な最低限の黒字（EU/月）。移民直後は目的地のドーム・居住区・
## （農場を建てるための追加ドームも含めて）維持費がのしかかるため、赤字ギリギリの
## 状態で移民すると資金不足のまま食料不足暴動の猶予期間（FARM_GRACE_PERIOD_MONTHS）を
## 迎えてしまう（実際に経済シミュレーションで確認した不具合）。移民先で新たに発生する
## 維持費もEconomy.net_steady_monthly_eu()（Habitation.total_upkeep()を差し引いた実質収支）に
## 既に含まれているため、目的地だけを個別に除外して計算する必要はない。
##
## net_steady_monthly_eu()（採掘船の一時収入を除いた恒常収入）を見る──ユーザー指摘：
## 採掘船（Mining.gd、DEPLETION_MONTHSで枯渇する一時収入）の勢いだけでこの閾値を
## 超えて移民し、採掘が枯渇した後に再び赤字へ戻ると、この安全策の趣旨（移民後も
## 維持できる収支か）が崩れてしまう。
const MIGRATION_MIN_NET_INCOME := 400.0

## ユーザー報告（2026-08-11）：火星が一時的に最大人口の天体になった際、火星宛でない
## （他天体向けの）移民の供給元にfind_migration_source()が自動選出し続け、population_per_ship()
## の固定量を毎回引き続けた結果、火星の人口が0まで枯渇した。供給元は「その時点最多人口」
## というだけでは、成長中の1天体に全ての移民需要が集中し得る──供給元にも最低ライン
## （MIGRATION_SOURCE_MIN_POPULATION未満は供給元にしない）と、1回あたりの上限
## （現在人口のMIGRATION_SOURCE_MAX_SHARE＝20%まで）の両方が必要。
const MIGRATION_SOURCE_MIN_POPULATION := 50.0
const MIGRATION_SOURCE_MAX_SHARE := 0.20

## research.md「移民実施（ミッションフロー）」：居住区が無ければそもそも移民先として選べない。
## テラスフィア環境が無い天体には送れない（habitat自体がテラスフィアのエリアにしか
## 建てられないため通常は既に満たされるが、天然テラスフィアが汚染悪化等で後から失われた
## 場合に、既存の居住区の空き容量だけを根拠に移民を続けさせないための明示チェック）。
func can_migrate(body_id: String) -> bool:
	return migration_blocked_reason(body_id) == ""

## detail_panel.gd用：移民できない理由を人間の読める文言で返す（送れる場合は空文字列）。
## can_migrate()はこれが空かどうかで判定するだけの薄いラッパーにしてある。
func migration_blocked_reason(body_id: String) -> String:
	if Research.level_of("migrant_ship") <= 0:
		return "移民船建造の技術が未開発です"
	## detail_panel.gdの移民船ボタンはこの関数の戻り値（空文字＝送れる）だけを見て
	## 有効・無効を判定するため、Missions.start_migration()側の航続距離チェックが
	## ここに無いと、他の条件が全て満たされていて航続距離だけ外という場合にボタンが
	## 押せる状態のまま表示され、押しても無言で失敗する（start_migration()が
	## in_cruising_range()でfalseを返すだけで、船が出ない理由が伝わらない）。
	## 航続距離はsource_id（実際に人口を送り出す天体）からの距離で判定する必要があるため、
	## find_migration_source()自体に航続距離内という条件を組み込んである（範囲外の天体しか
	## 無い場合はそれを"人口不足"と区別して案内する）。
	var source_id: String = find_migration_source(body_id)
	if source_id == "":
		if _has_migration_population_candidate(body_id):
			return "航続距離外です"
		return "移民元にできるだけの人口を持つ天体がありません"
	if not has_terasphere_coverage(body_id):
		return "テラスフィア環境が整っていません"
	if population_capacity(body_id) <= get_zone(body_id).population:
		return "居住区に空きがありません"
	## 月間収支（レート）が黒字でも、手持ち資金（残高）がMissions.start_migration()の
	## Economy.spend_all()に足りていなければ実際には送れない――ドーム・居住区の建設で
	## EUを使い切った直後はこの状態になりやすい（総資源はEconomy.monthly_tick()で月1回しか
	## 増えないため、月の途中で条件を満たしても次の月次収入まで無言で送れなくなっていた）。
	if not Economy.can_afford(Missions.MIGRATE_COST, Missions.MIGRATE_METAL_COST, Missions.MIGRATE_RARE_COST):
		var missing: Array = []
		if Economy.total_eu < Missions.MIGRATE_COST:
			missing.append("EU")
		if Economy.total_metal < Missions.MIGRATE_METAL_COST:
			missing.append("金属")
		if Economy.total_rare_metal < Missions.MIGRATE_RARE_COST:
			missing.append("レア")
		return "%sが不足しています（移民船には⚡%d EU・⛏️%d・💎%d が必要）" % [
			"・".join(PackedStringArray(missing)),
			int(Missions.MIGRATE_COST), int(Missions.MIGRATE_METAL_COST), int(Missions.MIGRATE_RARE_COST),
		]
	var net_income: float = Economy.net_steady_monthly_eu()
	if net_income < MIGRATION_MIN_NET_INCOME:
		return "恒常収入（採掘船の一時収入を除く）が+%d EU未満のため移民できません（現在：%+d EU/月）" % [
			int(MIGRATION_MIN_NET_INCOME), int(net_income),
		]
	return ""

## missions.gd start_migration()用。移民船が運ぶ人口は湧いて出るのではなく、その時点で
## 最も人口の多い管理区域（exclude_idの行き先自身は除く）から引く――地球圏（chronos）に
## 固定しないのは、将来他天体の人口が地球を上回った場合にも自然に人口の分散元が
## 切り替わるようにするため。pressure.mdの「配線・接続の概念は持たせず」方針に沿い、
## 複数天体にまたがる按分は行わない（1隻の輸送は必ず単一の送り出し元を持つ）。
## MIGRATION_SOURCE_MIN_POPULATION未満の天体は供給元候補にしない（無ければ""＝移民不可）。
## exclude_id（行き先）が航続距離外の候補も除外する――でなければ、人口最多の天体が
## たまたま遠方にあるだけで、近くに送り出せる候補が他にあっても移民が塞き止められる。
func find_migration_source(exclude_id: String = "") -> String:
	var target_body: Dictionary = Bodies.find_body(exclude_id)
	var best_id: String = ""
	var best_pop: float = 0.0
	for body_id in zones.keys():
		if body_id == exclude_id:
			continue
		var pop: float = zones[body_id].population
		if pop < MIGRATION_SOURCE_MIN_POPULATION or pop <= best_pop:
			continue
		if not target_body.is_empty() and not Missions.in_cruising_range(target_body, body_id):
			continue
		best_pop = pop
		best_id = body_id
	return best_id

## migration_blocked_reason()用：航続距離を無視した場合でも供給元候補（人口条件のみ）が
## 1つも無いかどうか。find_migration_source()が""を返したとき、「人口不足」と「候補は
## あるが全て航続距離外」を区別したメッセージを出すために使う。
func _has_migration_population_candidate(exclude_id: String) -> bool:
	for body_id in zones.keys():
		if body_id == exclude_id:
			continue
		if zones[body_id].population >= MIGRATION_SOURCE_MIN_POPULATION:
			return true
	return false

## 1回の移民船で供給元から実際に引く人口。移民船建造技術のLv別上限
## （Research.population_per_ship()）と、供給元人口のMIGRATION_SOURCE_MAX_SHARE（20%）の
## 小さい方にする──技術上限だけで引くと、供給元の人口を大きく削ってしまう
## （MIGRATION_SOURCE_MIN_POPULATION導入前の火星枯渇バグ）。
func migration_transfer_amount(source_id: String) -> float:
	if not zones.has(source_id):
		return 0.0
	return min(Research.population_per_ship(), zones[source_id].population * MIGRATION_SOURCE_MAX_SHARE)

func remove_population(body_id: String, amount: float) -> void:
	var zone: Dictionary = get_zone(body_id)
	zone.population = max(0.0, zone.population - amount)
	zone_changed.emit(body_id)

func add_population(body_id: String, amount: float) -> void:
	var zone: Dictionary = get_zone(body_id)
	zone.population = min(population_capacity(body_id), zone.population + amount)
	zone_changed.emit(body_id)

## 農場収穫イベント（events.gd moon_10/mars_10/venus_10_farm_harvest）完了時の人口ボーナス。
## CHAINのreward辞書（Events._grant_start_reward()）は、そのイベントが_active_idとして
## 選ばれた瞬間にしか発火しない。これらのイベントはrequiresを満たした時点でcheck()が
## 既に真になっていることがあり（火星・金星は「移民済み」の専用チェーンが無く、農場も
## 移民より先に建ててしまえる）、一度も_active_idにならないまま完了しうるため、reward
## 辞書ではなくevent_completedシグナル経由で確実に付与する（federation.gdの
## _on_event_completed()と同じパターン）。
const FARM_HARVEST_POPULATION_BONUS := 30.0
const FARM_HARVEST_EVENT_TARGETS := {
	"moon_10_farm_harvest": "luna",
	"mars_10_farm_harvest": "mars",
	"venus_10_farm_harvest": "venus",
}

func _ready() -> void:
	Events.event_completed.connect(_on_event_completed)

func _on_event_completed(event_id: String) -> void:
	if FARM_HARVEST_EVENT_TARGETS.has(event_id):
		add_population(FARM_HARVEST_EVENT_TARGETS[event_id], FARM_HARVEST_POPULATION_BONUS)

## スノーライン以遠の管理区域は寒冷環境のぶん維持費が嵩む（design/habitation.md
## 「光熱反射メガストラクチャー」節のA案、ユーザー提案2026-08-10・実装2026-08-11）。
## fungal_reinforce Lv3のsnow_line_bonus_multiplier()と同じ「スノーライン以遠かどうか」の
## 二値判定に揃え、寒さの度合いでは連続的に変えないフラット倍率にしてある（連続的な
## 環境severity比例にすると、光熱反射メガストラクチャーの緩和効果と接続する際に
## 「反射でどれだけ緩和されたか」の設計がより複雑になるため、まずは単純な形にした）。
## 初期値1.5倍では実プレイで収支が依然黒字（収入455 - 維持費330）のままで経済的な
## 緊張が弱すぎたというユーザー報告（2026-08-11）を受け3.0倍に引き上げたが、
## 全菌がmax定着した状態でもなお黒字（収入845 - 維持費660）のままだったため、
## 「厳しい中で追加の建物を建てるか現状維持かの選択が生まれる」ラインを狙って
## 5.0倍にさらに引き上げた（同日）。
const SNOWLINE_UPKEEP_MULTIPLIER := 5.0

## 1天体分の月次EU維持費（total_upkeep()・upkeep_by_body()で共有）。
func _zone_upkeep(body_id: String) -> float:
	var zone: Dictionary = zones[body_id]
	var sum: float = 0.0
	if zone.cosmo_shell:
		sum += cosmo_shell_upkeep(body_id)
	for a in zone.areas:
		if a.structure == "geodesic":
			sum += GEODESIC_UPKEEP
		if a.facility != "":
			sum += float(FACILITIES[a.facility].get("upkeep", 0.0))
	if Bodies.is_beyond_snow_line(Bodies.find_body(body_id)):
		sum *= SNOWLINE_UPKEEP_MULTIPLIER
	return sum

## 月次のEU維持費合計。FACILITIES[key].upkeep・GEODESIC_UPKEEP・cosmo_shell_upkeep()は
## データとしては元々存在していたが、どこからも参照されておらず実質無料だった
## （建てた後は収入だけが積み上がり続け、特にテラフォーミングの完了待ちのように
## プレイヤー操作が無い期間にEU・金属・レアが使い道なく溜まり続ける一因になっていた）。
## economy.gd monthly_tick()がこれを月次収入から差し引く。
func total_upkeep() -> float:
	var sum: float = 0.0
	for body_id in zones.keys():
		sum += _zone_upkeep(body_id)
	return sum

## 天体別の維持費内訳（ユーザー提案：show_economy()の産出リストと対にする表示用）。
## Bodies.all_bodies()の並び順（太陽系の内側から外側）に揃え、維持費が0の天体は含めない。
func upkeep_by_body() -> Array:
	var result: Array = []
	for body in Bodies.all_bodies():
		if not zones.has(body.id):
			continue
		var upkeep: float = _zone_upkeep(body.id)
		if upkeep > 0.0:
			result.append({"body_id": body.id, "body_name": body.name, "upkeep": upkeep})
	return result

## 暴動条件の優先順位判定（RIOT_REASON_TEXT参照）。空文字列＝どの条件も未成立。
## 引数のdiscontent/stabilityは、この月に既に汚染・治安機構・議会の効果まで反映した
## 「更新後」の値を渡す（暴動自身の効果を足す前）。食料不足条件だけはmonths_since_migration
## がFARM_GRACE_PERIOD_MONTHS未満の間は成立させない（猶予期間中はfarm_reminder側で扱う、
## monthly_tick()参照）。
func _riot_reason_key(zone: Dictionary, habitat_count: int, farm_count: int,
		population: float, capacity: float, discontent: float, stability: float,
		months_since_migration: float) -> String:
	if zone.areas.size() >= 3 and habitat_count >= 1 and farm_count == 0 \
			and months_since_migration >= FARM_GRACE_PERIOD_MONTHS:
		return "food"
	if discontent >= RIOT_DISCONTENT_THRESHOLD:
		return "discontent"
	if stability <= RIOT_STABILITY_THRESHOLD:
		return "stability"
	if capacity > 0.0 and population / capacity >= RIOT_HOUSING_RATIO_THRESHOLD:
		return "housing"
	if Federation.formed and Federation.trust <= RIOT_TRUST_THRESHOLD:
		return "federation"
	return ""

## detail_panel.gd等UI用：現在の暴動状態を通知文言に整形する（暴動中でなければ空文字列）。
func riot_message(body_id: String) -> String:
	var zone: Dictionary = get_zone(body_id)
	if not bool(zone.get("riot_active", false)):
		return ""
	var reason: String = zone.get("riot_reason", "")
	var body: Dictionary = Bodies.find_body(body_id)
	return String(RIOT_REASON_TEXT.get(reason, "")) % body.get("name", body_id)

## overlay_panel.gd「イベント一覧」の警告セクション用：現在riot_activeな天体をまとめて
## 返す（[{body_id, reason}]）。riot_message()は天体を1つ指定して呼ぶ前提だが、一覧表示は
## 全天体を横断して集める必要があるため、shipyard_bodies()と同じ全ゾーン走査にする
## （ユーザー指摘：暴動のポップアップ通知は発生の瞬間しか出ず閉じると一覧のどこにも
## 残らないため、対応が終わるまで一覧に出し続ける）。
func active_riots() -> Array:
	var result: Array = []
	for body_id in zones.keys():
		if bool(zones[body_id].get("riot_active", false)):
			result.append({"body_id": body_id, "reason": zones[body_id].get("riot_reason", "")})
	return result

## detail_panel.gd等UI用：食料不足の猶予期間中（暴動としてはまだ発火していない）の
## リマインダー文言。猶予期間外（暴動側で扱われる）・農場既にありなら空文字列。
func farm_reminder_message(body_id: String) -> String:
	var zone: Dictionary = get_zone(body_id)
	if not bool(zone.get("farm_reminder_active", false)):
		return ""
	var months_left: int = int(ceil(float(zone.get("farm_reminder_months_left", 0.0))))
	var body: Dictionary = Bodies.find_body(body_id)
	return FARM_REMINDER_TEXT % [months_left, body.get("name", body_id)]

## 月次の汚染濃度・不満・政情値・人口増減（design/habitation.md「汚染濃度」「不満」
## 「暴動イベント」「人口の自然増減」「政情値」）。信仰度／感応度のミスマッチ
## （culture.md連携）は将来拡張のため未実装。バランスは初期案の仮値。
func monthly_tick() -> void:
	for body_id in zones.keys():
		var zone: Dictionary = zones[body_id]
		var body: Dictionary = Bodies.find_body(body_id)
		if body.is_empty():
			continue
		## 移民が発生するまで（population<=0）は一切変化させない。detail_panel.gdが
		## 天体詳細を表示するだけでget_zone()を呼びzonesにエントリが作られるため、この
		## ガードが無いと居住区どころか移民すらしていない天体まで政情値・不満・汚染濃度が
		## 毎月動いてしまっていた（Federation.monthly_tick()が既に同じ判定をしている、
		## federation.gd参照）。汚染濃度は元々habitat_count/power_plant_countが0なら
		## 増えないが、居住区を移民前に建てた場合はこのガードが無いと"無人の建物"だけで
		## 汚染が進んでしまうため、「汚染は人類由来」という前提もこのガードで保証する。
		if zone.population <= 0.0:
			continue

		## 移民からの経過月数（食料不足暴動の猶予期間、FARM_GRACE_PERIOD_MONTHS判定用）。
		## population<=0の間はこのforループ自体に入らないため自然に増えない。
		var months_since_migration: float = float(zone.get("months_since_migration", 0.0)) + 1.0
		zone.months_since_migration = months_since_migration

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

		var axes: Dictionary = body.get("axes", {})

		## 汚染濃度：天体の気温・放射線・酸性度が高いほど蓄積が速くなる（乱立しなければ
		## 相殺できる、という既存バランスを壊さないよう上乗せではなく倍率で効かせる）。
		var pollution_env_severity := 0.0
		for axis in ["temp", "radiation", "acid"]:
			pollution_env_severity = max(pollution_env_severity, float(axes.get(axis, 0.0)))
		var pollution: float = float(body.get("pollution", 0.0))
		pollution += float(habitat_count + power_plant_count) * 1.0 \
			* (1.0 + POLLUTION_ENV_MULTIPLIER_COEFFICIENT * pollution_env_severity)
		pollution -= float(purifier_count) * 6.0
		if has_structure:
			pollution -= 2.0
		pollution = max(0.0, pollution)
		body["pollution"] = pollution

		## 汚染イベント：閾値を跨いだ瞬間だけ一括ペナルティ（跨いでいる間ずっとではない）。
		var pollution_crisis: bool = pollution >= POLLUTION_CRISIS_THRESHOLD
		var stability: float = zone.stability
		if pollution_crisis and not bool(body.get("pollution_crisis_active", false)):
			stability -= POLLUTION_CRISIS_STABILITY_HIT
		body["pollution_crisis_active"] = pollution_crisis

		var severity: float = pollution / POLLUTION_SEVERITY_UNIT

		## 不満：治安機構は暴動の発火自体を抑える代わりに不満を溜め、議会は不満そのものを
		## 解消する。汚染も不満を押し上げる（政情値には既存の-0.05*pollutionと二重に効く、
		## 「どちらにも影響する」という設計意図通り）。
		var discontent: float = float(zone.get("discontent", 0.0))
		discontent += float(stabilizer_count) * DISCONTENT_PER_STABILIZER
		discontent -= float(parliament_count) * DISCONTENT_REDUCTION_PER_PARLIAMENT
		discontent += POLLUTION_DISCONTENT_COEFFICIENT * severity
		discontent = max(0.0, discontent)

		## 人口の自然増減：farm_countが0なら増加しない（食料不足暴動の理由付けと直結）。
		## 容量に近づくほど鈍るロジスティック増加、汚染の深刻度に比例した減少は農場の
		## 有無に関わらず常に効く。
		var capacity: float = float(habitat_count) * HABITAT_POPULATION_CAPACITY
		var population: float = zone.population
		if capacity > 0.0 and farm_count > 0:
			population += POPULATION_GROWTH_RATE * population * (1.0 - population / capacity)
		population -= POPULATION_DECLINE_RATE * population * severity
		if capacity > 0.0:
			population = min(population, capacity)
		population = max(0.0, population)

		if capacity > 0.0:
			stability -= 0.1 * (population / capacity)
		if farm_count == 0:
			stability -= 2.0
		if power_plant_count == 0:
			stability -= 2.0
		stability -= 0.05 * pollution
		## ドーム・コスモシェルで密閉された区域は外界の環境変化から隔離される（汚染濃度と
		## 同じ扱い、上記has_structure参照）。天体の自然環境にそのまま依存している場合のみ、
		## 5軸の危険度（テラスフィア閾値からの超過分）を政情不安として反映する。
		if not has_structure:
			var env_severity := 0.0
			for axis in ["temp", "pressure", "radiation", "acid"]:
				env_severity = max(env_severity, float(axes.get(axis, 0.0)) - Bodies.TERASPHERE_AXIS_THRESHOLD)
			stability -= 0.1 * env_severity
		stability -= 0.05 * discontent
		stability += float(parliament_count) * PARLIAMENT_STABILITY_PER_MONTH
		## 惑星連盟発足後（design/habitation.md「惑星連盟と通信ネットワーク」）、スノーライン
		## 以遠かつ通信中継施設のカバー外の管理区域は「通信途絶時の海賊行為」ぶんの政情値を失う。
		## 新規メカニクスを作らず、既存の政情値低下→危機系イベント発火率上昇のパターンに
		## そのまま乗せる。
		if Federation.formed and population > 0.0 and Bodies.is_beyond_snow_line(body) \
				and not Federation.has_comm_coverage(body_id):
			stability -= Federation.UNCOVERED_ZONE_STABILITY_PENALTY

		## 暴動：5条件を優先順位付きで判定し、治安機構が無ければ政情値・アクティブ状態に
		## 反映する。治安機構がある場合も抑制されるのは発火（stability減点・通知）だけで、
		## 不満はどちらの場合も条件が成立している間ずっと蓄積し続ける
		## （「暴動は防ぐが不満は逃さない」、FACILITIES["stabilizer"]のコメント参照）。
		var was_riot_active: bool = bool(zone.get("riot_active", false))
		var reason: String = _riot_reason_key(
			zone, habitat_count, farm_count, population, capacity, discontent, stability, months_since_migration
		)
		var riot_active := false
		if reason != "":
			discontent += RIOT_DISCONTENT_PENALTY
			if stabilizer_count == 0:
				stability -= RIOT_STABILITY_PENALTY
				riot_active = true
		zone.riot_active = riot_active
		zone.riot_reason = reason if riot_active else ""
		## 該当天体の詳細パネルを開いていないと気付けない、という指摘への対応
		## （riot_started参照）。発生の瞬間（false→true）だけ通知し、解除は無音のまま。
		if riot_active and not was_riot_active:
			riot_started.emit(body_id, reason)

		## 食料不足リマインダー：暴動として発火するのはFARM_GRACE_PERIOD_MONTHSヶ月後からだが、
		## それ以前（猶予期間中）も農場0のままなら「あとnヶ月」で建設を促す。月移民直後に
		## いきなり暴動が起きるのはリアリティが無い、という指摘への対応（design/habitation.md
		## 「暴動イベント」）。
		var food_shortage_eligible: bool = zone.areas.size() >= 3 and habitat_count >= 1 and farm_count == 0
		var farm_reminder_active: bool = food_shortage_eligible and months_since_migration < FARM_GRACE_PERIOD_MONTHS
		zone.farm_reminder_active = farm_reminder_active
		zone.farm_reminder_months_left = max(0.0, FARM_GRACE_PERIOD_MONTHS - months_since_migration) if farm_reminder_active else 0.0

		zone.discontent = clamp(discontent, 0.0, 100.0)
		zone.population = population
		zone.stability = clamp(stability, 0.0, 100.0)
