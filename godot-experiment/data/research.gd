extends Node

## design/research.md「技術ツリー」の最小実装。design/research.md本体が想定する
## 研究蓄積（複数の発生源から蓄積し閾値でアンロック）は本格実装せず、まずは
## EUを直接消費して開発する単純な形にする（調査・派遣と同じコスト構造で揃える）。
##
## 用語の整理（ユーザー合意）：
## 「アンロック」＝この技術を開発できる状態かどうか（requiresの前提レベルを満たしているか）。
## 「開発」＝実際にLv0→Lv1等、1段階レベルを上げる行動そのもの。
## requiresが空の技術（ワープドライブ等）は前提条件が無いため最初からアンロック状態にあり、
## 開発（Lv0→Lv1）だけがコストを要する行動になる。

signal tech_developed(tech_id: String, new_level: int)
signal development_started(tech_id: String, days: int)
## overlay_panel.gd「技術ツリーの残り日数がリアルタイムに減っていかない」という指摘への
## 対応。tech_developedは実際にレベルが上がった瞬間にしか飛ばないため、開発中の
## 「残りN日」表示を毎日更新するにはこちらが要る（tick_day()の最後で無条件に発火）。
signal day_ticked()

## design/research.md「ブランチ構成」のブランチID→表示名・色。技術ツリー画面の
## GraphFrame（カテゴリ枠）の色分けに使う。残りのブランチ（テラフォーミング・通信
## インフラ等）を追加する際はここにエントリを足すだけでよい。
const BRANCHES := {
	"space": {"label": "宇宙特有技術", "color": Color(0.890, 0.635, 0.302, 0.35)},
	"fungal": {"label": "菌種", "color": Color(0.290, 0.671, 0.620, 0.35)},
	"migration": {"label": "移民", "color": Color(0.55, 0.55, 0.85, 0.35)},
}

## levels: [{cost, dev_days, ...効果...}, ...]。配列のインデックス0がLv1の内容（Lv0は
## 「未開発」で効果を持たない）。requires: [{tech_id, min_level}, ...]。dev_daysは
## develop()実行後、実際に効果が反映されるまでの日数（Missions.active・DISPATCH_COSTと
## 同じ「コストは即時徴収・完了は日数待ち」パターン。tick_day()参照）。branchはBRANCHES
## のキー（技術ツリー画面のGraphFrame分類に使う）。
const TECH := {
	"warp_short": {
		"id": "warp_short", "name": "短距離ワープドライブ", "branch": "space",
		"desc": "軌道差による移動日数を短縮する（宇宙特有技術ブランチ）。既に移動中のミッションには影響しない。",
		"requires": [],
		"levels": [
			{"cost": 5000.0, "dev_days": 30, "travel_time_mult": 0.6},
		],
	},
	"fungal_reinforce": {
		"id": "fungal_reinforce", "name": "菌強化", "branch": "fungal",
		"desc": "全株の耐性値を底上げし、適合率を上げやすくする（菌種ブランチ）。Lv3でスノーライン以遠の天体にも追加ボーナスが掛かり、実用的な生息が可能になる。",
		"requires": [],
		"levels": [
			{"cost": 2000.0, "dev_days": 30, "resistance_mult": 1.15},
			{"cost": 4000.0, "dev_days": 45, "resistance_mult": 1.3},
			{"cost": 7000.0, "dev_days": 60, "resistance_mult": 1.45, "snow_line_bonus": 1.4},
		],
	},
	"gravity_adaptation": {
		"id": "gravity_adaptation", "name": "重力順応技術", "branch": "migration",
		"desc": "人工重力アシスト構造・強化外骨格等で重力の影響を構造的に相殺する（移民ブランチ）。惑星の質量そのものを変えるわけではないが、environment.md「テラスフィア」の重力軸判定を有効化する前提技術になる。宇宙特有技術ブランチと同様、天体側の状態がゲートになるためrequiresは空。",
		"requires": [],
		"levels": [
			{"cost": 6000.0, "dev_days": 45},
		],
	},
	## 高温（design/habitation.md「建設自体を阻む環境条件」）による建設ブロックを常時
	## 無視できるようにする技術。重力順応技術と同じ立て付け（惑星側の実際の値を書き換え
	## ず、判定だけを迂回する）だが、性質は非対称──酸性度は「建設資材自体が腐食する」
	## 静的な耐久性の問題でテラフォーミングでしか解消できないのに対し、高温は「排熱先が
	## 無い」動的な熱収支の問題で、放射冷却（ラジエーター）という工学的解決策が現実的に
	## 成立するため、こちらは技術で迂回できる、という設計上の区別。
	"radiative_cooling": {
		"id": "radiative_cooling", "name": "放射冷却技術", "branch": "migration",
		"desc": "熱をラジエーターで惑星外まで逃がし、極端な高温環境でもドーム内部の温度上昇を抑える（移民ブランチ）。惑星の実際の温度は変えないが、Habitation.construction_blocked_by_heat()の高温判定を常時無視できるようになる（重力順応技術が重力軸を無視できるようにするのと同じ扱い）。",
		"requires": [],
		"levels": [
			{"cost": 6000.0, "dev_days": 45},
		],
	},
	"geodesic_dome": {
		"id": "geodesic_dome", "name": "ジオデシックドーム", "branch": "migration",
		"desc": "半球ドームでエリア単位のテラスフィア環境を人工的に提供する（移民ブランチ）。天体の環境データ（axes）は書き換えず、建造物自身がプロパティとして持つ（habitation.md「トリガー条件・コスモシェルの規模」参照）。研究解放後、Habitation.build_facility()でエリアに実際に建設する。ドーム自体は気温・気圧・放射線は遮断できても天体固有の重力までは変えられないため、重力順応技術を前提とする。",
		"requires": [{"tech_id": "gravity_adaptation", "min_level": 1}],
		"levels": [
			{"cost": 4000.0, "dev_days": 30},
		],
	},
	"cosmo_shell": {
		"id": "cosmo_shell", "name": "コスモシェル", "branch": "migration",
		"desc": "天体全体を覆う全球シェルで、天体単位のテラスフィア環境を提供する（メガストラクチャー級）。ジオデシックドームの上位互換で、既存のジオデシックへの投資は持ち越されない（habitation.md「アップグレード時の扱い」参照）。",
		"requires": [{"tech_id": "geodesic_dome", "min_level": 1}],
		"levels": [
			{"cost": 60000.0, "dev_days": 90},
		],
		## メガストラクチャー級という規模感を伝えるイメージ（overlay_panel.gd
		## _show_tech_detail()）。他の技術には無い任意フィールド（無ければ通常表示のまま）。
		"image": "res://images/cosmo_shell.webp",
	},
	"migrant_ship": {
		"id": "migrant_ship", "name": "移民船建造", "branch": "migration",
		"desc": "地球圏から人間居住が可能な天体へ移民船を派遣する（移民ブランチ）。居住区を含む管理区域施設（居住区・農場・発電所・浄化施設・治安機構・通信中継施設）は全てLv1で一括解放する。requiresは空（天体側のテラスフィア状態がゲートになるため）。",
		"requires": [],
		"levels": [
			{"cost": 5000.0, "dev_days": 30, "population_per_ship": 50.0},
			{"cost": 8000.0, "dev_days": 45, "population_per_ship": 100.0},
			{"cost": 12000.0, "dev_days": 60, "population_per_ship": 200.0},
		],
	},
}

var levels: Dictionary = {}  # tech_id -> int（現在のレベル。未開発は0）
var in_progress: Dictionary = {}  # tech_id -> {target_level, days_left, total_days}

func level_of(tech_id: String) -> int:
	return int(levels.get(tech_id, 0))

func max_level(tech_id: String) -> int:
	return TECH.get(tech_id, {}).get("levels", []).size()

## 前提技術のレベル条件を満たしているか（requiresが空なら常にtrue）。
func is_unlocked(tech_id: String) -> bool:
	var tech: Dictionary = TECH.get(tech_id, {})
	if tech.is_empty():
		return false
	for req in tech.get("requires", []):
		if level_of(req.tech_id) < req.min_level:
			return false
	return true

func can_develop(tech_id: String) -> bool:
	if in_progress.has(tech_id):
		return false
	if not is_unlocked(tech_id):
		return false
	var next_level: int = level_of(tech_id) + 1
	if next_level > max_level(tech_id):
		return false
	var cost: float = TECH[tech_id].levels[next_level - 1].cost
	return Economy.total_eu >= cost

func is_in_progress(tech_id: String) -> bool:
	return in_progress.has(tech_id)

func days_left_for(tech_id: String) -> int:
	return int(in_progress.get(tech_id, {}).get("days_left", 0))

## Lv0→Lv1のように1段階だけレベルを上げる。複数レベル一気に、はできない
## （各段階でrequires・costを個別に判定させるため）。コストは即時徴収するが、効果が
## 実際に反映される（levels[]が上がる）のはdev_days日後──tick_day()参照。同じtech_idを
## 重ねて開発することはできない（can_develop()がin_progress中を弾く）。
func develop(tech_id: String) -> bool:
	if not can_develop(tech_id):
		return false
	var next_level: int = level_of(tech_id) + 1
	var level_data: Dictionary = TECH[tech_id].levels[next_level - 1]
	if not Economy.spend(level_data.cost):
		return false
	var days: int = int(level_data.get("dev_days", 0))
	if days <= 0:
		levels[tech_id] = next_level
		tech_developed.emit(tech_id, next_level)
	else:
		in_progress[tech_id] = {"target_level": next_level, "days_left": days, "total_days": days}
		development_started.emit(tech_id, days)
	return true

## Missions.tick_day()と同じ日次パターン。orbit_map.gdの日次ループから呼ぶ。
func tick_day() -> void:
	var completed: Array = []
	for tech_id in in_progress:
		in_progress[tech_id].days_left -= 1
		if in_progress[tech_id].days_left <= 0:
			completed.append(tech_id)
	for tech_id in completed:
		var target_level: int = in_progress[tech_id].target_level
		in_progress.erase(tech_id)
		levels[tech_id] = target_level
		tech_developed.emit(tech_id, target_level)
	day_ticked.emit()

## 現在のレベルのlevels[]エントリが`key`を持つ技術を全て掛け合わせる（同種の効果を持つ
## 技術が将来増えても、個別に条件分岐を足さず対応できるようにする共通ヘルパー）。
func _current_level_effect_product(key: String) -> float:
	var mult: float = 1.0
	for tech_id in TECH:
		var lv: int = level_of(tech_id)
		if lv <= 0:
			continue
		var level_data: Dictionary = TECH[tech_id].levels[lv - 1]
		if level_data.has(key):
			mult *= float(level_data[key])
	return mult

## 移動日数短縮の合成倍率（短距離ワープドライブ等）。
func travel_time_multiplier() -> float:
	return _current_level_effect_product("travel_time_mult")

## 適合率算出時、株の耐性値に掛ける合成倍率（菌強化等）。Compat.total_compatibility()参照。
func resistance_multiplier() -> float:
	return _current_level_effect_product("resistance_mult")

## スノーライン以遠の天体にのみ追加で掛かる合成倍率（菌強化Lv3等）。
## Bodies.is_beyond_snow_line()と組み合わせてCompat.effective_compatibility()が使う。
func snow_line_bonus_multiplier() -> float:
	return _current_level_effect_product("snow_line_bonus")

## 移民船1隻あたりの輸送人数（migrant_shipの現在レベルのlevels[]から直接参照）。
## 他の倍率系（_current_level_effect_product）と違い他技術と掛け合わせる値ではないため専用にする。
func population_per_ship() -> float:
	var lv: int = level_of("migrant_ship")
	if lv <= 0:
		return 0.0
	return float(TECH["migrant_ship"].levels[lv - 1].get("population_per_ship", 0.0))

## 「ニューゲーム」用。
func reset() -> void:
	levels = {}
	in_progress = {}

func get_save_state() -> Dictionary:
	return {"levels": levels, "in_progress": in_progress}

func load_save_state(data: Dictionary) -> void:
	levels = data.get("levels", {}).duplicate()
	in_progress = data.get("in_progress", {}).duplicate(true)
