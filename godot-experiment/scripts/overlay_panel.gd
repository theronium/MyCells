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
@onready var content: VBoxContainer = $Margin/VBox/ScrollContainer/Content

func _ready() -> void:
	close_button.pressed.connect(func(): visible = false)
	visible = false

func _clear_content() -> void:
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

## design/research.md「ブランチ構成」の最小実装。研究蓄積システムは未実装で、まずは
## EUを直接消費して開発する単純な形（Research.gd参照）。
## 見た目（アイコン・レベルバー）は後回しでよいとの合意のため、現状はテキストのみ。
func show_tech_tree() -> void:
	header_title.text = "技術ツリー"
	_clear_content()
	for tech_id in Research.TECH:
		var tech: Dictionary = Research.TECH[tech_id]
		var lv: int = Research.level_of(tech_id)
		var max_lv: int = Research.max_level(tech_id)
		_add_label("%s -- Lv%d/%d" % [tech.name, lv, max_lv])
		_add_label(tech.desc, true)
		if Research.is_in_progress(tech_id):
			_add_label("開発中…残り%d日" % Research.days_left_for(tech_id))
		elif lv < max_lv:
			if Research.is_unlocked(tech_id):
				var cost: float = tech.levels[lv].cost
				var days: int = int(tech.levels[lv].get("dev_days", 0))
				var develop_btn := UiStyle.make_link("開発する（%d EU・%d日）" % [int(cost), days])
				develop_btn.disabled = not Research.can_develop(tech_id)
				develop_btn.pressed.connect(func():
					Research.develop(tech_id)
					show_tech_tree()
				)
				content.add_child(develop_btn)
			else:
				_add_label("（未アンロック：前提技術が必要）")
		content.add_child(HSeparator.new())
	visible = true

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
