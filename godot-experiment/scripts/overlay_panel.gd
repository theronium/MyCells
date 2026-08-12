extends PanelContainer

## メニューバーから開く汎用オーバーレイ。技術ツリー/菌種/調査/収支/菌種選択(派遣時)を
## 同じ枠組みで表示する。design/ui.md の想定する4メニュー相当（技術ツリーは未実装スタブ）。

signal species_picked(keys: Array, labels: Array)
signal resource_picked(keys: Array)
signal save_requested(display_name: String)
signal overwrite_requested(filename: String)
signal load_requested(filename: String)
signal delete_save_requested(filename: String)
signal new_game_requested()
signal event_reopen_requested(event_id: String)

@onready var header_title: Label = $Margin/VBox/Header/HeaderTitle
@onready var close_button: Button = $Margin/VBox/Header/CloseButton
@onready var scroll_container: ScrollContainer = $Margin/VBox/ScrollContainer
@onready var content: VBoxContainer = $Margin/VBox/ScrollContainer/Content
@onready var tech_scroll: ScrollContainer = $Margin/VBox/TechScroll
@onready var tech_canvas: Control = $Margin/VBox/TechScroll/TechCanvas
@onready var tech_detail_popup: PopupPanel = $TechDetailPopup
@onready var tech_detail_title: Label = $TechDetailPopup/Margin/VBox/Header/Title
@onready var tech_detail_close: Button = $TechDetailPopup/Margin/VBox/Header/CloseButton
@onready var tech_detail_scroll: ScrollContainer = $TechDetailPopup/Margin/VBox/ScrollContent
@onready var tech_detail_scroll_vbox: VBoxContainer = $TechDetailPopup/Margin/VBox/ScrollContent/ScrollVBox
@onready var tech_detail_image: TextureRect = $TechDetailPopup/Margin/VBox/ScrollContent/ScrollVBox/Image
@onready var tech_detail_desc: Label = $TechDetailPopup/Margin/VBox/ScrollContent/ScrollVBox/Desc
@onready var tech_detail_status: Label = $TechDetailPopup/Margin/VBox/ScrollContent/ScrollVBox/Status
@onready var tech_detail_action_slot: VBoxContainer = $TechDetailPopup/Margin/VBox/ScrollContent/ScrollVBox/ActionSlot

func _ready() -> void:
	close_button.pressed.connect(func():
		visible = false
		tech_detail_popup.hide()
	)
	tech_detail_close.pressed.connect(tech_detail_popup.hide)
	## 技術ツリーはGraphEdit/GraphNodeではなく素のControl（tech_canvas）に固定レイアウトで
	## カードを並べ、前提技術との接続線は_draw()で自前描画する（GraphEdit採用時に、ノードの
	## 縦伸び・矩形選択とパン操作の競合という2つの不具合が出たため撤去した。design/research.md
	## 参照）。ズーム・矩形選択は元々不要だったが、枠外ドラッグでの表示移動（パン）自体は
	## 必要な操作だったため、_on_tech_canvas_gui_input()で素のControl相手に自前実装する
	## （GraphEditと違って競合する内部処理が無いので、今度は確実に効く）。
	tech_canvas.draw.connect(_draw_tech_connections)
	tech_canvas.gui_input.connect(_on_tech_canvas_gui_input)
	## 技術の説明文の長さはノードごとにまちまちなため、ポップアップの高さを固定値にすると
	## 長い説明で縦にはみ出す（逆に短い説明では無駄に余白が残る）。wrap_controlsで内容量に
	## 合わせて都度サイズを合わせ直す。
	tech_detail_popup.wrap_controls = true
	tech_detail_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tech_detail_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	## 「技術ツリーの残り日数が閉じ直さないと変わらない」という指摘への対応。
	## tech_developed（実際にレベルが上がった瞬間）だけでは開発中の「残りN日」表示が
	## 日々減っていく様子を反映できないため、日次のday_ticked側でも開いている間だけ
	## 更新する（閉じている間は_tech_canvas_has_cards()すら初回まで存在しないため、
	## 無駄な処理を避けられる）。
	Research.day_ticked.connect(func():
		if visible and tech_scroll.visible and _tech_canvas_has_cards():
			_refresh_tech_graph_status()
	)
	visible = false

## テキスト一覧表示（技術ツリー以外の全画面）に戻す共通リセット。技術ツリーだけは
## show_tech_tree()内でtech_scrollに切り替え直す。
func _clear_content() -> void:
	scroll_container.visible = true
	tech_scroll.visible = false
	tech_detail_popup.hide()
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

func _add_label(text: String, wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
	content.add_child(label)
	return label

## ユーザー指摘：天体からの恒常収入（コロニー産出）と採掘船の一時収入（Mining.gd、
## DEPLETION_MONTHSで枯渇する）が同じ欄に混ざっていて分かりにくい。欄を分け、
## Economy.steady_monthly_income()/temporary_monthly_income()（Mining.status_for()の
## 有無で判定）でどちらの天体かを振り分ける。移民の閾値判定（habitation.gd
## MIGRATION_MIN_NET_INCOME）も一時収入を除いた方で見るよう変更済み。
func show_economy() -> void:
	header_title.text = "収支一覧"
	_clear_content()
	var production: float = Economy.monthly_income()
	var upkeep: float = Habitation.total_upkeep()
	var net: float = Economy.net_monthly_eu()
	_add_label("⚡ 総EU：%d" % int(Economy.total_eu))
	_add_label("月次収支：%s%d/月（産出%d − 維持費%d）" % [
		"+" if net >= 0 else "", int(net), int(production), int(upkeep)
	])
	_add_label("⛏️ 金属：%d（%s%d/月）" % [
		int(Economy.total_metal), "+" if Economy.monthly_metal_income() >= 0 else "", int(Economy.monthly_metal_income())
	])
	_add_label("💎 レアメタル：%d（%s%d/月）" % [
		int(Economy.total_rare_metal), "+" if Economy.monthly_rare_metal_income() >= 0 else "", int(Economy.monthly_rare_metal_income())
	])
	content.add_child(HSeparator.new())

	_add_label("恒常収入（%+d/月・移民の月間収支判定はこちら）" % int(Economy.steady_monthly_income()), true)
	var shown_steady := false
	for body in Bodies.all_bodies():
		if not Mining.status_for(body.id).is_empty():
			continue
		var eu = body.get("eu")
		var metal: float = float(body.get("metal", 0))
		var rare_metal: float = float(body.get("rare_metal", 0))
		if eu == null and metal == 0.0 and rare_metal == 0.0:
			continue
		shown_steady = true
		_add_label("%s：%s" % [body.name, _resource_line(eu, metal, rare_metal)])
	if not shown_steady:
		_add_label("まだありません。")

	var temp_bodies: Array = []
	for body in Bodies.all_bodies():
		if not Mining.status_for(body.id).is_empty():
			temp_bodies.append(body)
	if not temp_bodies.is_empty():
		content.add_child(HSeparator.new())
		_add_label("一時収入（%+d/月・採掘船。埋蔵量が尽きると自動的に終了します）" % int(Economy.temporary_monthly_income()), true)
		for body in temp_bodies:
			_add_label("%s：%s" % [body.name, _resource_line(body.get("eu"), float(body.get("metal", 0)), float(body.get("rare_metal", 0)))])

	content.add_child(HSeparator.new())
	if upkeep > 0.0:
		_add_label("施設・ドーム・コスモシェルの維持費（-%d/月・天体別）" % int(upkeep), true)
		for entry in Habitation.upkeep_by_body():
			_add_label("%s：-%d/月" % [entry.body_name, int(entry.upkeep)])
	visible = true

## detail_panel.gd _cost_text()と同じ表記規則（EUは常時表示、金属・レアは0なら省略）。
## bodyのeu/metal/rare_metalをまとめて1行の「⚡...・⛏️...・💎...」表記にする。
func _resource_line(eu, metal: float, rare_metal: float) -> String:
	var eu_text := "⚡—"
	if eu != null:
		eu_text = "⚡%s%d/月" % ["+" if float(eu) >= 0 else "", int(eu)]
	var parts: Array = [eu_text]
	if metal != 0.0:
		parts.append("⛏️%s%d" % ["+" if metal >= 0 else "", int(metal)])
	if rare_metal != 0.0:
		parts.append("💎%s%d" % ["+" if rare_metal >= 0 else "", int(rare_metal)])
	return "・".join(PackedStringArray(parts))

## 軸キー→短縮表記。detail_panel.gdのBodies.axis_label()は天体側のatmosphere_type等
## 込みの表示用ラベルで、株の生の耐性値（天体を問わない数値）を並べるここには合わない
## ため、ここだけの簡易対訳を持つ。
const _AXIS_SHORT_LABEL := {
	"temp": "温度", "pressure": "気圧", "gravity": "重力", "radiation": "放射線", "acid": "酸性",
}

func _resistance_line(resistance: Dictionary) -> String:
	var parts: Array = []
	for axis in ["temp", "pressure", "gravity", "radiation", "acid"]:
		parts.append("%s%d" % [_AXIS_SHORT_LABEL[axis], int(resistance.get(axis, 0))])
	return "・".join(PackedStringArray(parts))

func show_species() -> void:
	header_title.text = "菌種一覧"
	_clear_content()
	_add_label(
		"耐性値は天体の影響値（0〜100、詳細パネルの環境ゲージと同じ尺度）に対する数値です。" +
		"影響値を上回るほど、その軸の適合率が高くなります。エネルギー・増殖・金属・レアは" +
		"産出量に効く係数（1=低・3=高）です。適合率20%未満が続くと個体数が減っていきます" +
		"（菌強化での耐性底上げ・複数株をまとめて送る・適応の発現を待つ、のいずれかで回復します）。",
		true
	)
	content.add_child(HSeparator.new())
	_add_label("基本株", true)
	for strain in Strains.BASE_STRAINS:
		_add_label("%s -- %s" % [strain.label, strain.desc], true)
		_add_label("耐性 %s ／ エネルギー%d・増殖%d・金属%d・レア%d" % [
			_resistance_line(strain.resistance),
			strain.energy_level, strain.growth_level, strain.metal_level, strain.rare_metal_level,
		])
	content.add_child(HSeparator.new())
	_add_label("進化種（発現には条件達成が必要）", true)
	for key in Evolved.EVOLVED_SPECIES:
		var spec: Dictionary = Evolved.EVOLVED_SPECIES[key]
		_add_label("%s -- %s" % [spec.label, spec.desc], true)
		_add_label("耐性 %s ／ エネルギー%d・増殖%d・金属%d・レア%d" % [
			_resistance_line(spec.resistance),
			spec.energy_level, spec.growth_level, spec.metal_level, spec.rare_metal_level,
		])
	visible = true

func show_survey() -> void:
	header_title.text = "調査・派遣ミッション"
	_clear_content()
	if Missions.active.is_empty():
		_add_label("現在、進行中のミッションはありません。")
	for m in Missions.active:
		var kind_label: String = "調査船" if m.kind == "survey" else "菌の輸送（%s）" % "・".join(m.get("species_labels", []))
		_add_label("%s -> %s：残り%d日" % [kind_label, m.target_name, m.days_left])
	visible = true

## 進行中のイベントだけを一覧表示する。完了済み・未開始（先の分岐・隠しイベント）は
## 表示しない──未開始まで表示すると、requires_titleの一覧を辿るだけで先々のイベント
## タイトルが全部見えてしまい、隠しイベント（events.md「発見・接触系」等の低確率イベント
## 含む）まで事前に割れてしまうため。タイトルをクリックするとevent_panel.gdの
## ウィンドウでもう一度読み返せる（event_reopen_requested経由、main.gdがevent_panel.
## show_event()へ橋渡しする）。
##
## 先頭に「⚠ 対応が必要」セクションを追加：暴動はEvents.CHAINと無関係な別経路
## （Habitation.riot_started）のため、上記のCHAIN一覧には出てこない。発生の瞬間しか
## ポップアップ通知が出ず、閉じると一覧のどこにも残らないという指摘への対応。
## Habitation.active_riots()から都度組み直す（対応が終わりriot_activeが解除されれば
## 自然に消える、CHAIN側と同じ「今開いた時点の状態」を見るスナップショット表示）。
func show_events() -> void:
	header_title.text = "イベント一覧"
	_clear_content()
	var riots: Array = Habitation.active_riots()
	if not riots.is_empty():
		_add_label("⚠ 対応が必要")
		for riot in riots:
			var body_name: String = Bodies.find_body(riot.body_id).get("name", riot.body_id)
			_add_label(String(Habitation.RIOT_REASON_TEXT.get(riot.reason, "")) % body_name, true)
			_add_label(String(Habitation.RIOT_GUIDANCE_TEXT.get(riot.reason, "")), true)
		content.add_child(HSeparator.new())
	var shown := 0
	for entry in Events.chain_status():
		if entry.state != "進行中":
			continue
		shown += 1
		var title_btn := UiStyle.make_link(entry.title)
		title_btn.pressed.connect(func(): event_reopen_requested.emit(entry.id))
		content.add_child(title_btn)
		_add_label(entry.body, true)
		var reward_text: String = Events.format_reward(entry.get("reward", {}))
		if reward_text != "":
			_add_label("開始時に付与：%s" % reward_text)
	if shown == 0 and riots.is_empty():
		_add_label("現在、進行中のイベントはありません。")
	visible = true

## 履歴年表（HistoryLog）。イベント達成・暴動発生を発生日の古い順（＝実際に起きた順）に
## 一覧表示する。「イベント一覧」（show_events()、CHAIN内の現在の状態を見る）とは違い、
## こちらは既に起きたことの記録なので完了/未完了のフィルタは無く単純に全件出す。
func show_history() -> void:
	header_title.text = "履歴年表"
	_clear_content()
	if HistoryLog.entries.is_empty():
		_add_label("まだ記録がありません。")
	for entry in HistoryLog.entries:
		var prefix: String = {"riot": "⚠", "terraform": "🌍"}.get(entry.category, "🏆")
		_add_label("%d年%d月%d日 %s %s" % [entry.year, entry.month, entry.day, prefix, entry.text], true)
	visible = true

## TODO.md「セーブ＆ロード機能（複数スロット）」。固定スロットではなく、任意個数の
## 名前付きセーブとしてSaveSystemに委ねる（このパネルは名前入力・一覧・ボタンだけ持ち、
## 実際のファイル操作はsave_requested等のシグナル経由でmain.gdに任せる）。
func show_save() -> void:
	header_title.text = "セーブ"
	_clear_content()

	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "セーブ名"
	name_edit.text = "セーブ %s" % Time.get_datetime_string_from_system().replace("T", " ")
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(name_edit)

	var confirm := Button.new()
	confirm.text = "この名前で保存"
	confirm.pressed.connect(func():
		save_requested.emit(name_edit.text)
		visible = false
	)
	content.add_child(confirm)

	content.add_child(HSeparator.new())
	_render_save_list(false)
	visible = true

func show_load() -> void:
	header_title.text = "ロード"
	_clear_content()

	var new_game_btn := UiStyle.make_link("ニューゲーム（最初からやり直す・現在の進行状況は失われます）")
	new_game_btn.pressed.connect(func():
		new_game_requested.emit()
		visible = false
	)
	content.add_child(new_game_btn)
	content.add_child(HSeparator.new())

	_render_save_list(true)
	visible = true

func _render_save_list(with_load_button: bool) -> void:
	var saves: Array = SaveSystem.list_saves()
	if saves.is_empty():
		_add_label("セーブデータがありません。")
		return
	for entry in saves:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var label := Label.new()
		label.text = "%s（%s・経過%d日）" % [entry.display_name, entry.saved_at, entry.elapsed_days]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		row.add_child(label)

		if with_load_button:
			var load_btn := UiStyle.make_link("ロード")
			var filename: String = entry.filename
			load_btn.pressed.connect(func():
				load_requested.emit(filename)
				visible = false
			)
			row.add_child(load_btn)
		else:
			var overwrite_btn := UiStyle.make_link("上書き")
			var overwrite_filename: String = entry.filename
			overwrite_btn.pressed.connect(func():
				overwrite_requested.emit(overwrite_filename)
				visible = false
			)
			row.add_child(overwrite_btn)

		var delete_btn := UiStyle.make_link("削除")
		var del_filename: String = entry.filename
		delete_btn.pressed.connect(func():
			delete_save_requested.emit(del_filename)
			if with_load_button:
				show_load()
			else:
				show_save()
		)
		row.add_child(delete_btn)

		content.add_child(row)

## design/research.md「ブランチ構成」を素のControl（tech_canvas）に固定レイアウトで
## 可視化する。ブランチごとに色分けした背景(Panel)を並べ、各技術をカード(PanelContainer)
## として配置し、requiresを_draw_tech_connections()の自前描画で結ぶ。研究蓄積システムは
## 未実装で、まずはEUを直接消費して開発する単純な形のまま（Research.gd参照）。カード
## クリック時の詳細・開発ボタンは_show_tech_detail()のポップアップに集約する。
##
## GraphEdit/GraphNodeを使わないのは、実プレイで2つの不具合が出たため：
## (1) ステータス文言の変化だけでGraphNodeが縦に伸びて下の行のノードに重なる、
## (2) 空白部分の左ドラッグ＝矩形選択（パンの自作ハイジャックと競合し、GraphEdit内部で
##     gui_inputシグナル発火より前にbox_selectingが立ってしまうため確実に防げない）。
## ズーム・ドラッグ移動・矩形選択は元々どれも不要な機能だったので、素のControlに固定
## 座標でカードを置き、スクロールはScrollContainer標準のものに任せる方が単純かつ頑丈。
func show_tech_tree() -> void:
	header_title.text = "技術ツリー"
	_clear_content()
	scroll_container.visible = false
	tech_scroll.visible = true
	## TECH/BRANCHESは実行中に変化しない定数のため、構造（背景・カード配置・接続線）は
	## 初回だけ組み立てれば十分。レベル・開発状況などの表示内容だけは毎回最新化する
	## 必要があるため、既存カードがあれば中身の更新に留める。
	if _tech_canvas_has_cards():
		_refresh_tech_graph_status()
	else:
		_build_tech_graph()
	visible = true

func _tech_canvas_has_cards() -> bool:
	return tech_canvas.get_child_count() > 0

## tech_id -> Tween。「技術ツリーイベントで対象ツリーを光らせる」という要望への対応
## （detail_panel.gd _update_event_glow()・UiStyle.apply_glow()と同じ方式）。
var _tech_glow_tweens: Dictionary = {}

## _build_tech_graph()を経ずに、既存カードのレベル表示・色だけを最新化する（構造＝
## 背景・カード配置・接続線はTECH/BRANCHESが不変な限り変わらないため作り直す必要が
## 無い。show_tech_tree()のコメント・_build_tech_graph()のコメント参照）。
func _refresh_tech_graph_status() -> void:
	var hints: Array = Events.reachable_hint_tech()
	for child in tech_canvas.get_children():
		if not (child is PanelContainer):
			continue
		var tech_id: String = child.name
		if not Research.TECH.has(tech_id):
			continue
		var lv: int = Research.level_of(tech_id)
		var max_lv: int = Research.max_level(tech_id)
		var status_label: Label = child.get_node("VBox/Status")
		status_label.text = _tech_status_text(tech_id, lv, max_lv)
		child.custom_minimum_size = TECH_NODE_SIZE
		child.size = TECH_NODE_SIZE
		if max_lv > 0 and lv >= max_lv:
			child.self_modulate = Color(0.290, 0.671, 0.620, 1.0)
		elif not Research.is_unlocked(tech_id):
			child.self_modulate = Color(1, 1, 1, 0.5)
		else:
			child.self_modulate = Color(1, 1, 1, 1)

		## イベント側がhint_techでまだ必要としている技術を金色で光らせる。modulateは
		## self_modulateとは独立に乗算されるため、上のステータス配色（緑/半透明/白）とは
		## 競合しない。ロック中（前提未達成）のノードは光らせない──まだ押せないのに
		## 押せそうに見えてしまうため（geodesic_domeが重力順応技術待ちの間、等）。
		var is_hinted := false
		for hint in hints:
			if hint.tech_id == tech_id and lv < int(hint.min_level):
				is_hinted = true
				break
		var glow_active: bool = is_hinted and Research.is_unlocked(tech_id)
		_tech_glow_tweens[tech_id] = UiStyle.apply_glow(child, glow_active, _tech_glow_tweens.get(tech_id))

## カード1件の固定サイズ。「開発中…残りN日」等ステータス文言の変化だけでカードが
## 縦に伸びて下の行のカードに重なってしまわないよう、_refresh_tech_graph_status()側でも
## 毎回このサイズに明示的に戻す（PanelContainerはContainerのため、内容によって最小
## サイズが変動するとサイズが意図せず追従してしまうことがある）。
const TECH_NODE_SIZE := Vector2(220, 90)

## 前提技術との接続線を結ぶ際、カード左端からどれだけ左（フレーム側）に迂回させるか。
## side_marginの範囲内（フレーム左端とカード左端の間の余白）に収める。
const TECH_CONNECTION_ELBOW := 12.0

## requires解決用にカードの矩形（canvasローカル座標）を憶えておく。tech_id -> Rect2。
var _tech_card_rect: Dictionary = {}

## ブランチ(Research.BRANCHES)ごとに色分けした背景(Panel)を1つ作り、そのブランチに
## 属する技術を縦に並べる。ブランチ間は横方向にずらして配置する簡易レイアウト（自動
## 整列はしない）。TECH/BRANCHESが不変な間は初回の1回しか呼ばない想定（show_tech_tree()
## 参照）。
func _build_tech_graph() -> void:
	for child in tech_canvas.get_children():
		tech_canvas.remove_child(child)
		child.free()
	_tech_card_rect.clear()

	## col_width/row_heightはカード(TECH_NODE_SIZE 220x90)＋side_margin(24)を左右・上下に
	## 均等に取れるサイズにしてある（268=220+24*2, 114=90+24*2相当）。以前はどちらもカードの
	## サイズに余白を意識せず決め打ちしていたため、右端・下端の余白が左端(side_margin)・
	## 上端(top_margin、ブランチ見出し用の別枠)より狭く見える不具合があった。
	var col_width := 268.0
	var row_height := 114.0
	var top_margin := 48.0
	var side_margin := 24.0
	var col_x := 0.0
	var max_rows := 0

	for branch_id in Research.BRANCHES:
		var techs_in_branch: Array = []
		for tech_id in Research.TECH:
			if Research.TECH[tech_id].get("branch", "") == branch_id:
				techs_in_branch.append(tech_id)
		if techs_in_branch.is_empty():
			continue
		max_rows = max(max_rows, techs_in_branch.size())

		var branch: Dictionary = Research.BRANCHES[branch_id]
		var frame := Panel.new()
		var frame_style := StyleBoxFlat.new()
		frame_style.bg_color = branch.color
		frame_style.corner_radius_top_left = 8
		frame_style.corner_radius_top_right = 8
		frame_style.corner_radius_bottom_left = 8
		frame_style.corner_radius_bottom_right = 8
		frame.add_theme_stylebox_override("panel", frame_style)
		frame.position = Vector2(col_x, 0)
		frame.size = Vector2(col_width, top_margin + techs_in_branch.size() * row_height)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 背景装飾。カードのクリックを妨げない
		tech_canvas.add_child(frame)

		var frame_title := Label.new()
		frame_title.text = branch.label
		frame_title.position = Vector2(12, 8)
		frame_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(frame_title)

		for i in range(techs_in_branch.size()):
			var tech_id: String = techs_in_branch[i]
			var card := _make_tech_card(tech_id)
			card.position = Vector2(col_x + side_margin, top_margin + i * row_height)
			tech_canvas.add_child(card)
			_tech_card_rect[tech_id] = Rect2(card.position, TECH_NODE_SIZE)

		col_x += col_width + 60.0

	## フレームの右端・下端ちょうどでcanvasを終わらせると、スクロールバー自体が
	## その位置に重なってしまい、side_margin分の余白（フレーム内の右端・下端）が
	## 実質潰れて見えなくなる（左端・上端はスクロールバーが無い側なので余白がそのまま
	## 見える）。canvas自体をtop_margin分だけ余分に確保し、スクロールし切っても
	## フレームの外側に上端と同等の空白が残るようにする。
	tech_canvas.custom_minimum_size = Vector2(
		max(col_x - 60.0, 0.0) + top_margin, top_margin + max_rows * row_height + top_margin
	)
	tech_canvas.size = tech_canvas.custom_minimum_size
	tech_canvas.queue_redraw()

	## _make_tech_card()は初期の状態色（緑/半透明）しか設定しない。hint_techの
	## 発光はここでまとめて適用する（_refresh_tech_graph_status()と二重管理にしない）。
	_refresh_tech_graph_status()

func _make_tech_card(tech_id: String) -> PanelContainer:
	var tech: Dictionary = Research.TECH[tech_id]
	var lv: int = Research.level_of(tech_id)
	var max_lv: int = Research.max_level(tech_id)

	var card := PanelContainer.new()
	card.name = tech_id
	card.custom_minimum_size = TECH_NODE_SIZE
	card.size = TECH_NODE_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_tech_card_gui_input.bind(tech_id))

	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	## autowrap（AUTOWRAP_WORD）は使わない──CJKテキストは単語境界の区切りが無いため、
	## Godotの折り返し計算が1文字ずつ改行するような形で暴走し、カードが縦に大きく
	## 伸びてしまう不具合があった（PanelContainerはContainerの一種で、子の最小サイズが
	## 増えるとcustom_minimum_size/sizeを明示指定していてもそれ以上には縮められない
	## というGodotの制約があるため、後から.sizeで戻しても効かない）。1行に収まらない
	## 分はclip_text＋省略記号で切り詰め、カードの高さを常に固定に保つ。
	var title_label := Label.new()
	title_label.name = "Title"
	title_label.text = tech.name
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(title_label)

	var status_label := Label.new()
	status_label.name = "Status"
	status_label.text = _tech_status_text(tech_id, lv, max_lv)
	status_label.clip_text = true
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vbox.add_child(status_label)

	if max_lv > 0 and lv >= max_lv:
		card.self_modulate = Color(0.290, 0.671, 0.620, 1.0)
	elif not Research.is_unlocked(tech_id):
		card.self_modulate = Color(1, 1, 1, 0.5)

	return card

## tech_canvasのdrawシグナル用。前提技術（要求元）のカード左辺から、要求先カードの
## 左辺へ、左側（フレームの余白部分）を迂回する形で線を引く。上下に隣接しないカード同士
## （例：gravity_adaptation→geodesic_domeの間にradiative_coolingが挟まる）でも、
## 直線だと間のカードに重なってしまうため、L字に迂回させることでどのカードの上にも
## 乗らないようにする。
func _draw_tech_connections() -> void:
	for tech_id in Research.TECH:
		for req in Research.TECH[tech_id].get("requires", []):
			if not _tech_card_rect.has(req.tech_id) or not _tech_card_rect.has(tech_id):
				continue
			var from_rect: Rect2 = _tech_card_rect[req.tech_id]
			var to_rect: Rect2 = _tech_card_rect[tech_id]
			var from_point := Vector2(from_rect.position.x, from_rect.position.y + from_rect.size.y * 0.5)
			var to_point := Vector2(to_rect.position.x, to_rect.position.y + to_rect.size.y * 0.5)
			var elbow_x: float = from_rect.position.x - TECH_CONNECTION_ELBOW
			tech_canvas.draw_polyline(
				PackedVector2Array([from_point, Vector2(elbow_x, from_point.y), Vector2(elbow_x, to_point.y), to_point]),
				UiStyle.LINK_COLOR, 2.0, true
			)

## 枠外ドラッグでの表示移動（パン）用の状態。カード自身はmouse_filter=STOPで個別に
## gui_inputを消費するため、ここにはカード以外（背景・ブランチ枠の余白）をドラッグ
## した場合の入力しか届かない。
var _tech_dragging := false
var _tech_drag_start_mouse := Vector2.ZERO
var _tech_drag_start_scroll := Vector2.ZERO

func _on_tech_canvas_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_tech_dragging = true
			_tech_drag_start_mouse = event.global_position
			_tech_drag_start_scroll = Vector2(tech_scroll.scroll_horizontal, tech_scroll.scroll_vertical)
		else:
			_tech_dragging = false
	elif event is InputEventMouseMotion and _tech_dragging:
		var delta: Vector2 = event.global_position - _tech_drag_start_mouse
		tech_scroll.scroll_horizontal = int(_tech_drag_start_scroll.x - delta.x)
		tech_scroll.scroll_vertical = int(_tech_drag_start_scroll.y - delta.y)

func _tech_status_text(tech_id: String, lv: int, max_lv: int) -> String:
	if Research.is_in_progress(tech_id):
		return "開発中…残り%d日" % Research.days_left_for(tech_id)
	if lv >= max_lv:
		return "Lv%d/%d（完了）" % [lv, max_lv]
	if Research.is_unlocked(tech_id):
		return "Lv%d/%d（開発可能）" % [lv, max_lv]
	return "Lv%d/%d（未アンロック）" % [lv, max_lv]

func _on_tech_card_gui_input(event: InputEvent, tech_id: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_show_tech_detail(tech_id)

## 技術ツリーのカードクリック時に呼ばれ、説明・現在レベル・前提技術・開発ボタンを
## ポップアップにまとめて表示する（旧リスト表示が1画面に並べていた情報の集約先）。
func _show_tech_detail(tech_id: String) -> void:
	var tech: Dictionary = Research.TECH.get(tech_id, {})
	if tech.is_empty():
		return
	var lv: int = Research.level_of(tech_id)
	var max_lv: int = Research.max_level(tech_id)

	tech_detail_title.text = tech.name
	var image_path: String = tech.get("image", "")
	tech_detail_image.visible = image_path != ""
	tech_detail_image.texture = load(image_path) if image_path != "" else null
	tech_detail_desc.text = tech.desc
	tech_detail_status.text = _tech_status_text(tech_id, lv, max_lv)

	for child in tech_detail_action_slot.get_children():
		tech_detail_action_slot.remove_child(child)
		child.queue_free()

	var requires: Array = tech.get("requires", [])
	if not requires.is_empty():
		var req_names: Array = []
		for req in requires:
			var req_tech: Dictionary = Research.TECH.get(req.tech_id, {})
			req_names.append("%s Lv%d" % [req_tech.get("name", req.tech_id), req.min_level])
		var req_label := Label.new()
		req_label.text = "前提：%s" % "・".join(req_names)
		req_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		tech_detail_action_slot.add_child(req_label)

	if lv < max_lv and Research.is_unlocked(tech_id) and not Research.is_in_progress(tech_id):
		var cost: float = tech.levels[lv].cost
		var days: int = int(tech.levels[lv].get("dev_days", 0))
		var develop_btn := UiStyle.make_link("開発する（%d EU・%d日）" % [int(cost), days])
		develop_btn.disabled = not Research.can_develop(tech_id)
		develop_btn.pressed.connect(func():
			Research.develop(tech_id)
			_refresh_tech_graph_status()
			_show_tech_detail(tech_id)
		)
		tech_detail_action_slot.add_child(develop_btn)
	elif not Research.is_unlocked(tech_id):
		var locked_label := Label.new()
		locked_label.text = "（未アンロック：前提技術が必要）"
		tech_detail_action_slot.add_child(locked_label)

	## ScrollContainerは既定では中身の高さを自分の最小サイズに伝えない（スクロールで
	## 中身が親より大きくなれること自体が目的のため）。wrap_controls+reset_size()だけに
	## 任せるとScrollContent（Image/Desc/Status/ActionSlotをまとめた領域）の高さが
	## 常に0扱いになり、ヘッダーしか表示されなくなる不具合があった（実機レビューで発覚）。
	## そのため中身（ScrollVBox）の自然な高さを都度測り、画面の85%を超えない範囲で
	## ScrollContentのcustom_minimum_size.yに明示的に反映してからreset_size()する。
	## 超えた分だけがScrollContent内でスクロール表示になり、短い説明の技術は今まで通り
	## 余白の無いコンパクト表示のままになる。
	var natural_content_height: float = tech_detail_scroll_vbox.get_combined_minimum_size().y
	var max_scroll_height: float = get_viewport_rect().size.y * 0.85 - 100.0  # ヘッダー・余白ぶんを差し引いた概算
	tech_detail_scroll.custom_minimum_size.y = min(natural_content_height, max_scroll_height)
	tech_detail_popup.reset_size()
	tech_detail_popup.popup_centered()

## 以前は❓HELP1枚に「アイコンの見方・維持費等のヒント・基本株の特性」が全部混在し、
## 「基本株の特性」ブロックはshow_species()の内容と丸ごと重複していた（ユーザー指摘
## 2026-08-12）。main.gdのHELPメニュー（MenuButton）から種類ごとに開けるよう分割し、
## 重複していた基本株ブロックは削除（菌種図鑑＝show_species()を見ればよいため）。
func show_help_icons() -> void:
	header_title.text = "❓ 表示アイコンの見方"
	_clear_content()

	_add_label("居住状況（点の塗り方）")
	_add_label("塗りつぶし＝定着済み（色は状態を表す）／ 破線＝投機的定着中 ／ 淡色＝未到達", true)
	content.add_child(HSeparator.new())

	_add_label("色の意味")
	_add_label("ティール＝定常稼働 ／ 赤橙＝警告 ／ 琥珀＝起点・安定", true)
	content.add_child(HSeparator.new())

	_add_label("用途バッジ（左上の小さな絵文字）")
	for code in Bodies.PURPOSE_EMOJI:
		var emoji: String = Bodies.PURPOSE_EMOJI[code]
		_add_label("%s %s -- %s" % [emoji, code, _purpose_meaning(code)])
	content.add_child(HSeparator.new())

	_add_label("その他のバッジ")
	_add_label("パルスする金色のリング＝現在の目標（イベント）の対象天体", true)
	_add_label("❓＝未調査（組成・環境が不明。調査船を送ると判明する）", true)
	_add_label("右上の細いリング＝衛星を持つ天体（詳細パネルから衛星ビューへ移動できる）", true)
	_add_label("左下の赤い点＝EU収支が赤字（用途・居住状況とは独立した表示）", true)
	_add_label("水色の破線円（恒星系マップのみ）＝スノーライン。これより外側は氷質の天体が多くなる目安", true)

	visible = true

func show_help_tips() -> void:
	header_title.text = "❓ プレイのヒント"
	_clear_content()

	_add_label("維持費")
	_add_label(
		"居住区等の施設・ジオデシックドーム・コスモシェルは、建てた後も毎月EUの維持費が" +
		"かかり続けます（メニュー「収支一覧」で内訳を確認できます）。テラフォーミングの完了を" +
		"ただ待っているだけの期間でもEUが目減りしていくので、産出だけでなく維持費も含めた" +
		"収支を見て、増やしすぎないよう調整しましょう。",
		true
	)
	content.add_child(HSeparator.new())

	_add_label("産出を増やすには")
	_add_label(
		"EUに余裕がある（月次収支が黒字で、当面使う予定も無い）場合は、まだ送っていない" +
		"株を追加で派遣する（増援を送る）のが有効です。コロニー全体の個体数が増える分、" +
		"EU・金属・レアメタルを含む月次産出も増えます。技術開発待ち・資源蓄積待ちのように" +
		"「時間経過で待つだけ」の局面ほど、EUの使い道として効果的です。",
		true
	)
	content.add_child(HSeparator.new())

	_add_label("菌の適合率と個体数")
	_add_label(
		"適合率20%未満が続くと個体数は減っていきます。菌選択画面で株数を増やして送る・" +
		"技術ツリーで菌強化を開発する・適応（複合適応で自動発現）の発現を待つ、のいずれかで" +
		"回復します。",
		true
	)
	_add_label(
		"複合適応（胞子株＋耐久株＋代謝株が同じコロニーに揃うと発現）が成立すると、その3株に" +
		"限らずコロニー内の全ての株が毎月「適応」の抽選を受けるようになり、対応する軸の耐性値が" +
		"底上げされます。適合率がある月いきなり大きく跳ね上がるのはこの抽選が当たったためです。" +
		"逆に3株のどれか1つでも欠けた（全滅した等）状態が続くと、適応は一切発現しません。",
		true
	)
	_add_label("菌種ごとの耐性値・産出係数は「菌種図鑑」メニューで確認できます。", true)

	visible = true

## 施設1つ分のコスト表記（detail_panel.gd _cost_textと同型だが、この画面専用の
## 静的カタログ表示のため独立して持つ――派遣・調査コストと同じ理由でここだけの
## 簡易ヘルパーにする、_resistance_line同様のファイル冒頭コメント方針参照）。
func _facility_cost_text(eu: float, metal: float, rare: float) -> String:
	var text := "⚡%d EU" % int(eu)
	if metal > 0.0:
		text += "・⛏️%d" % int(metal)
	if rare > 0.0:
		text += "・💎%d" % int(rare)
	return text

## Habitation.FACILITIESの月次効果フィールドを短い日本語表記へ変換する。フィールドの
## 有無で対象施設を判定するため、新しい効果フィールドが増えたらここに追記が要る。
func _facility_effect_text(spec: Dictionary) -> String:
	var parts: Array = []
	if spec.has("pollution_per_month"):
		parts.append("汚染+%.1f/月" % float(spec.pollution_per_month))
	if spec.has("pollution_reduction_per_month"):
		parts.append("汚染-%.1f/月" % float(spec.pollution_reduction_per_month))
	if spec.has("discontent_per_month"):
		parts.append("不満+%.1f/月" % float(spec.discontent_per_month))
	if spec.has("discontent_reduction_per_month"):
		parts.append("不満-%.1f/月" % float(spec.discontent_reduction_per_month))
	if spec.has("stability_per_month"):
		parts.append("政情+%.1f/月" % float(spec.stability_per_month))
	return "・".join(PackedStringArray(parts))

## 建造物図鑑：Habitation.FACILITIES＋ジオデシックドーム／コスモシェル。既存データ
## （コスト・維持費・効果係数）をそのまま読み上げる形にし、菌種一覧のdescに相当する
## 新規の説明文は書き起こさない（HELPのプルダウン分割、ユーザー提案2026-08-12）。
func show_facilities() -> void:
	header_title.text = "❓ 建造物図鑑"
	_clear_content()

	_add_label("エリア施設（管理区域の建物スロット1つを使用）", true)
	for key in Habitation.FACILITIES:
		var spec: Dictionary = Habitation.FACILITIES[key]
		var line: String = "%s -- %s・維持費⚡%d/月" % [
			spec.label,
			_facility_cost_text(spec.cost, float(spec.get("metal_cost", 0.0)), float(spec.get("rare_cost", 0.0))),
			int(spec.get("upkeep", 0.0)),
		]
		var tech: String = spec.get("requires_tech", "")
		if tech != "":
			line += "（要：%s）" % Research.TECH.get(tech, {}).get("name", tech)
		_add_label(line, true)
		## 数値フィールド（discontent_per_month等）だけでは表現できない効果（治安機構の
		## 暴動抑制等）を補足するテキスト。数値の前に出すことで、負の係数だけが目立って
		## 「意味が無い」ように見える事態を避ける（ユーザー指摘2026-08-12）。
		var note: String = spec.get("effect_note", "")
		if note != "":
			_add_label(note, true)
		var effect: String = _facility_effect_text(spec)
		if effect != "":
			_add_label(effect)
	content.add_child(HSeparator.new())

	_add_label("ジオデシックドーム／コスモシェル（テラスフィア環境を提供する被覆。天体の環境自体は書き換えない）", true)
	_add_label("ジオデシックドーム -- エリア単位。%s・維持費⚡%d/月" % [
		_facility_cost_text(Habitation.GEODESIC_COST, Habitation.GEODESIC_METAL_COST, Habitation.GEODESIC_RARE_COST),
		int(Habitation.GEODESIC_UPKEEP),
	])
	_add_label("コスモシェル -- 天体全体を一括被覆。ジオデシックドーム単価×エリア数×%d%%（一括投資による割引）" % int(Habitation.COSMO_SHELL_DISCOUNT * 100))

	visible = true

## メニューバーの「クレジット」から開く。外部素材のライセンス表記とAI生成画像の使用開示を
## まとめる。game-icons.net（CC BY 3.0）の環境軸アイコンは現在ゲーム内で未使用
## （icons/README.md「環境軸アイコン」参照）のため、実際に表示していないものは載せていない
## ――再度使うことになったらicons/README.mdの一覧をここに移す。
func show_credits() -> void:
	header_title.text = "📜 クレジット・ライセンス情報"
	_clear_content()

	_add_label("アイコンフォント")
	_add_label(
		"施設バッジ・軌道図の天体アイコン・衛星ビューリンクのアイコンには、Googleの" +
		"Material Symbols（Apache License 2.0）から必要なグリフだけを抜き出したフォントを" +
		"使用しています。",
		true
	)
	content.add_child(HSeparator.new())

	_add_label("画像素材")
	_add_label(
		"技術ツリー「コスモシェル」の解説画像、月移民達成時の演出画像、およびイベント" +
		"ウィンドウの案内役「ナビ」・「主人」のポートレート画像は、ChatGPT（OpenAI）で" +
		"生成した画像を使用しています。",
		true
	)
	content.add_child(HSeparator.new())

	_add_label("BGM")
	## 設定画面の選曲肢と1対1になるよう、Music.TRACKSを直接参照する（クレジット漏れ防止）。
	for t in Music.TRACKS:
		_add_label("背景音楽「%s」（%s）を使用しています。" % [t.title, t.credit], true)

	visible = true

## メニューバーの「設定」から開く。BGM音量・選曲。Music.gd側がConfigFile
## （user://settings.cfg）へ永続化するため、ここではUIの表示と値変更の橋渡しだけを行う
## ――selected_id・volumeはニューゲーム（save_system.gd）とは無関係にプレイヤー環境として
## 引き継がれる想定（セーブデータではなくuser://直下の設定ファイル）。
func show_settings() -> void:
	header_title.text = "⚙️ 設定"
	_clear_content()

	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 12)

	var volume_label := Label.new()
	volume_label.text = "BGM音量"
	volume_row.add_child(volume_label)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = Music.volume
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_row.add_child(slider)

	var value_label := Label.new()
	value_label.text = "%d%%" % roundi(Music.volume * 100.0)
	value_label.custom_minimum_size = Vector2(48, 0)
	volume_row.add_child(value_label)

	slider.value_changed.connect(func(v: float):
		Music.set_volume(v)
		value_label.text = "%d%%" % roundi(v * 100.0)
	)

	content.add_child(volume_row)

	var track_row := HBoxContainer.new()
	track_row.add_theme_constant_override("separation", 12)

	var track_label := Label.new()
	track_label.text = "BGM選曲"
	track_row.add_child(track_label)

	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(Music.TRACKS.size()):
		option.add_item(Music.TRACKS[i].title, i)
		if Music.TRACKS[i].id == Music.track_id:
			option.selected = i
	option.item_selected.connect(func(index: int):
		Music.set_track(Music.TRACKS[index].id)
	)
	track_row.add_child(option)

	content.add_child(track_row)
	visible = true

func _purpose_meaning(code: String) -> String:
	match code:
		"改": return "テラフォーミング進行中"
		"採": return "採掘稼働中"
		"ガ": return "ガス資源採取"
		"中": return "通信拠点・中継"
		"住": return "人間居住・管理区域"
		"音": return "共鳴音源収集拠点"
		_: return ""

## design/species.md「適合率の算出式」で各株の適合率を計算し、適合率順（お勧め順）に
## 株数（0〜MAX_DISPATCH_QTY）を指定するSpinBoxで並べる。複数株を選択して1回の派遣
## （=1つの胞子）で同時に送れる（mechanics.md「胞子の封入ルール」）。
##
## 以前はON/OFFのチェックボックスだったが、Compat.growth_modifier()（適合率20%未満で
## 個体数が減少する）導入後は、適合率が低い株ほど「最初に多めの個体数を送って、適応が
## 発現するまでの数ヶ月を生き延びる猶予を稼ぐ」対策が有効になったため、株数を選べる
## SpinBoxに変更した。1株ぶんの個体数・コストは変わらず、送る数だけ倍になる
## （Colonies.start_colony()は同じキーの再送で個体数を加算する実装のため、
## 同じ株を複数個ぶん送る＝そのままキーを複製して渡すだけで成立する）。
const MAX_DISPATCH_QTY := 5

func show_species_picker(body: Dictionary) -> void:
	var verb: String = "増援する" if Bodies.COLONIZED_STATUSES.has(body.status) else "送る"
	header_title.text = "%s へ%s菌種と数を選択" % [body.name, verb]
	_clear_content()

	## この天体を対象にした「進行中」イベント（Events.reachable_hint_species()、
	## _active_idかどうかは問わない）がhint_speciesを明示している場合はその株を金色で
	## 光らせる（「選択する菌も光らせておきたい」という要望への対応）。compat順の
	## 「おすすめ」だけだと、適合率最上位が必ずしもイベントの目的株とは限らず紛らわしい
	## ため、events.gd側の意図をそちらより優先して示す。get_active_event()（単一の
	## 「現在の目標」）だけを見ると、並行分岐で_active_idに選ばれなかった側のヒントを
	## 見逃してしまう（detail_panel.gd _update_event_glow()と同じ理由）。
	var hint_species: Array = Events.reachable_hint_species(body.id)

	var ranked: Array = []
	for strain in Strains.BASE_STRAINS:
		var compat: float = Compat.effective_compatibility(body, strain)
		ranked.append({"strain": strain, "compat": compat})
	ranked.sort_custom(func(a, b): return a.compat > b.compat)

	_add_label("適合率が低い株は、数を増やして送ると適応が発現するまでの猶予を稼げます。", true)

	## 以前はSpinBoxの上下矢印で株数を選ばせていたが、「小さくて押すのが面倒」という
	## 指摘があったため、－／＋の大きなボタンに置き換える（左右に並ぶぶん、上下矢印より
	## タップ領域を広く取れる）。加えて「菌の名前をクリックしたら+1されるように」という
	## 要望にも対応し、株名のラベル自体も＋ボタンと同じ+1操作を受け付ける。
	var quantities: Dictionary = {}  # key -> int（0〜MAX_DISPATCH_QTY）
	var confirm_button := Button.new()

	for i in range(ranked.size()):
		var strain: Dictionary = ranked[i].strain
		var compat: float = ranked[i].compat
		var is_hinted: bool = strain.key in hint_species
		var suffix: String = "（おすすめ）" if i == 0 else ""
		if compat < 0.2:
			suffix = "（適合率が低いので複数推奨）"
		if is_hinted:
			suffix = "（このイベントで必要）"

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var minus_btn := Button.new()
		minus_btn.text = "－"
		minus_btn.custom_minimum_size = Vector2(40, 40)
		row.add_child(minus_btn)

		var value_label := Label.new()
		value_label.text = "0"
		value_label.custom_minimum_size = Vector2(28, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(value_label)

		var plus_btn := Button.new()
		plus_btn.text = "＋"
		plus_btn.custom_minimum_size = Vector2(40, 40)
		row.add_child(plus_btn)

		var name_label := Label.new()
		name_label.text = "%s -- 適合率%d%%%s" % [strain.label, roundi(compat * 100.0), suffix]
		## Labelは既定でマウス入力を素通しする（MOUSE_FILTER_IGNORE）ため、gui_inputで
		## クリックを拾うにはSTOPへ変更する必要がある。テキスト色もリンクと同じ配色にして
		## クリックできることを示す。
		name_label.mouse_filter = Control.MOUSE_FILTER_STOP
		name_label.add_theme_color_override("font_color", UiStyle.LINK_COLOR)
		row.add_child(name_label)

		content.add_child(row)
		quantities[strain.key] = 0

		var key: String = strain.key
		minus_btn.pressed.connect(func(): _adjust_species_quantity(key, -1, quantities, value_label, confirm_button))
		plus_btn.pressed.connect(func(): _adjust_species_quantity(key, 1, quantities, value_label, confirm_button))
		name_label.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				_adjust_species_quantity(key, 1, quantities, value_label, confirm_button)
		)

		if is_hinted:
			var tween := create_tween().set_loops()
			tween.tween_property(name_label, "modulate", Color(0.890, 0.635, 0.302, 1), 0.6)
			tween.tween_property(name_label, "modulate", Color(1, 1, 1, 1), 0.6)

	content.add_child(HSeparator.new())
	confirm_button.pressed.connect(func(): _confirm_species_picked(quantities))
	content.add_child(confirm_button)
	_update_dispatch_confirm(confirm_button, quantities)
	visible = true

func _adjust_species_quantity(
	key: String, delta: int, quantities: Dictionary, value_label: Label, confirm_button: Button
) -> void:
	var new_value: int = clamp(int(quantities.get(key, 0)) + delta, 0, MAX_DISPATCH_QTY)
	quantities[key] = new_value
	value_label.text = str(new_value)
	_update_dispatch_confirm(confirm_button, quantities)

## 以前はコストを表示するだけで残高チェックをしておらず、資金不足で
## Missions.start_dispatch()が無言で失敗する（ボタンは押せるがカウントダウンも始まらず
## 資源も減らない）実際の不具合があった。ここでEconomy.can_afford()を通し、不足時は
## ボタン自体を無効化した上で何が足りないかを文言に出す。
func _update_dispatch_confirm(button: Button, quantities: Dictionary) -> void:
	var count: int = 0
	for key in quantities:
		count += int(quantities[key])
	if count == 0:
		button.text = "株数を選択してください"
		button.disabled = true
		return
	var eu_cost: float = Missions.DISPATCH_COST * count
	var metal_cost: float = Missions.DISPATCH_METAL_COST * count
	var rare_cost: float = Missions.DISPATCH_RARE_COST * count
	var text := "合計%d株を送る（⚡%d EU" % [count, int(eu_cost)]
	if metal_cost > 0:
		text += "・⛏️%d" % int(metal_cost)
	if rare_cost > 0:
		text += "・💎%d" % int(rare_cost)
	text += "）"
	if not Economy.can_afford(eu_cost, metal_cost, rare_cost):
		var missing: Array = []
		if Economy.total_eu < eu_cost:
			missing.append("EU")
		if Economy.total_metal < metal_cost:
			missing.append("金属")
		if Economy.total_rare_metal < rare_cost:
			missing.append("レア")
		text = "%sが不足しています（%s）" % ["・".join(PackedStringArray(missing)), text]
		button.disabled = true
	else:
		button.disabled = false
	button.text = text

func _confirm_species_picked(quantities: Dictionary) -> void:
	var keys: Array = []
	var labels: Array = []
	for strain in Strains.BASE_STRAINS:
		if not quantities.has(strain.key):
			continue
		var qty: int = int(quantities[strain.key])
		for _n in range(qty):
			keys.append(strain.key)
			labels.append(strain.label)
	if keys.is_empty():
		return
	species_picked.emit(keys, labels)
	visible = false

## 資源調査採掘船（Mining/mining.gd）の資源選択。通常の調査船と同じく群
## （Bodies.is_swarm()）自身に対して送り、群から資源に富む新しい個別小天体を発見する。
## species_pickerと違い数量の概念が無く（選んだ資源のうちどれか1つを見つけた時点で
## 終了するだけ）、CheckBoxのon/offだけで済む。コストはSURVEY_COSTの固定額
## （何種類選んでも船1隻ぶんの費用は変わらない）。
func show_resource_picker(body: Dictionary) -> void:
	header_title.text = "%s で採掘船が探す資源を選択" % body.name
	_clear_content()
	_add_label("選んだ資源のうち、最初に見つかったものに富む新しい天体を1つ発見します。", true)

	var checkboxes: Dictionary = {}  # resource_key -> CheckBox
	var confirm_button := Button.new()
	for key in Mining.RESOURCE_KEYS:
		var check := CheckBox.new()
		check.text = Mining.RESOURCE_LABELS[key]
		check.toggled.connect(func(_v): _update_resource_confirm(confirm_button, checkboxes))
		content.add_child(check)
		checkboxes[key] = check

	content.add_child(HSeparator.new())
	confirm_button.pressed.connect(func(): _confirm_resource_picked(checkboxes))
	content.add_child(confirm_button)
	_update_resource_confirm(confirm_button, checkboxes)
	visible = true

func _update_resource_confirm(button: Button, checkboxes: Dictionary) -> void:
	var count: int = 0
	for key in checkboxes:
		if checkboxes[key].button_pressed:
			count += 1
	if count == 0:
		button.text = "資源を選択してください"
		button.disabled = true
		return
	var text := "採掘船を送る（%s）" % _resource_cost_text()
	if not Economy.can_afford(Missions.SURVEY_COST, Missions.SURVEY_METAL_COST, Missions.SURVEY_RARE_COST):
		text = "資金が不足しています（%s）" % text
		button.disabled = true
	else:
		button.disabled = false
	button.text = text

func _resource_cost_text() -> String:
	var text := "⚡%d EU" % int(Missions.SURVEY_COST)
	if Missions.SURVEY_METAL_COST > 0.0:
		text += "・⛏️%d" % int(Missions.SURVEY_METAL_COST)
	if Missions.SURVEY_RARE_COST > 0.0:
		text += "・💎%d" % int(Missions.SURVEY_RARE_COST)
	return text

func _confirm_resource_picked(checkboxes: Dictionary) -> void:
	var keys: Array = []
	for key in Mining.RESOURCE_KEYS:
		if checkboxes.has(key) and checkboxes[key].button_pressed:
			keys.append(key)
	if keys.is_empty():
		return
	resource_picked.emit(keys)
	visible = false
