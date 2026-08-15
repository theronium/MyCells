extends PanelContainer

## TODO.md「イベント実装（ウィンドウ表示）」のポップアップ側。
## 通常はアドベンチャーゲーム風に画面下部へドッキングした固定サイズのバー（SMALLモード）
## として、イベント開始時・達成時の両方で表示する。Events側は開始と達成（→次の開始）が
## ほぼ同フレームで連続発火しうるため、単純に毎回テキストを上書きすると片方が
## 一瞬で消えて見えなくなる。そのためキュー化し、閉じるボタンで1件ずつ確認していく形にする。
##
## 達成イベントの演出画像（celebration_image）を大きく見せるための試行錯誤の末（画像ぶん
## パネルを縦に伸ばす設計はGodotの「コンテナは子の合計最小サイズより小さくならない」制約で
## 何重にも問題を起こした上、画面の縦方向はHUDに食われて余裕が無く、セリフ欄と同じ158px行に
## 収めると画像自体が小さいままで意味が無い、というユーザー指摘2026-08-11。詳細はgit log
## 参照）、画像がある間だけ画面中央寄りの大きなモーダルに切り替える（BIGモード、
## _apply_layout_mode()）方式に落ち着いた。1ターン目＝画像のみ大きく表示（ポートレート・
## セリフ欄は隠す）、2ターン目＝セリフのみ通常のSMALLバー、という2段構成にする
## （_on_event_completed()参照）。
##
## 本文は「主人」（ナビが仕える人間キャラ）と「ナビ」（サポート役のロボットキャラ、
## 説明役）の会話（ターン配列）として表示する。TODO.md「案b着手前の検討事項」に沿い、
## 各イベントは1ターン以上の`{speaker, text, side}`配列に展開される：
##   - カスタム会話ファイル（CustomDialogue.get_dialogue()、user://custom_dialogue/）が
##     優先。無ければevent.dialogue（将来の公式データ用、現状は未使用）、
##     どちらも無ければevent.bodyをナビ単独の1ターンに自動変換する（後方互換。
##     既存の全イベントはこの経路のまま今まで通りの見た目になる）。
## 話者ごとの見た目（名前・ポートレート・既定の配置サイド）はCustomDialogue.
## get_speaker()のレジストリ（"master"/"navi"がビルトイン）から取る。
##
## 画面には常に左右2スロット（MasterPortrait/NaviPortraitの2つのTextureRect。ノード名は
## 歴史的な名残で、実際は「現在その位置に誰がいるか」を示す汎用スロットとして使う）があり、
## 会話中の話者は明示的な@side指定→この会話内で既に占有中のサイド→話者レジストリの
## default_side→"right"、の優先順で左右いずれかに配置される（TODO.md「第三者表示」の
## ルールそのまま）。吹き出し（NaviBubble）とその三角ポインタ（Tail、speech_tail.gd）も
## 1組だけ持ち、話者の配置サイドに応じてBubbleRow内の並び順とTail.point_rightを
## 都度切り替える（両サイド分の吹き出しを二重に持たない）。
signal queue_changed(count: int)
## main.gd用：新しいイベント（キュー先頭）が表に出た瞬間に発火する。ユーザー指摘
## （2026-08-10）：イベント開始時はほとんどの場合、対象天体が今開いている詳細パネルの
## 天体と変わる（衛星⇄惑星の行き来も発生する）ため、詳細パネルを一旦閉じておきたい。
signal event_shown()

const MIN_PANEL_HEIGHT := 240.0

## SMALLモード（通常のセリフ表示）の固定ジオメトリ。main.tscn EventPanelの初期値と
## 揃えてある──BIGモード（画像表示）から戻すときにこの値へ明示的に復元する。
const SMALL_ANCHOR := Vector4(0.5, 1.0, 0.5, 1.0)  # left, top, right, bottom
const SMALL_OFFSET_LEFT := -440.0
const SMALL_OFFSET_RIGHT := 440.0
const SMALL_OFFSET_BOTTOM := -20.0

## BIGモード（画像を大きく見せるモーダル）のジオメトリ。%指定（アンカー）にすることで
## get_window()等に頼らずウィンドウサイズに自動追従する。画像だけが目的のためHUDとの
## 衝突を気にせず画面の大部分を使う（一時的にHUDを覆う。達成の瞬間だけの演出なので許容）。
const BIG_ANCHOR := Vector4(0.05, 0.06, 0.95, 0.94)  # left, top, right, bottom

@onready var title_label: Label = $Margin/VBox/Header/Title
@onready var close_button: Button = $Margin/VBox/Header/CloseButton
@onready var reward_label: Label = $Margin/VBox/RewardLabel
@onready var content_row: HBoxContainer = $Margin/VBox/ContentRow
@onready var master_portrait: TextureRect = $Margin/VBox/ContentRow/MasterPortrait
@onready var navi_portrait: TextureRect = $Margin/VBox/ContentRow/NaviPortrait
@onready var image_rect: TextureRect = $Margin/VBox/Image
@onready var bubble_row: HBoxContainer = $Margin/VBox/ContentRow/ScrollContent/ScrollVBox/BubbleRow
@onready var bubble: PanelContainer = $Margin/VBox/ContentRow/ScrollContent/ScrollVBox/BubbleRow/NaviBubble
@onready var speaker_name_label: Label = $Margin/VBox/ContentRow/ScrollContent/ScrollVBox/BubbleRow/NaviBubble/NaviBubbleVBox/NaviName
@onready var body_label: Label = $Margin/VBox/ContentRow/ScrollContent/ScrollVBox/BubbleRow/NaviBubble/NaviBubbleVBox/Body
@onready var tail: Control = $Margin/VBox/ContentRow/ScrollContent/ScrollVBox/BubbleRow/Tail

var _queue: Array = []  # [{title, turns: Array[{speaker, text, side?, image: Texture2D?}], reward: Dictionary}]
var _turn_index: int = 0
var _slot_occupant: Dictionary = {"left": "master", "right": "navi"}

func _ready() -> void:
	close_button.pressed.connect(_advance)
	visible = false
	image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	Events.event_started.connect(_on_event_started)
	Events.event_completed.connect(_on_event_completed)
	Events.chain_completed.connect(_on_chain_completed)
	Events.event_became_reachable.connect(_on_event_became_reachable)
	Habitation.riot_started.connect(_on_riot_started)
	Colonies.terraform_started.connect(_on_terraform_started)

	# Eventsはオートロードなので先に_ready()が走っており、最初のevent_startedは
	# 接続前に発火済み。現在アクティブなイベントを取り直して追いつく
	resync()

## ロード直後に呼ぶ。ロードで進行状況が巻き戻る／進むと、キューに溜まっていた
## 表示中のイベントは無関係になるため一旦破棄し、ロード後に実際にアクティブな
## イベントだけを取り直して表示し直す（無ければ非表示のまま）。
func resync() -> void:
	_queue.clear()
	queue_changed.emit(0)
	visible = false
	var active: Dictionary = Events.get_active_event()
	if not active.is_empty():
		_enqueue(active.title, _event_turns(active), active.get("reward", {}))

## イベントdictから表示用のターン配列を組み立てる。優先順は本文コメント参照。
func _event_turns(event: Dictionary) -> Array:
	var custom: Array = CustomDialogue.get_dialogue(event.get("id", ""))
	if not custom.is_empty():
		return custom
	var authored: Array = event.get("dialogue", [])
	if not authored.is_empty():
		return authored
	return [{"speaker": "navi", "text": event.body}]

func _single_turn(speaker: String, text: String) -> Array:
	return [{"speaker": speaker, "text": text}]

func _on_event_started(event: Dictionary) -> void:
	_enqueue(event.title, _event_turns(event), event.get("reward", {}))

## Events.event_became_reachable用：_active_idに選ばれず背景で進行中になっただけの
## イベント（mercury_00_heat_warning等）も、一度は必ずウィンドウで知らせる。
func _on_event_became_reachable(event: Dictionary) -> void:
	_enqueue(event.title, _event_turns(event), event.get("reward", {}))

## overlay_panel.gd「イベント一覧」用：一覧の項目をクリックしたときに、そのイベントの
## 本文をもう一度ウィンドウ表示する。達成演出（celebration_image/body）は完了通知
## 専用の演出なのでここでは使わない──「読み返したい」という単純な再表示要求のため、
## 通常表示のまま出す。
func show_event(event_id: String) -> void:
	var event: Dictionary = Events.get_event(event_id)
	if event.is_empty():
		return
	_enqueue(event.title, _event_turns(event), event.get("reward", {}))

## main.gd _check_speed_nudge()用：Events.CHAINとは無関係な一度きりの案内（右上の
## スピード調整に気付かないまま待ち続けるプレイヤーへの対応、ユーザー指摘
## 2026-08-10）。_on_riot_started()/_on_chain_completed()と同じ、CHAIN外からの
## アドホックなキュー追加。
func show_speed_hint() -> void:
	_enqueue("ヒント：時間の進め方", [
		{"speaker": "navi", "text": "移動や採掘には数日〜数十日かかります。待つ間は、右上のスピード調整（現在x1）を上げると時間の流れを速められます。"},
		{"speaker": "navi", "text": "試しに「x10」を選んでみましょう。"},
	])

## 画像がある場合は2ターンに分ける：1ターン目＝画像のみ（BIGモード）、2ターン目＝
## セリフのみ（SMALLモード）。1つのターンに画像とセリフを同居させると、画面の縦方向が
## HUDに食われて狭いため画像を大きくできない、というジレンマがあった（ユーザー指摘
## 2026-08-11）。ターンを分ければ、画像を見せる瞬間はセリフ欄・ポートレートを気にせず
## 画面の大部分を使える。画像はCustomImages.get_celebration_image()（user://custom_images/
## <event_id>.<ext>、配信向けイベントカスタム機能）が優先で、無ければevent.celebration_image
## にフォールバックする——CustomDialogueが台詞側で持つ優先順位と同じ形。
func _on_event_completed(event_id: String) -> void:
	var event: Dictionary = Events.get_event(event_id)
	var image: Texture2D = CustomImages.get_celebration_image(event_id)
	if image == null:
		var image_path: String = event.get("celebration_image", "")
		image = load(image_path) if image_path != "" else null
	var body: String = event.get("celebration_body", "目標を達成しました。")
	var turns: Array = []
	if image != null:
		turns.append({"speaker": "navi", "text": "", "image": image})
	turns.append({"speaker": "navi", "text": body})
	_enqueue("達成：%s" % event.get("title", ""), turns)

## Habitation.riot_started用：暴動発生の瞬間に通知する（design/habitation.md「暴動
## イベント」）。detail_panel.gdの警告表示は該当天体を開いていないと気付けない、という
## 指摘への対応。RIOT_REASON_TEXTで「何が起きたか」、RIOT_GUIDANCE_TEXTで「どうすれば
## よいか」を続けて表示する。
func _on_riot_started(body_id: String, reason: String) -> void:
	var body_name: String = Bodies.find_body(body_id).get("name", body_id)
	var headline: String = String(Habitation.RIOT_REASON_TEXT.get(reason, "")) % body_name
	var guidance: String = String(Habitation.RIOT_GUIDANCE_TEXT.get(reason, ""))
	_enqueue("暴動発生：%s" % body_name, _single_turn("navi", "%s\n\n%s" % [headline, guidance]))

## Colonies.terraform_started用：テラフォーミング進捗が0%から動き出した瞬間に通知する
## （TODO.md「他の天体もテラフォーミングを実行」の「ゼロ%スタートのUI導線」への対応。
## _on_riot_started()と同じ、CHAIN外からの一度きりの通知パターン）。
func _on_terraform_started(body_id: String) -> void:
	var body_name: String = Bodies.find_body(body_id).get("name", body_id)
	_enqueue("テラフォーミング開始：%s" % body_name, _single_turn(
		"navi", "%sで進化した菌の働きにより、大気の改変が始まりました。天体詳細パネルで進捗を確認できます。" % body_name
	))

func _on_chain_completed() -> void:
	_enqueue("チュートリアル完了", _single_turn("navi", "基本操作はここまでです。恒星系マップを自由に探索してみましょう。"))

func _enqueue(title: String, turns: Array, reward: Dictionary = {}) -> void:
	_queue.append({"title": title, "turns": turns, "reward": reward})
	queue_changed.emit(_queue.size())
	if not visible:
		_show_front()

## 閉じるボタン用。同じイベントの残りターンがあれば1ターン進め、無ければキューの
## 先頭を消化して次のイベントへ進む（無ければ非表示）。
func _advance() -> void:
	if _queue.is_empty():
		return
	_turn_index += 1
	if _turn_index < _queue[0].turns.size():
		_show_turn()
		return
	_queue.pop_front()
	queue_changed.emit(_queue.size())
	if _queue.is_empty():
		visible = false
	else:
		_show_front()

## キュー先頭が新しく表に出た瞬間の初期化。会話ごとに配置サイドの占有状態を
## 主人＝左・ナビ＝右にリセットする（TODO.md「第三者表示」：主人・ナビは常時在席の
## 既定キャストで、台詞が無いターンでもポートレートは表示され続ける）。
func _show_front() -> void:
	event_shown.emit()
	var entry: Dictionary = _queue[0]
	title_label.text = entry.title
	var reward_text: String = Events.format_reward(entry.get("reward", {}))
	reward_label.visible = reward_text != ""
	reward_label.text = "開始時に付与：%s" % reward_text if reward_text != "" else ""
	_slot_occupant = {"left": "master", "right": "navi"}
	_turn_index = 0
	visible = true
	_show_turn()

## ターンごとに画像の有無を見て、BIG（画像を大きく見せるモーダル）／SMALL（通常の
## セリフバー）を切り替える。画像はentry単位ではなくturn単位で持たせる
## （_on_event_completed()参照）ため、ターンが進むたびにここで判定し直す。
func _apply_layout_mode(big: bool) -> void:
	content_row.visible = not big
	image_rect.visible = big
	if big:
		anchor_left = BIG_ANCHOR.x
		anchor_top = BIG_ANCHOR.y
		anchor_right = BIG_ANCHOR.z
		anchor_bottom = BIG_ANCHOR.w
		offset_left = 0.0
		offset_top = 0.0
		offset_right = 0.0
		offset_bottom = 0.0
		grow_horizontal = 2
		grow_vertical = 2
	else:
		anchor_left = SMALL_ANCHOR.x
		anchor_top = SMALL_ANCHOR.y
		anchor_right = SMALL_ANCHOR.z
		anchor_bottom = SMALL_ANCHOR.w
		offset_left = SMALL_OFFSET_LEFT
		offset_right = SMALL_OFFSET_RIGHT
		offset_bottom = SMALL_OFFSET_BOTTOM
		grow_horizontal = 2
		grow_vertical = 0
		_resize_panel()  # SMALL_ANCHORはtop=bottom=1.0固定なのでoffset_topを別途計算する

func _show_turn() -> void:
	var turn: Dictionary = _queue[0].turns[_turn_index]
	var image: Texture2D = turn.get("image")
	image_rect.texture = image
	_apply_layout_mode(image != null)
	var speaker_id: String = turn.get("speaker", "navi")
	var speaker: Dictionary = CustomDialogue.get_speaker(speaker_id)
	var side: String = _resolve_side(speaker_id, turn.get("side", ""), speaker.get("side", "right"))
	_slot_occupant[side] = speaker_id
	_refresh_portraits()
	speaker_name_label.text = speaker.get("name", speaker_id)
	body_label.text = _format_for_display(turn.get("text", ""))
	_apply_bubble_side(side)
	_update_close_button()

## ✕（閉じる）をターン送りにも使い回すと、まだ続きがあるのに「閉じる」アイコンを
## 押させる形になり分かりにくい（ユーザー指摘）。このボタンが押されたときに実際に
## 起きること（次のターンへ進むだけか、本当に閉じるか）に応じて見た目を変える──
## 続きがある間は「▷ 次」、本当に最後（このイベントの最終ターンかつキューにこれ以外
## 残っていない）まで来たら「✕」にする。ボタンの押下ハンドラ（_advance()）自体は
## 変更しない。
func _update_close_button() -> void:
	var has_more: bool = _turn_index + 1 < _queue[0].turns.size() or _queue.size() > 1
	close_button.text = "▷ 次" if has_more else "✕"

## 配置サイドの決定（TODO.md「第三者表示」のルール）：①ターン側の明示指定→
## ②この会話内で既にそのidが占有中のサイド→③話者レジストリのdefault_side→④"right"。
## 句点（。）ごとに改行を入れる。既存イベント本文（events.gd）の大半は単一の長文
## （句点はあっても改行が無い）で書かれており、会話の吹き出しとしては読みにくい
## （指摘：「会話ベースの書き方になっていない」）。events.gd・カスタム会話ファイル
## 側のテキストは書き換えず、表示直前にここで句点の直後へ改行を差し込む（続き行
## 機能で既に改行済みの箇所は二重改行にならないよう詰める）。
func _format_for_display(text: String) -> String:
	var formatted: String = text.replace("。", "。\n")
	while formatted.find("\n\n") != -1:
		formatted = formatted.replace("\n\n", "\n")
	return formatted.strip_edges()

func _resolve_side(speaker_id: String, explicit_side: String, default_side: String) -> String:
	if explicit_side == "left" or explicit_side == "right":
		return explicit_side
	for side in _slot_occupant:
		if _slot_occupant[side] == speaker_id:
			return side
	return default_side if (default_side == "left" or default_side == "right") else "right"

func _refresh_portraits() -> void:
	master_portrait.texture = _load_portrait(_slot_occupant.get("left", "master"))
	navi_portrait.texture = _load_portrait(_slot_occupant.get("right", "navi"))

## res://（ビルトインmaster/naviの既定ポートレート、.import済み）はload()で読む——
## Image.load()経由にすると動作はするがエクスポート後に壊れる旨の警告が出る（実機確認済み、
## custom_images.gdのコメント参照）。res://以外（カスタムキャラのuser://ポートレート、
## .import無し）はload()が失敗するため、Image.load()＋ImageTexture.create_from_image()で読む。
func _load_portrait(speaker_id: String) -> Texture2D:
	var path: String = CustomDialogue.get_speaker(speaker_id).get("portrait", "")
	if path == "":
		return null
	if path.begins_with("res://"):
		return load(path)
	var image := Image.new()
	if image.load(path) != OK:
		return null
	return ImageTexture.create_from_image(image)

## 話者が左スロットなら[Tail, Bubble]（Tailは左向き＝point_right=false）、
## 右スロットなら[Bubble, Tail]（Tailは右向き）にBubbleRowの子順を組み直す。
func _apply_bubble_side(side: String) -> void:
	tail.point_right = (side == "right")
	## point_rightはただの@exportで専用のsetterを持たないため、代入しただけでは
	## _draw()が再実行されない（サイズが変わらないmove_child()だけでは再描画が
	## 走らず、切り替え後も直前の形の三角がそのまま残って見える不具合があった）。
	## 明示的にqueue_redraw()を呼んで反映させる。
	tail.queue_redraw()
	if side == "left":
		bubble_row.move_child(tail, 0)
	else:
		bubble_row.move_child(bubble, 0)

## SMALLモード専用（_apply_layout_mode()参照、BIGモードはBIG_ANCHORの%指定だけで
## サイズが決まるためこの関数を呼ばない）。パネル高さは常にMIN_PANEL_HEIGHT固定
## （＋reward_label表示中はその分だけ）。以前はBodyラベルの折り返し済み最小高さに応じて
## 動的にoffset_topを再計算していたが、達成イベントの演出画像を大きく見せようとする過程で
## 「可変長の中身に合わせてパネルを伸ばす」設計そのものが繰り返し問題を起こした
## （詳細はgit log参照）。画像はBIGモードという別レイアウトに切り出したため、SMALLモードの
## 台詞欄は常に固定枠＋自身のScrollContainer（ScrollContent）でのスクロールだけで済む。
func _resize_panel() -> void:
	var target: float = MIN_PANEL_HEIGHT
	if reward_label.visible:
		target += reward_label.get_combined_minimum_size().y + 6.0
	offset_top = -target
