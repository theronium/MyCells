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
