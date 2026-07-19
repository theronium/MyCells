extends Node

## economy.md「EUは天体ごとのローカルプール」を簡略化し、恒星系全体の一括プールとして扱う実験版。
## 金属・レアメタルはEUとは独立した資源として管理する（design/economy.md「単一通貨制」への追記参照）。

signal eu_changed(total: float)
signal resources_changed(total_metal: float, total_rare_metal: float)

## チュートリアル3段階（調査300 + 派遣800×2＝1900EU）を最後まで滞りなく進められるよう、
## 少し余裕を持たせて2000に設定。
var total_eu: float = 2000.0
var total_metal: float = 0.0
var total_rare_metal: float = 0.0

## 「ニューゲーム」用。
func reset() -> void:
	total_eu = 2000.0
	total_metal = 0.0
	total_rare_metal = 0.0
	eu_changed.emit(total_eu)
	resources_changed.emit(total_metal, total_rare_metal)

func monthly_tick() -> void:
	total_eu += monthly_income()
	total_metal += monthly_metal_income()
	total_rare_metal += monthly_rare_metal_income()
	eu_changed.emit(total_eu)
	resources_changed.emit(total_metal, total_rare_metal)

func spend(amount: float) -> bool:
	if total_eu < amount:
		return false
	total_eu -= amount
	eu_changed.emit(total_eu)
	return true

func monthly_income() -> float:
	var sum: float = 0.0
	for body in Bodies.all_bodies():
		if body.eu != null:
			sum += float(body.eu)
	return sum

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
