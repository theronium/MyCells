extends Node

## 「履歴年表」用のログ。イベント達成（events.gd）・暴動発生（habitation.gd riot_started）を
## 発生日（year/month/day）付きで記録する。日付そのものはorbit_map.gd（唯一の日付管理元、
## オートロードではないためここから直接参照できない）が_current_date()で都度push通知する
## 形にする（orbit_map.gd _on_event_completed_for_log()等参照）。

signal entry_added(entry: Dictionary)

## {year, month, day, category, text}の配列。categoryは"achievement"|"riot"（将来カテゴリが
## 増えてもUI側のアイコン分けだけで済むよう文字列にしてある）。日付降順ではなく発生順
## （古い→新しい）で追記するだけ──並べ替えは表示側（overlay_panel.gd）の責務にする。
var entries: Array = []

func record(year: int, month: int, day: int, category: String, text: String) -> void:
	var entry: Dictionary = {"year": year, "month": month, "day": day, "category": category, "text": text}
	entries.append(entry)
	entry_added.emit(entry)

func reset() -> void:
	entries = []

func get_save_state() -> Dictionary:
	return {"entries": entries}

func load_save_state(data: Dictionary) -> void:
	entries = data.get("entries", []).duplicate(true)
