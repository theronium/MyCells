extends Control

## 単一グリフをdraw_string()で直接描画する軽量アイコン。LabelのCENTER揃えは
## フォントの行高（アセント/ディセント）基準でテキストブロックを揃えるため、グリフごとに
## 送り幅・字面が違うMaterial Symbolsの1文字バッジだと中央からずれて見えることがあった
## （detail_panel.gdの衛星ビューリンクアイコンで実機発覚）。planet_dot.gdの土星アイコン
## （丸そのものを置き換える方）と同じ「サイズ比でオフセットを決め打ちする」方式に揃える。

var font: Font
var glyph: String = ""
var glyph_color: Color = Color.WHITE
var glyph_size: float = 16.0

func _draw() -> void:
	if glyph == "" or font == null:
		return
	var center := size * 0.5
	draw_string(font, center + Vector2(-glyph_size * 0.5, glyph_size * 0.55), glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, glyph_size, glyph_color)

func set_glyph(p_font: Font, p_glyph: String, p_color: Color, p_size: float) -> void:
	font = p_font
	glyph = p_glyph
	glyph_color = p_color
	glyph_size = p_size
	queue_redraw()
