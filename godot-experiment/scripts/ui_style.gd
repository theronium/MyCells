extends Node

## 「リンク文字」用の共通スタイル。詳細パネル・一覧内のアクション・メニューバーは
## 通常のButton(枠付きボタン)ではなく、下線付きテキストのLinkButtonで表現する。
## 速度切替(トグル)ボタンのみ、選択状態を示す枠が必要なため通常Buttonのまま。
##
## 注意：LinkButton.underline_mode をスクリプト側で直接代入すると型エラーになる
## Godotの罠があるため、ここでは代入しない（.tscn側でunderline_modeを指定するか、
## デフォルト値(ALWAYS)のまま使う）。

const LINK_COLOR := Color(0.290, 0.671, 0.620)       # myco teal
const LINK_HOVER_COLOR := Color(0.890, 0.635, 0.302) # spore gold（ホバー時）
const LINK_DISABLED_COLOR := Color(0.561, 0.545, 0.659)

static func make_link(text: String) -> LinkButton:
	var link := LinkButton.new()
	link.text = text
	style_link(link)
	return link

static func style_link(link: LinkButton) -> void:
	link.add_theme_color_override("font_color", LINK_COLOR)
	link.add_theme_color_override("font_hover_color", LINK_HOVER_COLOR)
	link.add_theme_color_override("font_disabled_color", LINK_DISABLED_COLOR)

## MenuButton（プルダウン付きボタン、HELPメニュー等）用。LinkButtonと違いBoolean型
## チェックが通らないため別関数にする。flat=trueで枠を消してテキスト主体の見た目にし、
## 色だけLinkButtonと揃える。
##
## Godotの罠その1：Button.flatは背景の描画だけを止め、get_minimum_size()が使う「normal」
## StyleBoxの余白（content_margin）自体はflat=trueでも効いたままになる。normal/hover/
## pressed/disabled/focusの全StyleBoxをStyleBoxEmpty（余白0）に上書きして最小サイズを
## LinkButton相当まで縮める。
##
## Godotの罠その2（本命）：HBoxContainer内でどちらもsize_flags_vertical=FILLのため
## 同じ行の高さ（40px）まで引き伸ばされるのは同じだが、`Button`（`MenuButton`の親）は
## テキストをその矩形の**中央**に描き、`LinkButton`は**上端**に描く──この描画位置の
## 既定差はStyleBox余白ともflat設定とも無関係で、上書きできるプロパティも無い
## （ユーザー指摘2026-08-12：「HELPのみがmiddle、他は全てtop」）。矩形の高さ自体を
## LinkButton同様に「行の高さいっぱいに引き伸ばさない」設定に変えることで、中央と
## 上端の差を実質ゼロにする（矩形が文字の自然な高さぴったりになれば、中央寄せでも
## 上寄せでも見た目は変わらない）。size_flags_verticalをSIZE_SHRINK_BEGIN（引き伸ばさず
## 自然な最小サイズのまま、行内では上詰めで配置）に変更。
static func style_menu_button(button: MenuButton) -> void:
	button.add_theme_color_override("font_color", LINK_COLOR)
	button.add_theme_color_override("font_hover_color", LINK_HOVER_COLOR)
	button.add_theme_color_override("font_disabled_color", LINK_DISABLED_COLOR)
	var empty_style := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, empty_style)
	button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

## 「イベントで触るメニューを光らせる」系の共通ヘルパー（main.gd _on_event_queue_changed()・
## detail_panel.gd _update_event_glow()・overlay_panel.gd _refresh_tech_graph_status()が
## 使う）。金色⇄白のTweenループをmodulateに適用する。create_tween()はインスタンスメソッド
## （Nodeのツリー在籍が要る）のためstaticにはできない──UiStyle自身がオートロードで
## 常にツリーに居るので、ここに生やして共有する。current_tweenが既に有効ならそのまま
## 使い回し、不要になったらkillしてmodulateを白へ戻す。
func apply_glow(node: Control, active: bool, current_tween: Tween) -> Tween:
	if active:
		if current_tween != null and current_tween.is_valid():
			return current_tween
		var tween := create_tween().set_loops()
		tween.tween_property(node, "modulate", Color(LINK_HOVER_COLOR.r, LINK_HOVER_COLOR.g, LINK_HOVER_COLOR.b, 1.0), 0.6)
		tween.tween_property(node, "modulate", Color(1, 1, 1, 1), 0.6)
		return tween
	if current_tween != null:
		current_tween.kill()
	node.modulate = Color(1, 1, 1, 1)
	return null
