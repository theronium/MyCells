extends PanelContainer

## メニューバーから開く汎用オーバーレイ。技術ツリー/菌種/調査/収支/菌種選択(派遣時)を
## 同じ枠組みで表示する。design/ui.md の想定する4メニュー相当（技術ツリーは未実装スタブ）。

signal species_picked(key: String, label: String)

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
	content.add_child(HSeparator.new())
	for body in Bodies.BODIES:
		if body.eu == null:
			continue
		var sign_str := "+" if body.eu >= 0 else ""
		_add_label("%s：%s%d/月" % [body.name, sign_str, body.eu])
	visible = true

func show_species() -> void:
	header_title.text = "菌種一覧（基本株）"
	_clear_content()
	for strain in Strains.BASE_STRAINS:
		_add_label("%s -- %s" % [strain.label, strain.desc], true)
	visible = true

func show_survey() -> void:
	header_title.text = "調査・派遣ミッション"
	_clear_content()
	if Missions.active.is_empty():
		_add_label("現在、進行中のミッションはありません。")
	for m in Missions.active:
		var kind_label: String = "調査船" if m.kind == "survey" else "菌の輸送（%s）" % m.get("species_label", "")
		_add_label("%s -> %s：残り%d日" % [kind_label, m.target_name, m.days_left])
	visible = true

func show_tech_tree_stub() -> void:
	header_title.text = "技術ツリー（準備中）"
	_clear_content()
	_add_label("research.md「ブランチ構成」の実装はこれから。まずは経済・調査・菌種の基本ループを固めています。", true)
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

func show_species_picker(body: Dictionary) -> void:
	header_title.text = "%s へ送る菌種を選択" % body.name
	_clear_content()
	for strain in Strains.BASE_STRAINS:
		var button := UiStyle.make_link(strain.label)
		button.pressed.connect(_on_species_picked.bind(strain.key, strain.label))
		content.add_child(button)
	visible = true

func _on_species_picked(key: String, label: String) -> void:
	species_picked.emit(key, label)
	visible = false
