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
var pulsing: bool = false  # イベントの目標がこのグリフの指す先にある間、金色のリングで呼吸させる

const PULSE_COLOR := Color(0.890, 0.635, 0.302)  # planet_dot.gdのevent_targetパルスと同じ金色

func _process(_delta: float) -> void:
	if pulsing:
		queue_redraw()  # パルスは時間経過だけで変化するため、pulsing中は毎フレーム再描画が要る

func _draw() -> void:
	if glyph == "" or font == null:
		return
	var center := size * 0.5
	if pulsing:
		# planet_dot.gd _draw()のevent_targetパルスと同じ式（呼吸するように広がる金色リング）。
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 0.6)
		var radius: float = glyph_size * 0.5 + 3.0 + pulse * 3.0
		draw_arc(center, radius, 0.0, TAU, 32, Color(PULSE_COLOR.r, PULSE_COLOR.g, PULSE_COLOR.b, 0.3 + 0.4 * pulse), 3.0)
	draw_string(font, center + Vector2(-glyph_size * 0.5, glyph_size * 0.55), glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, glyph_size, glyph_color)

func set_glyph(p_font: Font, p_glyph: String, p_color: Color, p_size: float) -> void:
	font = p_font
	glyph = p_glyph
	glyph_color = p_color
	glyph_size = p_size
	queue_redraw()

func set_pulsing(value: bool) -> void:
	if pulsing == value:
		return
	pulsing = value
	queue_redraw()
