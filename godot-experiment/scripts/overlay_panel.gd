extends PanelContainer

## メニューバーから開く汎用オーバーレイ。技術ツリー/菌種/調査/収支/菌種選択(派遣時)を
## 同じ枠組みで表示する。design/ui.md の想定する4メニュー相当（技術ツリーは未実装スタブ）。

signal species_picked(keys: Array, labels: Array)
signal save_requested(display_name: String)
signal overwrite_requested(filename: String)
signal load_requested(filename: String)
signal delete_save_requested(filename: String)
signal new_game_requested()

@onready var header_title: Label = $Margin/VBox/Header/HeaderTitle
@onready var close_button: Button = $Margin/VBox/Header/CloseButton
@onready var scroll_container: ScrollContainer = $Margin/VBox/ScrollContainer
@onready var content: VBoxContainer = $Margin/VBox/ScrollContainer/Content
@onready var tech_graph: GraphEdit = $Margin/VBox/TechGraph
@onready var tech_detail_popup: PopupPanel = $TechDetailPopup
@onready var tech_detail_title: Label = $TechDetailPopup/Margin/VBox/Header/Title
@onready var tech_detail_close: Button = $TechDetailPopup/Margin/VBox/Header/CloseButton
@onready var tech_detail_desc: Label = $TechDetailPopup/Margin/VBox/Desc
@onready var tech_detail_status: Label = $TechDetailPopup/Margin/VBox/Status
@onready var tech_detail_action_slot: VBoxContainer = $TechDetailPopup/Margin/VBox/ActionSlot

## 技術ツリーの空白部分を左ドラッグした際、GraphEdit標準の矩形選択ではなく
## パン（表示位置の移動）にするための状態（_on_tech_graph_gui_input参照）。
var _tech_graph_panning := false

func _ready() -> void:
	close_button.pressed.connect(func():
		visible = false
		tech_detail_popup.hide()
	)
	tech_detail_close.pressed.connect(tech_detail_popup.hide)
	tech_graph.node_selected.connect(_on_tech_node_selected)
	tech_graph.gui_input.connect(_on_tech_graph_gui_input)
	tech_graph.show_menu = false  # ズーム・グリッド等のツールバーは初期状態のままでよく、UIを増やさない
	## 技術の説明文の長さはノードごとにまちまちなため、ポップアップの高さを固定値にすると
	## 長い説明で縦にはみ出す（逆に短い説明では無駄に余白が残る）。wrap_controlsで内容量に
	## 合わせて都度サイズを合わせ直す。
	tech_detail_popup.wrap_controls = true
	## GraphEditは既に選択済みのノードを再クリックしてもnode_selectedを再発火しない
	## （選択状態が変化しないため）。詳細ポップアップを閉じても選択状態はそのまま残るので、
	## 同じノードをもう一度クリックしても2回目以降は詳細が開けなくなる不具合があった。
	## ポップアップが閉じたタイミング（閉じるボタン・外側クリックどちらでも発火する
	## popup_hideを使う）で選択解除し、次のクリックで必ずnode_selectedが飛ぶようにする。
	tech_detail_popup.popup_hide.connect(_deselect_tech_graph_nodes)
	visible = false

func _deselect_tech_graph_nodes() -> void:
	for child in tech_graph.get_children():
		if child is GraphNode and child.selected:
			child.selected = false

## GraphEditは空白部分の左ドラッグ＝矩形選択がデフォルト（パンは中クリックドラッグのみ）。
## ノードを見るだけのブラウザ用途では矩形選択に意味が無く、パン操作の方が自然なため、
## 空白部分の左ドラッグを乗っ取ってパンとして扱う。set_input_as_handled()でGraphEdit
## 本来の矩形選択処理に渡さないようにするのが肝（参照：Godotフォーラム「GraphEditorの
## 矩形選択を無効化する方法」）。
##
## 押下位置にノードがある場合は何もせず素通しする（handled扱いにしない）──ここを
## 無条件にhandled扱いにすると、GraphEdit本来のノードクリック＝選択処理まで潰してしまい、
## node_selectedが発火せず詳細ポップアップが開かない・開発ボタンが押せない不具合になる。
func _on_tech_graph_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_tech_graph_panning = _tech_graph_node_at(event.position) == null
			if _tech_graph_panning:
				get_viewport().set_input_as_handled()
		else:
			if _tech_graph_panning:
				get_viewport().set_input_as_handled()
			_tech_graph_panning = false
	elif event is InputEventMouseMotion and _tech_graph_panning:
		tech_graph.scroll_offset -= event.relative / tech_graph.zoom
		get_viewport().set_input_as_handled()

## posにGraphNodeが重なっているか（GraphFrameは背景装飾のみで判定対象に含めない。
## フレーム内の空白は引き続きパン操作の対象にするため）。
func _tech_graph_node_at(pos: Vector2) -> GraphElement:
	for child in tech_graph.get_children():
		if child is GraphNode:
			var rect := Rect2(
				(child.position_offset - tech_graph.scroll_offset) * tech_graph.zoom,
				child.size * tech_graph.zoom
			)
			if rect.has_point(pos):
				return child
	return null

## テキスト一覧表示（技術ツリー以外の全画面）に戻す共通リセット。技術ツリーだけは
## show_tech_tree()内でtech_graphに切り替え直す。
func _clear_content() -> void:
	scroll_container.visible = true
	tech_graph.visible = false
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

func show_economy() -> void:
	header_title.text = "収支一覧"
	_clear_content()
	var m: float = Economy.monthly_income()
	_add_label("総EU：%d" % int(Economy.total_eu))
	_add_label("月次収支：%s%d/月" % ["+" if m >= 0 else "", int(m)])
	_add_label("金属：%d（%s%d/月）" % [
		int(Economy.total_metal), "+" if Economy.monthly_metal_income() >= 0 else "", int(Economy.monthly_metal_income())
	])
	_add_label("レアメタル：%d（%s%d/月）" % [
		int(Economy.total_rare_metal), "+" if Economy.monthly_rare_metal_income() >= 0 else "", int(Economy.monthly_rare_metal_income())
	])
	content.add_child(HSeparator.new())
	for body in Bodies.all_bodies():
		if body.eu == null:
			continue
		var sign_str := "+" if body.eu >= 0 else ""
		_add_label("%s：%s%d/月" % [body.name, sign_str, body.eu])
	visible = true

func show_species() -> void:
	header_title.text = "菌種一覧"
	_clear_content()
	_add_label("基本株", true)
	for strain in Strains.BASE_STRAINS:
		_add_label("%s -- %s" % [strain.label, strain.desc], true)
	_add_label("進化種（発現には条件達成が必要）", true)
	for key in Evolved.EVOLVED_SPECIES:
		var spec: Dictionary = Evolved.EVOLVED_SPECIES[key]
		_add_label("%s -- %s" % [spec.label, spec.desc], true)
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

## 未完了（進行中・未開始）のイベントだけを一覧表示する。完了済みは表示しない。
func show_events() -> void:
	header_title.text = "イベント一覧"
	_clear_content()
	var shown := 0
	for entry in Events.chain_status():
		if entry.state == "完了":
			continue
		shown += 1
		if entry.state == "未開始" and entry.requires_title != "":
			_add_label("%s（未開始・要：%s 達成）" % [entry.title, entry.requires_title], true)
		else:
			_add_label("%s（%s）" % [entry.title, entry.state], true)
			if entry.state == "進行中":
				_add_label(entry.body, true)
	if shown == 0:
		_add_label("現在、未完了のイベントはありません。")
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

## design/research.md「ブランチ構成」をGraphEdit + GraphFrameで可視化する。ブランチごとに
## 色分けした枠(GraphFrame)を並べ、各技術をGraphNodeとして配置し、requiresを接続線で結ぶ。
## 研究蓄積システムは未実装で、まずはEUを直接消費して開発する単純な形のまま（Research.gd参照）。
## ノードクリック時の詳細・開発ボタンは_show_tech_detail()のポップアップに集約する。
func show_tech_tree() -> void:
	header_title.text = "技術ツリー"
	_clear_content()
	scroll_container.visible = false
	tech_graph.visible = true
	## TECH/BRANCHESは実行中に変化しない定数のため、構造（フレーム・ノード配置・接続線）は
	## 初回だけ組み立てれば十分。パネルを閉じて開き直すたびに_build_tech_graph()で全ノードを
	## 破棄→再生成すると、GraphEdit内部の何らかのキャッシュが引き継がれてノードの高さが
	## 異常に伸びる不具合があった（開発ボタンでの毎回の全再構築でも同様に再現したため、
	## そちらもこの_refresh方式に切り替えている）。レベル・開発状況などの表示内容だけは
	## 毎回最新化する必要があるため、既存ノードがあれば中身の更新に留める。
	if _tech_graph_has_nodes():
		_refresh_tech_graph_status()
	else:
		_build_tech_graph()
	visible = true

func _tech_graph_has_nodes() -> bool:
	for child in tech_graph.get_children():
		if child is GraphElement:
			return true
	return false

## _build_tech_graph()を経ずに、既存ノードのレベル表示・色だけを最新化する（構造＝
## フレーム・ノード配置・接続線はTECH/BRANCHESが不変な限り変わらないため作り直す必要が
## 無い。show_tech_tree()のコメント・_build_tech_graph()のコメント参照）。
func _refresh_tech_graph_status() -> void:
	for child in tech_graph.get_children():
		if not (child is GraphNode):
			continue
		var tech_id: String = child.name
		if not Research.TECH.has(tech_id):
			continue
		var lv: int = Research.level_of(tech_id)
		var max_lv: int = Research.max_level(tech_id)
		var status_label: Label = child.get_child(0)
		status_label.text = _tech_status_text(tech_id, lv, max_lv)
		if max_lv > 0 and lv >= max_lv:
			child.self_modulate = Color(0.290, 0.671, 0.620, 1.0)
		elif not Research.is_unlocked(tech_id):
			child.self_modulate = Color(1, 1, 1, 0.5)
		else:
			child.self_modulate = Color(1, 1, 1, 1)

## ブランチ(Research.BRANCHES)ごとにGraphFrameを1つ作り、そのブランチに属する技術を
## 縦に並べる。ブランチ間は横方向にずらして配置する簡易レイアウト（自動整列はしない）。
## TECH/BRANCHESが不変な間は初回の1回しか呼ばない想定（show_tech_tree()参照）――
## 破棄・再生成を繰り返すと、GraphEdit内部の何らかのキャッシュが引き継がれて
## ノードの高さが異常に伸びる不具合があったため。
func _build_tech_graph() -> void:
	## GraphEditは接続線描画用の内部ノード(connections_layer)を非internalな通常の子として
	## 持っているため、get_children()を無条件に全消去すると壊れる。GraphElement
	## （GraphNode/GraphFrame）だけを対象にする。free()で即座に破棄する（queue_free()だと
	## 実際の破棄がフレーム末まで遅延し、同一フレーム内で連続して呼ばれた場合に
	## 古いノード分の情報が残ってしまう可能性があるため）。
	## free()で即座に破棄してから作り直す。
	for child in tech_graph.get_children():
		if child is GraphElement:
			tech_graph.remove_child(child)
			child.free()

	var col_width := 260.0
	var row_height := 110.0
	var top_margin := 48.0
	var side_margin := 24.0
	var col_x := 0.0

	for branch_id in Research.BRANCHES:
		var techs_in_branch: Array = []
		for tech_id in Research.TECH:
			if Research.TECH[tech_id].get("branch", "") == branch_id:
				techs_in_branch.append(tech_id)
		if techs_in_branch.is_empty():
			continue

		var branch: Dictionary = Research.BRANCHES[branch_id]
		var frame := GraphFrame.new()
		frame.title = branch.label
		frame.tint_color_enabled = true
		frame.tint_color = branch.color
		frame.position_offset = Vector2(col_x, 0)
		frame.size = Vector2(col_width, top_margin + techs_in_branch.size() * row_height)
		frame.draggable = false  # 固定レイアウトの背景装飾。ドラッグでずれる必要は無い
		tech_graph.add_child(frame)

		for i in range(techs_in_branch.size()):
			var tech_id: String = techs_in_branch[i]
			var gnode := _make_tech_graph_node(tech_id)
			gnode.position_offset = Vector2(col_x + side_margin, top_margin + i * row_height)
			tech_graph.add_child(gnode)

		col_x += col_width + 60.0

	for tech_id in Research.TECH:
		for req in Research.TECH[tech_id].get("requires", []):
			if tech_graph.has_node(NodePath(req.tech_id)) and tech_graph.has_node(NodePath(tech_id)):
				tech_graph.connect_node(req.tech_id, 0, tech_id, 0)

func _make_tech_graph_node(tech_id: String) -> GraphNode:
	var tech: Dictionary = Research.TECH[tech_id]
	var lv: int = Research.level_of(tech_id)
	var max_lv: int = Research.max_level(tech_id)

	var gnode := GraphNode.new()
	gnode.name = tech_id
	gnode.title = tech.name
	gnode.size = Vector2(220, 90)
	## ドラッグ可能のままだと、クリックでnode_selectedが飛んで詳細ポップアップが開いた
	## 時点でマウスボタンがまだ押されている扱いのままになり、ポップアップに以後の入力を
	## 奪われてGraphEdit側がボタンリリースを受け取れず、ノードがマウス追従し続けたまま
	## 固まる不具合があった。固定レイアウトなのでドラッグできる必要が無く、丸ごと無効化する。
	gnode.draggable = false

	var status_label := Label.new()
	status_label.text = _tech_status_text(tech_id, lv, max_lv)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	gnode.add_child(status_label)
	gnode.set_slot(0, true, 0, UiStyle.LINK_COLOR, true, 0, UiStyle.LINK_COLOR)

	if max_lv > 0 and lv >= max_lv:
		gnode.self_modulate = Color(0.290, 0.671, 0.620, 1.0)
	elif not Research.is_unlocked(tech_id):
		gnode.self_modulate = Color(1, 1, 1, 0.5)

	return gnode

func _tech_status_text(tech_id: String, lv: int, max_lv: int) -> String:
	if Research.is_in_progress(tech_id):
		return "開発中…残り%d日" % Research.days_left_for(tech_id)
	if lv >= max_lv:
		return "Lv%d/%d（完了）" % [lv, max_lv]
	if Research.is_unlocked(tech_id):
		return "Lv%d/%d（開発可能）" % [lv, max_lv]
	return "Lv%d/%d（未アンロック）" % [lv, max_lv]

func _on_tech_node_selected(node: Node) -> void:
	_show_tech_detail(node.name)

## 技術ツリーのGraphNodeクリック時に呼ばれ、説明・現在レベル・前提技術・開発ボタンを
## ポップアップにまとめて表示する（旧リスト表示が1画面に並べていた情報の集約先）。
func _show_tech_detail(tech_id: String) -> void:
	var tech: Dictionary = Research.TECH.get(tech_id, {})
	if tech.is_empty():
		return
	var lv: int = Research.level_of(tech_id)
	var max_lv: int = Research.max_level(tech_id)

	tech_detail_title.text = tech.name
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

	## wrap_controlsは内容が縮んでも直前のサイズを引きずることがあるため、reset_size()で
	## 今回の内容ぶんに毎回作り直す（縦幅が伸びたままの技術の後で短い説明の技術を開いても
	## 余白だらけにならないように）。
	tech_detail_popup.reset_size()
	tech_detail_popup.popup_centered()

func show_help() -> void:
	header_title.text = "❓ ヘルプ — アイコンの見方"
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
## チェックボックスで並べる。複数株を選択して1回の派遣（=1つの胞子）で同時に送れる
## （mechanics.md「胞子の封入ルール」）。コストは選んだ株数に比例するため、確認ボタンの
## 表示をチェック状態が変わるたびに更新する。
func show_species_picker(body: Dictionary) -> void:
	var verb: String = "増援する" if Bodies.COLONIZED_STATUSES.has(body.status) else "送る"
	header_title.text = "%s へ%s菌種を選択（複数選択可）" % [body.name, verb]
	_clear_content()

	var ranked: Array = []
	for strain in Strains.BASE_STRAINS:
		var compat: float = Compat.effective_compatibility(body, strain)
		ranked.append({"strain": strain, "compat": compat})
	ranked.sort_custom(func(a, b): return a.compat > b.compat)

	var checkboxes: Dictionary = {}  # key -> CheckBox
	var confirm_button := Button.new()

	for i in range(ranked.size()):
		var strain: Dictionary = ranked[i].strain
		var compat: float = ranked[i].compat
		var suffix: String = "（おすすめ）" if i == 0 else ""
		var check := CheckBox.new()
		check.text = "%s -- 適合率%d%%%s" % [strain.label, roundi(compat * 100.0), suffix]
		check.toggled.connect(func(_pressed): _update_dispatch_confirm(confirm_button, checkboxes))
		content.add_child(check)
		checkboxes[strain.key] = check

	content.add_child(HSeparator.new())
	confirm_button.pressed.connect(func(): _confirm_species_picked(checkboxes))
	content.add_child(confirm_button)
	_update_dispatch_confirm(confirm_button, checkboxes)
	visible = true

func _update_dispatch_confirm(button: Button, checkboxes: Dictionary) -> void:
	var count: int = 0
	for key in checkboxes:
		if checkboxes[key].button_pressed:
			count += 1
	if count == 0:
		button.text = "菌種を選択してください"
		button.disabled = true
	else:
		button.text = "選んだ%d株を送る（%d EU）" % [count, int(Missions.DISPATCH_COST) * count]
		button.disabled = false

func _confirm_species_picked(checkboxes: Dictionary) -> void:
	var keys: Array = []
	var labels: Array = []
	for strain in Strains.BASE_STRAINS:
		if checkboxes.has(strain.key) and checkboxes[strain.key].button_pressed:
			keys.append(strain.key)
			labels.append(strain.label)
	if keys.is_empty():
		return
	species_picked.emit(keys, labels)
	visible = false
