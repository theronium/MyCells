extends Node2D

## 移動中の調査船・輸送船をマップ上に表示する簡易マーカー。

func _draw() -> void:
	draw_circle(Vector2.ZERO, 3.5, Color(0.918, 0.906, 0.961, 0.95))
	draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 16, Color(0.890, 0.635, 0.302, 0.85), 1.5)
