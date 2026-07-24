extends PanelContainer

## TODO.md「イベント実装（ウィンドウ表示）」のポップアップ側。
## 画面中央の小さいウィンドウとして、イベント開始時・達成時の両方で表示する。
## Events側は開始と達成（→次の開始）がほぼ同フレームで連続発火しうるため、
## 単純に毎回テキストを上書きすると片方が一瞬で消えて見えなくなる。
## そのためキュー化し、閉じるボタンで1件ずつ確認していく形にする。

## main.gdのイベント一覧メニューボタンに未確認バッジを出すための通知（未処理の
## キュー件数）。「イベント一覧に未確認数を表示させて光らせる」という要望への対応。
signal queue_changed(count: int)

@onready var title_label: Label = $Margin/VBox/Header/Title
@onready var close_button: Button = $Margin/VBox/Header/CloseButton
@onready var scroll_content: ScrollContainer = $Margin/VBox/ScrollContent
@onready var scroll_vbox: VBoxContainer = $Margin/VBox/ScrollContent/ScrollVBox
@onready var image_rect: TextureRect = $Margin/VBox/ScrollContent/ScrollVBox/Image
@onready var body_label: Label = $Margin/VBox/ScrollContent/ScrollVBox/Body

var _queue: Array = []  # [{title, body, image: Texture2D}]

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
		_enqueue(active.title, _event_body_with_reward(active))

## rewardは目標の「開始」と同時に付与される（events.gdファイル冒頭コメント参照）ため、
## ここで本文に付記する。resync()（ロード直後の再表示）でも同じ関数を使うが、
## Economy.grant()自体はEvents._rewarded側のガードで初回のみに保たれる──ここは
## あくまで表示用で、呼ぶたびに再付与されるわけではない。
func _event_body_with_reward(event: Dictionary) -> String:
	var body_text: String = event.body
	var reward: Dictionary = event.get("reward", {})
	if not reward.is_empty():
		var parts: Array = ["⚡+%d EU" % int(reward.get("eu", 0.0))]
		if float(reward.get("metal", 0.0)) > 0.0:
			parts.append("⛏️+%d" % int(reward.get("metal", 0.0)))
		if float(reward.get("rare_metal", 0.0)) > 0.0:
			parts.append("💎+%d" % int(reward.get("rare_metal", 0.0)))
		body_text += "\n\n開始時に付与：%s" % "・".join(PackedStringArray(parts))
	return body_text

func _on_event_started(event: Dictionary) -> void:
	_enqueue(event.title, _event_body_with_reward(event))

## Events.event_became_reachable用：_active_idに選ばれず背景で進行中になっただけの
## イベント（mars_06_terraform_complete等）も、一度は必ずウィンドウで知らせる。
func _on_event_became_reachable(event: Dictionary) -> void:
	_enqueue(event.title, _event_body_with_reward(event))

## overlay_panel.gd「イベント一覧」用：一覧の項目をクリックしたときに、そのイベントの
## 本文をもう一度ウィンドウ表示する。達成演出（celebration_image/body）は完了通知
## 専用の演出なのでここでは使わない──「読み返したい」という単純な再表示要求のため、
## 通常表示（_event_body_with_reward()、reward付記込み）のまま出す。
func show_event(event_id: String) -> void:
	var event: Dictionary = Events.get_event(event_id)
	if event.is_empty():
		return
	_enqueue(event.title, _event_body_with_reward(event))

func _on_event_completed(event_id: String) -> void:
	var event: Dictionary = Events.get_event(event_id)
	var image_path: String = event.get("celebration_image", "")
	var image: Texture2D = load(image_path) if image_path != "" else null
	var body: String = event.get("celebration_body", "目標を達成しました。")
	_enqueue("達成：%s" % event.get("title", ""), body, image)

## Habitation.riot_started用：暴動発生の瞬間に通知する（design/habitation.md「暴動
## イベント」）。detail_panel.gdの警告表示は該当天体を開いていないと気付けない、という
## 指摘への対応。RIOT_REASON_TEXTで「何が起きたか」、RIOT_GUIDANCE_TEXTで「どうすれば
## よいか」を続けて表示する。
func _on_riot_started(body_id: String, reason: String) -> void:
	var body_name: String = Bodies.find_body(body_id).get("name", body_id)
	var headline: String = String(Habitation.RIOT_REASON_TEXT.get(reason, "")) % body_name
	var guidance: String = String(Habitation.RIOT_GUIDANCE_TEXT.get(reason, ""))
	_enqueue("暴動発生：%s" % body_name, "%s\n\n%s" % [headline, guidance])

func _on_chain_completed() -> void:
	_enqueue("チュートリアル完了", "基本操作はここまでです。恒星系マップを自由に探索してみましょう。")

func _enqueue(title: String, body: String, image: Texture2D = null) -> void:
	_queue.append({"title": title, "body": body, "image": image})
	queue_changed.emit(_queue.size())
	if not visible:
		_show_front()

func _advance() -> void:
	if not _queue.is_empty():
		_queue.pop_front()
	queue_changed.emit(_queue.size())
	if _queue.is_empty():
		visible = false
	else:
		_show_front()

## ScrollContainerは既定では中身の高さを自分の最小サイズに伝えないため（overlay_panel.gd
## _show_tech_detail()と同じ罠）、中身（ScrollVBox）の自然な高さを都度測ってScrollContentの
## custom_minimum_size.yに明示反映してから、パネル自身の最小サイズ（＝offset_*に使う半幅・
## 半高）を取り直す。長文イベント（venus_07等）が固定サイズの箱から溢れて画面外まで
## はみ出していた実機不具合を修正。celebration_image付きの達成演出も同じ計算式で
## 自然にサイズが決まるため、以前あった専用定数（NORMAL/CELEBRATION_HALF_EXTENT）は不要になった。
func _show_front() -> void:
	title_label.text = _queue[0].title
	body_label.text = _queue[0].body
	var image: Texture2D = _queue[0].get("image")
	image_rect.visible = image != null
	image_rect.texture = image

	var natural_height: float = scroll_vbox.get_combined_minimum_size().y
	# ヘッダー・余白ぶんの概算を差し引いた上限。get_viewport_rect()はウィンドウ生成前・
	# ヘッドレス実行時などに小さすぎる値を返すことがあるため、下限を設けて負値や
	# 極端に小さいサイズにならないようにする。
	var max_scroll_height: float = max(get_viewport_rect().size.y * 0.85 - 100.0, 200.0)
	scroll_content.custom_minimum_size.y = min(natural_height, max_scroll_height)

	var half_extent: Vector2 = get_combined_minimum_size() * 0.5
	offset_left = -half_extent.x
	offset_top = -half_extent.y
	offset_right = half_extent.x
	offset_bottom = half_extent.y
	visible = true
