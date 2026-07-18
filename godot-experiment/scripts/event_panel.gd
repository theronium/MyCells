extends PanelContainer

## TODO.md「イベント実装（ウィンドウ表示）」のポップアップ側。
## 画面中央の小さいウィンドウとして、イベント開始時・達成時の両方で表示する。
## Events側は開始と達成（→次の開始）がほぼ同フレームで連続発火しうるため、
## 単純に毎回テキストを上書きすると片方が一瞬で消えて見えなくなる。
## そのためキュー化し、閉じるボタンで1件ずつ確認していく形にする。

@onready var title_label: Label = $Margin/VBox/Header/Title
@onready var close_button: Button = $Margin/VBox/Header/CloseButton
@onready var body_label: Label = $Margin/VBox/Body

var _queue: Array = []  # [{title, body}]

func _ready() -> void:
	close_button.pressed.connect(_advance)
	visible = false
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
		_enqueue(active.title, active.body)

func _on_event_started(event: Dictionary) -> void:
	_enqueue(event.title, event.body)

func _on_event_completed(event_id: String) -> void:
	var event: Dictionary = Events.get_event(event_id)
	_enqueue("達成：%s" % event.get("title", ""), "目標を達成しました。")

func _on_chain_completed() -> void:
	_enqueue("チュートリアル完了", "基本操作はここまでです。恒星系マップを自由に探索してみましょう。")

func _enqueue(title: String, body: String) -> void:
	_queue.append({"title": title, "body": body})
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
	visible = true
