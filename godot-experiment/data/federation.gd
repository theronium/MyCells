extends Node

signal trust_changed(value: float, formed: bool)

## design/habitation.md「惑星連盟と通信ネットワーク」のオートロード。管理区域ごとの
## 政情値（Habitation.zones[id].stability）とは別に、複数天体をまたぐ連盟全体の
## まとまり（信頼度）を持つ。月・火星・金星の3天体全てに人類が定着した時点で自動発足する
## （トリガー判定はevents.gd CHAINの新規イベントfederation_00_formedが行い、
## Events.event_completedシグナル経由でformed=trueにする。他のCHAINイベントと同じく
## checkは毎フレーム再評価されるだけの純粋な条件式なので、発足という「一度きりの
## 状態変化」はイベント完了シグナル側で拾う）。

const INITIAL_TRUST := 100.0
const TRUST_MIN := 0.0
const TRUST_MAX := 100.0
## 非カバー天体1つあたりの月次信頼度ペナルティ・全カバー時の回復量。初期案の仮値で
## バランス調整対象（habitation.gd政情値のstabilizer/parliament効果と同程度の桁に揃えた）。
const TRUST_PENALTY_PER_UNCOVERED := 5.0
const TRUST_RECOVERY := 2.0
## 非カバー管理区域が受ける政情値ペナルティ（Habitation.monthly_tick()から参照）。
## habitation.mdの「政情値が閾値を下回るとevents.md「危機系イベント」の発火率上昇」
## パターンにそのまま乗せる形で、新規メカニクスを作らずに「通信途絶時の海賊行為」を表現する。
const UNCOVERED_ZONE_STABILITY_PENALTY := 3.0

var formed: bool = false
var trust: float = INITIAL_TRUST

func reset() -> void:
	formed = false
	trust = INITIAL_TRUST

func get_save_state() -> Dictionary:
	return {"formed": formed, "trust": trust}

func load_save_state(data: Dictionary) -> void:
	formed = data.get("formed", false)
	trust = float(data.get("trust", INITIAL_TRUST))

func _ready() -> void:
	Events.event_completed.connect(_on_event_completed)

func _on_event_completed(event_id: String) -> void:
	if event_id == "federation_00_formed":
		formed = true
		trust = INITIAL_TRUST
		trust_changed.emit(trust, formed)

## スノーライン以内（Bodies.is_beyond_snow_line()がfalse）は、天体を問わずどこか1箇所に
## 通信中継施設があれば全域カバーされる（design/habitation.md「通信ネットワークの
## カバー範囲」）。スノーラインを超える天体は、その天体自身の管理区域に通信中継施設が
## 必要（群の場合は群自身のゾーンだけを見る――トロヤ群の個別発見天体ごとの判定までは
## 行わない簡略化。中継拠点の実運用上の位置はプレイヤーの裁量に委ねる）。
func has_comm_coverage(body_id: String) -> bool:
	var body: Dictionary = Bodies.find_body(body_id)
	if body.is_empty():
		return false
	if not Bodies.is_beyond_snow_line(body):
		return has_inner_relay()
	return _zone_has_relay(body_id)

## events.gd federation_01_relay_networkの達成判定にも使う（スノーライン以内のどこかに
## 中継施設が1つでもあればよい、という導入イベントなのでbody_idを問わず全体を見る）。
func has_inner_relay() -> bool:
	for body_id in Habitation.zones.keys():
		var body: Dictionary = Bodies.find_body(body_id)
		if body.is_empty() or Bodies.is_beyond_snow_line(body):
			continue
		if _zone_has_relay(body_id):
			return true
	return false

func _zone_has_relay(body_id: String) -> bool:
	if not Habitation.has_zone_data(body_id):
		return false
	for a in Habitation.get_zone(body_id).areas:
		if a.facility == "comm_relay":
			return true
	return false

## Habitation.monthly_tick()と同じ月次サイクルでorbit_map.gdから呼ぶ。連盟未発足なら
## 何もしない。居住中（population>0）かつスノーライン以遠かつ非カバーの天体が1つでも
## あれば信頼度を減らし、無ければ回復させる――「通信の届く連盟」を維持できているかを
## 一目で表す単一の指標にする。
func monthly_tick() -> void:
	if not formed:
		return
	var uncovered_count := 0
	for body_id in Habitation.zones.keys():
		var zone: Dictionary = Habitation.zones[body_id]
		if zone.population <= 0.0:
			continue
		var body: Dictionary = Bodies.find_body(body_id)
		if body.is_empty() or not Bodies.is_beyond_snow_line(body):
			continue
		if not has_comm_coverage(body_id):
			uncovered_count += 1
	if uncovered_count > 0:
		trust = clamp(trust - TRUST_PENALTY_PER_UNCOVERED * float(uncovered_count), TRUST_MIN, TRUST_MAX)
	else:
		trust = clamp(trust + TRUST_RECOVERY, TRUST_MIN, TRUST_MAX)
	trust_changed.emit(trust, formed)
