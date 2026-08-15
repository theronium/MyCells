extends Node

## イベントカスタム機能（配信向け）の画像版。custom_dialogue.gd（台詞側）と対になる存在で、
## user://custom_images/配下に<event_id>.<拡張子>を置くと、event_panel.gdの達成演出画像
## （celebration_image）をその天体固有の画像で上書きできる。ファイルを削除すればデフォルトの
## celebration_imageへ自動的にフォールバックする（custom_dialogue.gdと同じ「専用の元に戻す
## UIは持たない」方針）。celebration_imageを元々持たないイベントでも、ここに画像を置けば
## 新規に達成演出画像を追加できる。
##
## 単純なload()はres://配下（.import済み）を前提にしており、user://に置かれた.import無しの
## 画像（png/webp/jpg）は「Resource file not found」で失敗する（2026-08-14、実機で確認済み）。
## そのためImage.load()で直接デコードし、ImageTexture.create_from_image()でTexture2D化する。

const CUSTOM_IMAGES_DIR := "user://custom_images/"
const EXTENSIONS := ["webp", "png", "jpg", "jpeg"]

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CUSTOM_IMAGES_DIR)

## event_panel.gd用。上書きが無ければnullを返す（呼び出し側はevent.celebration_imageへの
## フォールバック判定に使う）。拡張子は複数試す（EXTENSIONSの順で最初に見つかったものを使う）。
func get_celebration_image(event_id: String) -> Texture2D:
	for ext in EXTENSIONS:
		var path: String = "%s%s.%s" % [CUSTOM_IMAGES_DIR, event_id, ext]
		if not FileAccess.file_exists(path):
			continue
		var image := Image.new()
		if image.load(path) != OK:
			continue
		return ImageTexture.create_from_image(image)
	return null
