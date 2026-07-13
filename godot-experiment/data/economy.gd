extends Node

## economy.md「EUは天体ごとのローカルプール」を簡略化し、恒星系全体の一括プールとして扱う実験版。

signal eu_changed(total: float)

var total_eu: float = 1200.0

func monthly_tick() -> void:
	var sum: float = 0.0
	for body in Bodies.BODIES:
		if body.eu != null:
			sum += float(body.eu)
	total_eu += sum
	eu_changed.emit(total_eu)

func spend(amount: float) -> bool:
	if total_eu < amount:
		return false
	total_eu -= amount
	eu_changed.emit(total_eu)
	return true

func monthly_income() -> float:
	var sum: float = 0.0
	for body in Bodies.BODIES:
		if body.eu != null:
			sum += float(body.eu)
	return sum
