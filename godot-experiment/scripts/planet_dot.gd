extends Node2D

## 天体1つ分の見た目（点）を描く。ラベルは別レイヤー（labels_layer.gd）が担当する。
## design/ui.md「2.5 天体ノードのアイコン・スタイル体系」の3レイヤー
## （居住状況・用途バッジ・赤字バッジ）+ 未調査アイコンをGodot側に移植したもの。
## 用途・未調査バッジはOS内蔵の絵文字フォント(SystemFont)で描画する。

var dot_color: Color = Color.WHITE
var dot_radius: float = 7.0
var dashed: bool = false
var selected: bool = false
var purpose: String = ""       # 改/採/ガ/中/住/音 の一文字（Bodies.PURPOSE_EMOJIで絵文字に変換して描画）
var has_deficit: bool = false  # EU収支マイナス（居住状況・用途とは独立した第3レイヤー）
var has_moons: bool = false    # 衛星あり
var unexplored: bool = false   # 未調査（❓を表示。居住状況の淡色とあわせて使う）
var surveyed: bool = false     # 調査済・未定着（🔍を表示。未調査❓/用途バッジが無い場合のみ）
var event_target: bool = false # events.gd 進行中イベントのtarget_id対応（パルスするリングで目立たせる）
var dot_icon: String = ""      # 空以外なら丸そのものをこのグリフに置き換える（呼び出し側が用途ごとに選ぶ）

const WARN := Color(0.867, 0.416, 0.271)
const MYCO := Color(0.290, 0.671, 0.620)
const VOID_2 := Color(0.090, 0.102, 0.200)

## Material Symbols "Filled"のサブセット（icons/README.md参照）。fonts/material_symbols_ui.ttf
## には元々detail_panel.gdの施設バッジ用グリフだけが入っていたが、丸置き換えアイコン追加時に
## 汎用UIアイコンフォントとして命名し直した。どのグリフを使うか（土星のplanet、通常惑星の
## globe、衛星のmoon等）はorbit_map.gd側が`dot_icon`にセットして決める――このスクリプトは
## 「非空ならグリフで丸を置き換える」という描画ルールだけを持つ。
const UI_ICON_FONT := preload("res://fonts/material_symbols_ui.ttf")

static var _emoji_font: SystemFont

static func get_emoji_font() -> SystemFont:
	if _emoji_font == null:
		_emoji_font = SystemFont.new()
		_emoji_font.font_names = PackedStringArray(["Segoe UI Emoji", "Noto Color Emoji", "Apple Color Emoji"])
	return _emoji_font

func _draw() -> void:
	var r := dot_radius * (1.3 if selected else 1.0)
	if dashed:
		# 破線風の輪郭のみ（投機的定着中の表現）。dot_icon指定中でもdashed中は従来通り輪郭表示を優先する。
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, dot_color, 2.0)
	elif dot_icon != "":
		# 丸そのものをグリフに置き換える。dot_colorで塗ることで定着状況の色分け機能は維持する。
		var icon_size := r * 2.4
		draw_string(UI_ICON_FONT, Vector2(-icon_size * 0.5, icon_size * 0.4), dot_icon, HORIZONTAL_ALIGNMENT_CENTER, -1, icon_size, dot_color)
	else:
		draw_circle(Vector2.ZERO, r, dot_color)
	if selected:
		draw_arc(Vector2.ZERO, r + 4.0, 0.0, TAU, 32, Color(0.890, 0.635, 0.302), 2.0)
	if event_target:
		# 呼吸するように広がる金色リングで、現在の目標天体を選ぶ前から目立たせる
		# （orbit_map.gd _process()がこのノードを毎フレームqueue_redraw()して駆動する）
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 0.6)
		draw_arc(Vector2.ZERO, r + 7.0 + pulse * 3.0, 0.0, TAU, 32, Color(0.890, 0.635, 0.302, 0.3 + 0.4 * pulse), 4.0)

	var font: SystemFont = get_emoji_font()

	if unexplored:
		draw_string(font, Vector2(-7, 5), Bodies.UNEXPLORED_EMOJI, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
	elif purpose != "":
		var emoji: String = Bodies.PURPOSE_EMOJI.get(purpose, purpose)
		var badge_center := Vector2(-r - 5, -r - 5)
		draw_rect(Rect2(badge_center - Vector2(7, 7), Vector2(14, 14)), VOID_2, true)
		draw_string(font, badge_center + Vector2(-6, 5), emoji, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
	elif surveyed:
		# ❓と同じ位置に🔍を出す。「未調査→調査中(破線)→調査済(🔍)→定着済(用途バッジ)」の段階を表す
		draw_string(font, Vector2(-7, 5), Bodies.SURVEYED_EMOJI, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)

	if has_moons:
		var moon_center := Vector2(r + 3, -r - 3)
		draw_arc(moon_center, 3.0, 0.0, TAU, 12, MYCO, 1.5)

	if has_deficit:
		var deficit_center := Vector2(-r - 3, r + 3)
		draw_circle(deficit_center, 4.0, WARN)

func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()

func set_event_target(value: bool) -> void:
	if event_target == value:
		return
	event_target = value
	queue_redraw()

func set_badges(p_purpose: String, p_deficit: bool, p_has_moons: bool, p_unexplored: bool, p_surveyed: bool = false, p_dot_icon: String = "") -> void:
	purpose = p_purpose
	has_deficit = p_deficit
	has_moons = p_has_moons
	unexplored = p_unexplored
	surveyed = p_surveyed
	dot_icon = p_dot_icon
	queue_redraw()
