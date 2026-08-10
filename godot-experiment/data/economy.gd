extends Node

## economy.md「EUは天体ごとのローカルプール」を簡略化し、恒星系全体の一括プールとして扱う実験版。
## 金属・レアメタルはEUとは独立した資源として管理する（design/economy.md「単一通貨制」への追記参照）。

signal eu_changed(total: float)
signal resources_changed(total_metal: float, total_rare_metal: float)

## チュートリアル3段階（調査300 + 派遣800×2＝1900EU）を最後まで滞りなく進められるよう、
## 少し余裕を持たせて2000……だったが、Habitation.total_upkeep()を実装した際、地球圏は
## 「エリアに施設が既に建った状態でのスタート」（_seed_initial_habitation()参照）のため
## ゲーム開始の瞬間から居住区×2・農場・発電所・治安機構・浄化施設の維持費（合計80EU/月、
## 以前のコメントは浄化施設追加前の65EU/月のまま更新し忘れていた）が発生するようになった。
## さらに実測すると、初期3株（地球圏の光合成・胞子・運動株）の月産EUはわずか7〜8EU
## （BASE_ENERGY_PER_POP=0.05×初期個体数20×各株のenergy_levelが小さいため）で、
## 地球圏の維持費だけで実質-72〜-81EU/月の恒常的な赤字になっていた。トロヤ群の移動日数
## （BASE_DAYS=10）からチュートリアル3段階の実所要時間は約1ヶ月だが、着手が少し遅れて
## 2ヶ月分の維持費が乗ると、代謝株の派遣（800EU）前に残高が800を割り込み、探索も派遣も
## できずに詰む実際の不具合があった。1900（直接コスト）+ 赤字2〜3ヶ月分（150〜240）+
## 余裕分を見込んで2600に増額。
var total_eu: float = 2600.0
## 金属も同じ理由でチュートリアル3段階分（調査船30 + 派遣10×2＝50金属）を最低限まかなえる
## 額……だったのを60→200に増額。60（＝50ちょうど+10）だと、地球トロヤ群は調査するたびに
## 新規発見する「群」のため、チュートリアルの指示通り1回だけでなくもう1回試しに調査船を
## 送ってみる（十分あり得るプレイ）だけで金属が尽き、以後の派遣がEconomy.spend_all()の
## 判定で毎回無言で失敗する（カウントダウンも始まらずEUも減らない）実際の不具合があった。
## まだどの天体も金属を産出していない開始直後に、数回程度の探索や試行錯誤をしても
## 詰まないだけの余裕を持たせる。
## レアメタルは開始直後の行動（調査・派遣）が要求しない（DISPATCH_RARE_COST=0等）ため0のまま
## ──events.gdのイベント報酬とColonies.monthly_tick()の実際の採取で賄わせる設計。
var total_metal: float = 200.0
var total_rare_metal: float = 0.0

## 「ニューゲーム」用。
func reset() -> void:
	total_eu = 2600.0
	total_metal = 200.0
	total_rare_metal = 0.0
	eu_changed.emit(total_eu)
	resources_changed.emit(total_metal, total_rare_metal)

func monthly_tick() -> void:
	total_eu += net_monthly_eu()
	total_metal += monthly_metal_income()
	total_rare_metal += monthly_rare_metal_income()
	eu_changed.emit(total_eu)
	resources_changed.emit(total_metal, total_rare_metal)

## 産出（monthly_income）から施設・ドーム・コスモシェルの維持費（Habitation.total_upkeep）を
## 差し引いた実質の月次EU増減。overlay_panel.gdの収支表示もこちらを使い、実際にtotal_euへ
## 反映される額と表示を一致させる。
func net_monthly_eu() -> float:
	return monthly_income() - Habitation.total_upkeep()

func spend(amount: float) -> bool:
	if total_eu < amount:
		return false
	total_eu -= amount
	eu_changed.emit(total_eu)
	return true

## 船・建造物のコストがEU単独からEU+金属+レアメタルの複合になったことに伴う追加口。
## 3資源とも足りているか先に確認してからまとめて引き落とす（spend()を先に呼んでEUだけ
## 引いた後に金属不足で失敗すると、EUだけ消えて建造されない事故になるため必ずこちらで
## 一括判定する）。
func can_afford(eu: float, metal: float = 0.0, rare_metal: float = 0.0) -> bool:
	return total_eu >= eu and total_metal >= metal and total_rare_metal >= rare_metal

func spend_all(eu: float, metal: float = 0.0, rare_metal: float = 0.0) -> bool:
	if not can_afford(eu, metal, rare_metal):
		return false
	total_eu -= eu
	total_metal -= metal
	total_rare_metal -= rare_metal
	eu_changed.emit(total_eu)
	resources_changed.emit(total_metal, total_rare_metal)
	return true

## events.gd「イベント報酬」用。spend_all()と対の入金側で、判定なしに常に成功する。
func grant(eu: float, metal: float = 0.0, rare_metal: float = 0.0) -> void:
	total_eu += eu
	total_metal += metal
	total_rare_metal += rare_metal
	eu_changed.emit(total_eu)
	resources_changed.emit(total_metal, total_rare_metal)

func monthly_income() -> float:
	var sum: float = 0.0
	for body in Bodies.all_bodies():
		if body.eu != null:
			sum += float(body.eu)
	return sum

## ユーザー指摘：収支一覧で天体からの恒常収入と採掘船の一時収入（Mining.gd、
## DEPLETION_MONTHSで枯渇する）が同じ欄に混ざっていて分かりにくい。加えて、
## Habitation.migration_blocked_reason()の月間収支チェックがこの一時収入込みの
## net_monthly_eu()を見ていたため、採掘の勢いだけで閾値を超えて移民し、採掘が
## 枯渇した後に再び赤字へ戻る恐れがあった（移民の閾値は「移民後も続く」収入で
## 判定すべき、という安全策の趣旨に合わせる）。Mining.status_for(body.id)が
## 空でない天体＝採掘が稼働中の天体を「一時収入」、それ以外を「恒常収入」とする。
func steady_monthly_income() -> float:
	var sum: float = 0.0
	for body in Bodies.all_bodies():
		if body.eu == null or not Mining.status_for(body.id).is_empty():
			continue
		sum += float(body.eu)
	return sum

func temporary_monthly_income() -> float:
	var sum: float = 0.0
	for body in Bodies.all_bodies():
		if body.eu == null or Mining.status_for(body.id).is_empty():
			continue
		sum += float(body.eu)
	return sum

## Habitation.migration_blocked_reason()用。一時収入（採掘）を除いた実質収支
## （steady_monthly_income()参照）。
func net_steady_monthly_eu() -> float:
	return steady_monthly_income() - Habitation.total_upkeep()

func monthly_metal_income() -> float:
	var sum: float = 0.0
	for body in Bodies.all_bodies():
		sum += float(body.get("metal", 0))
	return sum

func monthly_rare_metal_income() -> float:
	var sum: float = 0.0
	for body in Bodies.all_bodies():
		sum += float(body.get("rare_metal", 0))
	return sum
