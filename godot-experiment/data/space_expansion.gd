extends Node

## design/galaxy.md「コズミックマイス空間展開」の最小実装。天体依存型・太陽依存型は
## 排他選択（一度決定したら変更不可、①スフィア投入と同じ「決定→以降不可」パターン）。
## 単一の恒星系のみを扱う前提（galaxy.md銀河進出以前）のため、天体ごと・恒星系ごとの
## 辞書ではなく単一のグローバル状態として持つ。
##
## design/galaxy.md「コスト構造：生成コスト／維持コスト」を実装する：
## - 生成コスト：generate_area()で面積を広げるたびに一括支出（天体依存型はさらに
##   金属・レアメタルも要る）
## - 維持コスト：monthly_tick()で生成済み面積に応じて毎月継続支出。払えない月は
##   「撤退すると環境が押し戻される」（design/ui.md「コスト構造」④天体表面
##   テラフォーミングと同型）を模して面積を減衰させる

signal deployment_started(new_kind: String)
signal area_changed(new_area: float)

## 初期案の仮値でバランス調整対象（他ブランチのcost定数と同じ扱い）。
const GENERATE_COST_EU_PER_UNIT := 5000.0
## 天体依存型のみ追加でかかる（design/galaxy.md「生成コスト：天体依存型はさらに
## 金属・レアメタルも」）。太陽依存型はEUのみ。
const GENERATE_COST_METAL_PER_UNIT := 200.0
const GENERATE_COST_RARE_PER_UNIT := 40.0
const MAINTAIN_COST_EU_PER_UNIT := 300.0
## 維持費を払えなかった月の面積減少率。design/ui.mdの「押し戻される」を単純な
## 固定割合の減衰として実装する（テラフォーミング側にもまだ具体的な実装が無いため
## 新規に定める、他の月次ペナルティ定数と同じ「仮値」の扱い）。
const AREA_DECAY_RATIO_ON_UNPAID := 0.1

var kind: String = ""  # "" | "body" | "free"
var host_body_id: String = ""  # kind=="body"の時のみ意味を持つ
var generated_area: float = 0.0  # 生成済み面積（0〜Research.space_expansion_area_cap()）

func reset() -> void:
	kind = ""
	host_body_id = ""
	generated_area = 0.0

func is_deployed() -> bool:
	return kind != ""

## design/galaxy.md「解禁条件」：天体依存型は研究済み＋④フェーズ運用実績のある天体が
## 1つ以上（Colonies.coloniesに1件でもあれば、その天体は定着・運用中とみなす）。
func can_start_body_type() -> bool:
	return Research.space_expansion_body_unlocked() and not Colonies.colonies.is_empty()

## 太陽依存型は天体の運用実績を問わない（design/galaxy.md「解禁条件」）。
func can_start_free_type() -> bool:
	return Research.space_expansion_free_unlocked()

## 型の選択（一度きり）。天体依存型はhost_body_idに定着済みの天体を指定する。
func start_deployment(new_kind: String, body_id: String = "") -> bool:
	if kind != "":
		return false
	match new_kind:
		"body":
			if not can_start_body_type() or not Colonies.colonies.has(body_id):
				return false
			kind = "body"
			host_body_id = body_id
		"free":
			if not can_start_free_type():
				return false
			kind = "free"
		_:
			return false
	deployment_started.emit(kind)
	return true

func area_cap() -> float:
	return Research.space_expansion_area_cap()

## amount分だけ面積を広げるのに必要な生成コスト。太陽依存型はEUのみ、天体依存型は
## 金属・レアメタルも要る（GENERATE_COST_*定数コメント参照）。
func generate_cost_for(amount: float) -> Dictionary:
	var eu: float = amount * GENERATE_COST_EU_PER_UNIT
	var metal: float = amount * GENERATE_COST_METAL_PER_UNIT if kind == "body" else 0.0
	var rare_metal: float = amount * GENERATE_COST_RARE_PER_UNIT if kind == "body" else 0.0
	return {"eu": eu, "metal": metal, "rare_metal": rare_metal}

## 面積を広げる操作（単発の生成コスト）。研究で解除された上限（area_cap）を超えては
## 広げられない——研究は「広げてよい範囲」を決めるだけで、実際に広げるかはこちらで
## プレイヤーが選ぶ（design/galaxy.md「コスト構造」）。
func generate_area(amount: float) -> bool:
	if kind == "" or amount <= 0.0:
		return false
	if generated_area + amount > area_cap():
		return false
	var cost: Dictionary = generate_cost_for(amount)
	if not Economy.spend_all(cost.eu, cost.metal, cost.rare_metal):
		return false
	generated_area += amount
	area_changed.emit(generated_area)
	return true

func maintenance_cost() -> float:
	return generated_area * MAINTAIN_COST_EU_PER_UNIT

## Colonies.monthly_tick()以降・Economy.monthly_tick()より前でも後でも良い
## （Economy.spend()はtotal_euを直接操作するため、Transmutation.monthly_tick()と違い
## body.eu集計の順序に依存しない）。orbit_map.gdの月次tick列に追加する。
func monthly_tick() -> void:
	if kind == "" or generated_area <= 0.0:
		return
	if Economy.spend(maintenance_cost()):
		return
	generated_area = max(0.0, generated_area * (1.0 - AREA_DECAY_RATIO_ON_UNPAID))
	area_changed.emit(generated_area)

func get_save_state() -> Dictionary:
	return {"kind": kind, "host_body_id": host_body_id, "generated_area": generated_area}

func load_save_state(data: Dictionary) -> void:
	kind = data.get("kind", "")
	host_body_id = data.get("host_body_id", "")
	generated_area = float(data.get("generated_area", 0.0))
