# イベントカスタム機能（配信向け）

`events/` 以下に、ゲーム内の各イベント用のサンプルフォルダ（`<イベントID>_sample`）が
用意されています。ここを編集すると、そのイベントの台詞・達成演出画像を差し替えられます。
`characters_sample/` は、会話に登場させられるカスタムキャラクター（ポートレート画像＋
名前）を登録するためのサンプルです。`events.gd`本体は書き換えません。

## 使い方（イベントの台詞・達成演出画像）

1. カスタムしたいイベントの `<イベントID>_sample` フォルダをコピーし、コピーしたフォルダ名
   から `_sample` を取る（例：`moon_09_send_migrants_sample` → `moon_09_send_migrants`）
2. コピーしたフォルダの中身を編集する
   - `dialogue.txt`：台詞（書式はファイル内のコメントを参照）
   - `image.webp`：達成演出画像（画像サンプルが同梱されているイベントのみ。無いイベントに
     追加したい場合は、任意の`image.webp`/`image.png`/`image.jpg`/`image.jpeg`を置けば新規に
     達成演出画像を追加できる）
3. `godot-experiment/apply_custom_events.bat` を実行する（`_sample`が付いていないフォルダの
   中身が、ゲームが実際に読み込む場所へコピーされる）
4. ゲームを再起動すると反映される

## 使い方（カスタムキャラクター）

`master`（主人）・`navi`（ナビ）以外にも、会話に登場するキャラクターを追加できる。

1. `characters_sample` フォルダをコピーし、`characters` にリネームする（`_sample`を外す）
2. `characters/speakers.txt` を編集し、使いたいキャラクターの`@speaker`行だけ残す（書式は
   ファイル内のコメントを参照）。`characters/portraits/` にはすぐ使えるサンプル画像
   （16キャラクター × バストアップ／デフォルメ全身の2種）が同梱されている。差し替えたい
   場合は同じフォルダに任意の画像を置き、`speakers.txt`側のportraitパスを合わせる
3. 各イベントの`dialogue.txt`側で、`speaker:`欄に`speakers.txt`で宣言したidを書けば
   その会話にそのキャラクターとして登場する
4. `godot-experiment/apply_custom_events.bat` を実行する
5. ゲームを再起動すると反映される

## 元に戻すには

`godot-experiment/clear_custom_events.bat` を使う。

- 特定の1件だけ戻したい：`clear_custom_events.bat <イベントID>`（例：
  `clear_custom_events.bat moon_09_send_migrants`）を実行する。確認無しで即座に
  そのイベントだけ元に戻る
- カスタムキャラクターだけ戻したい：`clear_custom_events.bat characters` を実行する
  （`speakers.txt`とポートレート画像をまとめてクリア。確認無し）
- 全部まとめて戻したい：引数無しで`clear_custom_events.bat`を実行する（確認あり。
  イベントの台詞・画像・カスタムキャラクターを全てクリアする）

どちらも実際に反映されている場所（ゲームのセーブデータ置き場）だけをクリアするもので、
`custom/events/`側のフォルダ（`_sample`・コピーして作った方の両方）には触れない。
コピーして作ったフォルダ（`_sample`が付いていない方）自体を削除したい場合は、
上記でクリアした後に手動でフォルダごと削除する（`apply_custom_events.bat`を実行し直すだけ
では、既にコピー済みの反映は消えない点に注意）。

## 反映先を直接見るには

`godot-experiment/open_custom_events.bat` を実行すると、Godotの実際のセーブデータ置き場
（`%APPDATA%\Godot\app_userdata\MyCells Godot Experiment\`）の中の`custom_dialogue`・
`custom_images`フォルダをエクスプローラーで開く。反映（apply）がうまくいっているかを
直接確認したいときや、手動でファイルを消したいときに使う。

## 仕組み

`apply_custom_events.bat`は、このフォルダの中身を上記のセーブデータ置き場へコピーするだけの
単純なツール。コピー先はゲーム本体（`res://`側、実行ファイルに固められる領域）ではないため、
実行ファイルを配布した後でも書き換えられる。ゲーム側は起動時に`custom_dialogue`（台詞）・
`custom_images`（画像）の2つのフォルダを毎回スキャンして上書き適用する。
