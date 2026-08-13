extends Node

## gameloop.md「小天体・トロヤ群での調査フロー」+ ②スフィア放出 相当。
## 標準速度: 基本10日 + 地球との軌道月差×2日。FTL(系内高速航行)は将来、研究ツリー解放で短縮予定。

## population_amountはkind=="migrate"専用（他kindは0.0）。到着時に加算する人口を出発時点の
## Habitation.migration_transfer_amount()に固定するため、完了時にmain.gdが
## Research.population_per_ship()を取り直さず済むよう、シグナルで直接運ぶ（habitation.gd
## MIGRATION_SOURCE_MIN_POPULATION参照）。
signal mission_completed(target_id: String, kind: String, species_keys: Array, resource_key: String, population_amount: float)
signal missions_changed()

const BASE_DAYS := 10.0
const DAYS_PER_MONTH_DIFF := 2.0
const SURVEY_COST := 300.0
const DISPATCH_COST := 800.0  # 1株あたり。複数選択時は選んだ株数に比例する
const MIGRATE_COST := 4000.0  # 1隻あたり。Research.population_per_ship()ぶんの人口を運ぶ

## 金属・レアメタルコスト（design/economy.md追記予定：「金属・レアの使い道」）。
## 調査船・菌の輸送は無人の小型カプセルなので金属のみ小額、レアは無（0）。移民船は
## 生命維持区画を積む有人船体のため金属・レアとも大きい。数値はcolonies.gdの月産量
## （M型天体+代謝株で満株時 金属約90/月・レア約20/月）を基準にした初期案の仮値。
const SURVEY_METAL_COST := 30.0
const SURVEY_RARE_COST := 0.0
const DISPATCH_METAL_COST := 10.0  # 1株あたり
const DISPATCH_RARE_COST := 0.0
const MIGRATE_METAL_COST := 300.0  # 1隻あたり
const MIGRATE_RARE_COST := 100.0  # 1隻あたり

var active: Array = []  # [{uid, target_id, target_name, kind, origin_id, species_keys, species_labels, days_left, total_days}]
var _next_uid: int = 0

## targetを行き先とする進行中ミッションを1件返す（無ければnull）。
## detail_panel.gd・orbit_map.gd・labels_layer.gdが同じロジックを共有するための窓口。
func find_active(target_id: String):
	for m in active:
		if m.target_id == target_id:
			return m
	return null

## detail_panel.gd「移民船を送る」ボタン用。find_active()は種類を問わず1件返すため、
## 同じ天体に菌の派遣（dispatch）と移民船（migrate）が同時に進行中の場合に区別できない
## （どちらも独立した輸送なので、片方が進行中でももう片方は送れてよい）。
func find_active_by_kind(target_id: String, kind: String):
	for m in active:
		if m.target_id == target_id and m.kind == kind:
			return m
	return null

## orbit_map.gdの船マーカークリック判定用。マーカーはミッションuidで管理されているため。
func find_by_uid(uid: int):
	for m in active:
		if m.uid == uid:
			return m
	return null

## 「ニューゲーム」用。
func reset() -> void:
	active = []
	_next_uid = 0
	missions_changed.emit()

## habitation.md「造船所」：地球以外にも造船所を持つ天体があれば、そこから発艦できる。
## 造船所が無ければ常に地球起点（従来通り）。
##
## 出発点は「軌道月数が近い方」では選べない──中距離ワープドライブ（"warp_mid"）は
## 換算日数がmin_days_threshold以上の区間にだけ効く（Research.travel_time_multiplier()）
## ため、月数差が大きい（＝倍率適用前の日数が多い）候補の方がしきい値を越えて逆に
## 所要日数が短くなる場合がある。「月数差が近い候補が最速」という前提はワープ技術が
## 単純な一律倍率だった間しか成り立たなかった。そのため各候補の実際の所要日数
## （_travel_days_from()＝倍率適用後）を比較する。
##
## 航続距離判定（in_cruising_range()）も同じ出発点を見るため、AU距離で射程外の候補は
## そもそも比較対象から外す──でなければ「発艦地としては最速だが射程外」という候補が
## 選ばれ、実際は射程内の他の造船所があるのに航続距離外と誤判定されてしまう。全候補が
## 射程外の場合は、日数ではなくAU距離が最も近い候補を返す（in_cruising_range()が
## 「射程外」を正しく判定できればよく、どの候補を指しても結果は変わらないため）。
func calc_travel_origin(target_body: Dictionary) -> String:
	var candidates: Array = [{"body_id": "chronos"}]
	candidates.append_array(Habitation.shipyard_bodies())
	var cruising_range: float = Research.cruising_range_au()
	var best_in_range_id: String = ""
	var best_in_range_days: float = INF
	var best_any_id: String = "chronos"
	var best_any_au: float = INF
	for entry in candidates:
		var origin_body: Dictionary = Bodies.find_body(entry.body_id)
		var au: float = Bodies.get_distance_au(origin_body, target_body)
		if au < best_any_au:
			best_any_au = au
			best_any_id = entry.body_id
		if au > cruising_range:
			continue
		var days: float = _travel_days_from(entry.body_id, target_body)
		if days < best_in_range_days:
			best_in_range_days = days
			best_in_range_id = entry.body_id
	return best_in_range_id if best_in_range_id != "" else best_any_id

func _travel_days_from(origin_id: String, target_body: Dictionary) -> int:
	var target_months: float = Bodies.get_orbit_months(target_body)
	var origin_months: float = Bodies.get_orbit_months(Bodies.find_body(origin_id))
	var diff: float = abs(target_months - origin_months)
	var raw_days: float = diff * DAYS_PER_MONTH_DIFF
	# 短距離・中距離ワープドライブ等（Research.travel_time_multiplier()）は軌道差分にのみ効く。
	# BASE_DAYSは積み込み等の固定オーバーヘッドとして短縮対象に含めない。中距離ワープドライブは
	# 倍率適用前の換算日数（BASE_DAYS + raw_days）が閾値以上の区間にのみ効くため、その基準と
	# なる未短縮の日数をtravel_time_multiplier()に渡す。
	# 長距離ワープドライブ開発後は倍率方式ではなく指数飽和カーブ（Research.saturated_raw_days()）
	# に切り替わる——短距離・中距離の倍率とは重ねがけせず置き換える（research.gd warp_longのコメント参照）。
	if Research.level_of("warp_long") > 0:
		return int(BASE_DAYS + Research.saturated_raw_days(raw_days))
	return int(BASE_DAYS + raw_days * Research.travel_time_multiplier(BASE_DAYS + raw_days))

## detail_panel.gdのボタン文言プレビュー用。実際にミッションを開始する際は、出発地と
## 日数がずれないようcalc_travel_origin()を1回だけ呼んで両方に使う（start_survey等参照）。
func calc_travel_days(target_body: Dictionary) -> int:
	return _travel_days_from(calc_travel_origin(target_body), target_body)

## design/gameloop.md「航続距離」。Research.cruising_range_au()（cruising_range技術で
## 段階的に延伸）を超える天体には調査船・菌の輸送・移民船のいずれも送れない。判定基準は
## 常に地球からの距離ではなく、calc_travel_origin()と同じ出発点（造船所があればそこ、
## 無ければ地球）からの距離にする──「造船所の意味を考えれば、そこからの航続距離と
## みなすべき」というユーザー指摘（2026-08-10）への対応。造船所が無ければ従来どおり
## 地球からの距離のまま変わらない。detail_panel.gd側もこれを見てボタンを無効化する
## （Economy.can_afford()と同じ「事前にUIで弾く」パターン）。
##
## from_idを渡すと、calc_travel_origin()（目的地に最も近い造船所を探す）を使わず、
## その天体を出発点として固定した距離で判定する。移民船（start_migration()）専用──
## 移民船が運ぶのは実在する人口（find_migration_source()が選んだ天体）であり、調査船・
## 菌の輸送のように「どこの拠点からでも積み出せる」荷物ではないため、行き先に近い
## 他天体の造船所を経由して瞬間移動したかのような判定にはできない（ユーザー指摘
## 2026-08-11：「木星の造船所から一気に人を送れてしまうのはおかしい」）。
func in_cruising_range(target_body: Dictionary, from_id: String = "") -> bool:
	var origin_body: Dictionary = Bodies.find_body(from_id) if from_id != "" else Bodies.find_body(calc_travel_origin(target_body))
	return Bodies.get_distance_au(origin_body, target_body) <= Research.cruising_range_au()

func start_survey(body: Dictionary) -> bool:
	if not in_cruising_range(body):
		return false
	if not Economy.spend_all(SURVEY_COST, SURVEY_METAL_COST, SURVEY_RARE_COST):
		return false
	var origin_id := calc_travel_origin(body)
	var days := _travel_days_from(origin_id, body)
	active.append({
		"uid": _next_uid, "target_id": body.id, "target_name": body.name, "kind": "survey",
		"origin_id": origin_id,
		"species_keys": [], "species_labels": [], "days_left": days, "total_days": days,
	})
	_next_uid += 1
	missions_changed.emit()
	return true

## 複数株を1つの胞子に封入して同時に送る（mechanics.md「胞子の封入ルール」）。
## コストは選んだ株数に比例（DISPATCH_COST × 株数）。
func start_dispatch(body: Dictionary, species_keys: Array, species_labels: Array) -> bool:
	if species_keys.is_empty():
		return false
	if not in_cruising_range(body):
		return false
	var count: int = species_keys.size()
	if not Economy.spend_all(DISPATCH_COST * count, DISPATCH_METAL_COST * count, DISPATCH_RARE_COST * count):
		return false
	var origin_id := calc_travel_origin(body)
	var days := _travel_days_from(origin_id, body)
	active.append({
		"uid": _next_uid, "target_id": body.id, "target_name": body.name, "kind": "dispatch",
		"origin_id": origin_id,
		"species_keys": species_keys, "species_labels": species_labels,
		"days_left": days, "total_days": days,
	})
	_next_uid += 1
	missions_changed.emit()
	return true

## research.md「移民実施」。地球圏（chronos）起点で移民船を派遣する（gameloop.md②の
## 航行の枠組みを人間輸送に流用）。Habitation.can_migrate()で居住区の空き容量・
## 移民船建造技術のLv1以上を確認済みであることが前提（main.gd呼び出し側で判定する）。
##
## 運ぶ人口はHabitation.find_migration_source()でその時点最多人口の天体（行き先自身は除く、
## かつMIGRATION_SOURCE_MIN_POPULATION以上の天体）から選び、EUと同じく出発時点で即座に引く
## （Missions.DISPATCH_COST等と同じ「コストは即時徴収・完了は日数待ち」パターン）。以前は
## 送り出し元から人口を引かずHabitation.add_population()で目的地に人口を足すだけだったため、
## 地球の人口が全く減らないまま無から人口が湧く不具合になっていた。
##
## 実際に引く量はHabitation.migration_transfer_amount()（技術上限と供給元人口20%の小さい方）。
## 到着時に同じ量を目的地へ足す必要があるため、mission_completedシグナルで運べるよう
## population_amountとしてミッション情報に保持する（ユーザー報告2026-08-11：火星が
## 供給元に選ばれ続けて人口が0まで枯渇したバグへの対応）。
func start_migration(body: Dictionary) -> bool:
	## 航続距離判定より先にsource_idを決める必要がある（in_cruising_range()のfrom_id用）。
	## 移民船は実在する人口を運ぶため、行き先に近い他天体の造船所を経由して瞬間移動した
	## かのような判定にはできない（ユーザー指摘2026-08-11：「木星の造船所から一気に人を
	## 送れてしまうのはおかしい」）──in_cruising_range()のfrom_id引数のコメント参照。
	var source_id: String = Habitation.find_migration_source(body.id)
	if source_id == "":
		return false
	if not in_cruising_range(body, source_id):
		return false
	if not Economy.spend_all(MIGRATE_COST, MIGRATE_METAL_COST, MIGRATE_RARE_COST):
		return false
	var amount: float = Habitation.migration_transfer_amount(source_id)
	Habitation.remove_population(source_id, amount)
	var origin_id := source_id
	var days := _travel_days_from(origin_id, body)
	active.append({
		"uid": _next_uid, "target_id": body.id, "target_name": body.name, "kind": "migrate",
		"origin_id": origin_id, "population_amount": amount,
		"species_keys": [], "species_labels": [], "days_left": days, "total_days": days,
	})
	_next_uid += 1
	missions_changed.emit()
	return true

## 資源調査採掘船（TODO.md「早期経済バランスの改善案」）。通常の調査船が群
## （Bodies.is_swarm()）から新しい個別小天体を発見するのと同じ形で、こちらは群から
## 資源に富む新しい個別小天体を発見する──既に発見済みの1天体を掘り下げる話ではない。
## 選んだ資源のうちどれか1つを探し当てた時点で完了する──各資源ごとにMining.roll_days()
## で個別に日数を乱数決定し、最短のものが勝つ（「複数選んだ場合、どちらかを探し当てた
## 時点で終了」）。負けた側の資源はsearch_attemptsを進めない（roll_days()はまだ何も
## 記録しない純粋な乱数関数で、実際に勝った1件だけをMining.discover_and_start()が
## 後で記録する、main.gd _on_mission_completed()参照）。移動日数＋探索日数を合算した
## 1本のタイマーで扱う（調査船と同じくミッション中の途中経過は表示しない簡略化）。
func start_mining(swarm_body: Dictionary, resource_keys: Array) -> bool:
	if resource_keys.is_empty():
		return false
	if not Bodies.is_swarm(swarm_body.id):
		return false
	## start_survey()/start_dispatch()/start_migration()と同じ航続距離チェック。ここが
	## 抜けていたため、航続距離外のトロヤ群等にも採掘船を送れてしまっていた（ユーザー報告）。
	if not in_cruising_range(swarm_body):
		return false
	if not Economy.spend_all(SURVEY_COST, SURVEY_METAL_COST, SURVEY_RARE_COST):
		return false
	var best_key: String = resource_keys[0]
	var best_days: int = Mining.roll_days(swarm_body.id, best_key)
	for key in resource_keys.slice(1):
		var days: int = Mining.roll_days(swarm_body.id, key)
		if days < best_days:
			best_days = days
			best_key = key
	var origin_id := calc_travel_origin(swarm_body)
	var total_days := _travel_days_from(origin_id, swarm_body) + best_days
	active.append({
		"uid": _next_uid, "target_id": swarm_body.id, "target_name": swarm_body.name, "kind": "mine",
		"origin_id": origin_id, "resource_key": best_key,
		"species_keys": [], "species_labels": [], "days_left": total_days, "total_days": total_days,
	})
	_next_uid += 1
	missions_changed.emit()
	return true

## save_system.gd用。丸ごと差し替えた上で、以後発行するuidが既存と衝突しないよう
## _next_uidも復元データに合わせて振り直す。
func restore_active(saved: Array) -> void:
	active = saved
	_next_uid = 0
	for m in active:
		_next_uid = max(_next_uid, int(m.get("uid", 0)) + 1)
	missions_changed.emit()

func tick_day() -> void:
	var remaining: Array = []
	var completed: Array = []
	for m in active:
		m.days_left -= 1
		if m.days_left <= 0:
			completed.append(m)
		else:
			remaining.append(m)
	active = remaining
	for m in completed:
		## population_amount導入（2026-08-11）より前のセーブで移民ミッションが飛行中だった
		## 場合、このキーが無いため0.0population扱いになる。出発時点で供給元から引かれた
		## 人口は当時のセーブに既に反映済みで、復元する手掛かりがデータ上に残っていない
		## ため復元は行わない（ユーザー判断2026-08-12：影響は旧セーブの飛行中ミッションに
		## 限られ、他の人口データには波及しないため許容する）。
		mission_completed.emit(m.target_id, m.kind, m.get("species_keys", []), m.get("resource_key", ""), m.get("population_amount", 0.0))
	if completed.size() > 0:
		missions_changed.emit()
