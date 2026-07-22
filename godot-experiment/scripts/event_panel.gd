extends PanelContainer

## TODO.md「イベント実装（ウィンドウ表示）」のポップアップ側。
## 画面中央の小さいウィンドウとして、イベント開始時・達成時の両方で表示する。
## Events側は開始と達成（→次の開始）がほぼ同フレームで連続発火しうるため、
## 単純に毎回テキストを上書きすると片方が一瞬で消えて見えなくなる。
## そのためキュー化し、閉じるボタンで1件ずつ確認していく形にする。

@onready var title_label: Label = $Margin/VBox/Header/Title
@onready var close_button: Button = $Margin/VBox/Header/CloseButton
@onready var image_rect: TextureRect = $Margin/VBox/Image
@onready var body_label: Label = $Margin/VBox/Body

var _queue: Array = []  # [{title, body, image: Texture2D}]

## 通常時（テキストのみ）とcelebration_image付きイベント達成時とでパネルの大きさを
## 切り替える。offset_*は中央アンカー(0.5,0.5)からの半幅・半高（main.tscnの初期値と
## 同じ考え方）。画像はImageノードのcustom_minimum_size(480x384)＋ヘッダー・本文・
## 余白ぶんの高さが要るため、通常サイズよりだいぶ大きくする。
const NORMAL_HALF_EXTENT := Vector2(200.0, 90.0)
const CELEBRATION_HALF_EXTENT := Vector2(280.0, 280.0)

func _ready() -> void:
	close_button.pressed.connect(_advance)
	visible = false
	image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	Events.event_started.connect(_on_event_started)
	Events.event_completed.connect(_on_event_completed)
	Events.chain_completed.connect(_on_chain_completed)

	# Eventsはオートロードなので先に_ready()が走っており、最初のevent_startedは
	# 接続前に発火済み。現在アクティブなイベントを取り直して追いつく
	resync()

## ロード直後に呼ぶ。ロードで進行状況が巻き戻る／進むと、キューに溜まっていた
## 表示中のイベントは無関係になるため一旦破棄し、ロード後に実際にアクティブな
## イベントだけを取り直して表示し直す（無ければ非表示のまま）。
func resync() -> void:
	_queue.clear()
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

func _on_event_completed(event_id: String) -> void:
	var event: Dictionary = Events.get_event(event_id)
	var image_path: String = event.get("celebration_image", "")
	var image: Texture2D = load(image_path) if image_path != "" else null
	var body: String = event.get("celebration_body", "目標を達成しました。")
	_enqueue("達成：%s" % event.get("title", ""), body, image)

func _on_chain_completed() -> void:
	_enqueue("チュートリアル完了", "基本操作はここまでです。恒星系マップを自由に探索してみましょう。")

func _enqueue(title: String, body: String, image: Texture2D = null) -> void:
	_queue.append({"title": title, "body": body, "image": image})
	if not visible:
		_show_front()

func _advance() -> void:
	if not _queue.is_empty():
		_queue.pop_front()
	if _queue.is_empty():
		visible = false
	else:
		_show_front()

func _show_front() -> void:
	title_label.text = _queue[0].title
	body_label.text = _queue[0].body
	var image: Texture2D = _queue[0].get("image")
	image_rect.visible = image != null
	image_rect.texture = image
	var half_extent: Vector2 = CELEBRATION_HALF_EXTENT if image != null else NORMAL_HALF_EXTENT
	offset_left = -half_extent.x
	offset_top = -half_extent.y
	offset_right = half_extent.x
	offset_bottom = half_extent.y
	visible = true
