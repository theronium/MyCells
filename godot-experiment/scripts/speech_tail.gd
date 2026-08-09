extends Control

## 吹き出しの「誰が喋っているか」を示す三角ポインタ。StyleBoxFlatは矩形の角丸しか
## 表現できないため、話者側の辺に小さな三角形を自前描画して継ぎ足す
## （NaviBubble/StyleBoxFlat_navi_bubbleと同じ色を渡し、吹き出し本体と視覚的に
## 一体化させる。event_panel.gd側では特に参照しない、見た目専用のノード）。

@export var fill_color: Color = Color(0.110, 0.120, 0.220, 0.9)
@export var outline_color: Color = Color(0.890, 0.635, 0.302, 0.35)
## true＝右向き（右隣のキャラが話者。今回はナビ側）、false＝左向き。
@export var point_right: bool = true

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var points: PackedVector2Array
	if point_right:
		points = PackedVector2Array([Vector2(0, 0), Vector2(0, h), Vector2(w, h * 0.5)])
	else:
		points = PackedVector2Array([Vector2(w, 0), Vector2(w, h), Vector2(0, h * 0.5)])
	draw_colored_polygon(points, fill_color)
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, outline_color, 1.0, true)
