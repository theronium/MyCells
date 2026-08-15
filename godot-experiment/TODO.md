# TODO

`godot-experiment` プロトタイプの今後の予定。design/ドキュメントの構想のうち、
まだ実装していない・部分実装のものをここに残す。**既存システム（Bodies/Colonies/
Economy/Missions）の拡張のみ**を対象とする。今のプロトタイプに影響先が無い
新規システムの構想は[RC.md](RC.md)（候補止まり）を参照。実装中に実際に踏んだ
不具合とその対策は[PITFALLS.md](PITFALLS.md)にまとめてある──**同じパターンを
書く前に一度目を通すこと**。

## 他の天体もテラフォーミングを実行 ── 火星・水星に拡張済み

`purpose == "改"`（テラフォーミング進行中）は金星（初期データから進行中）に加え、
火星（`e2f8f56`）・水星（2026-08-12、ユーザー指摘：水星のイベント文言が案内する
「テラフォーミングで待つ」選択肢が実際には機能していなかったため）の3天体に拡張済み。
`Bodies.apply_terraform_progress()` / `ATMOSPHERE_TARGETS`の`target_axes`は
`atmosphere_type`さえ設定されていれば任意の天体で動く汎用実装のため、拡張自体は
`bodies.gd`のpurposeフィールド変更のみで済んでいる。

「金星のような最初から進行中ではなく、プレイヤーが派遣した瞬間からゼロ%スタートする
ケースのUI導線」も解決済み：`Colonies.terraform_started`シグナル（`_advance_terraform()`
がterraform_progressの0→超過遷移を検知して発火）を`event_panel.gd`（発生瞬間のポップアップ、
`Habitation.riot_started`と同型）・`orbit_map.gd`（`HistoryLog`への記録、category="terraform"）
の両方に接続した。

残っているのは：

- `purpose = "改"`をプレイヤー操作でいつ・どうやって設定するか
  （現状は初期データに固定で書いてあるだけ。派遣時に選べる、等の検討が必要）

## 組成・資源の変遷グラフ

天体ごとの軸影響値（特に酸性等、テラフォーミングで変化する値）や、
EU/金属/レアメタルの総量が時間とともにどう変わってきたかをグラフ表示したい。

- 現状は「現在値」しか保持していないため、月次スナップショットを蓄積する
  仕組みが必要（`Economy`/`Colonies`のmonthly_tick()に履歴バッファを追加するか、
  新規の履歴専用オートロードを作るか）
- 表示側はGodotに既製のチャートUIが無いため、`orbit_map.gd`/`planet_dot.gd`と
  同様に`_draw()`で折れ線を自前描画するか、`Line2D`を使う簡易実装になりそう
- どの粒度で貯めるか（天体ごと全部だと肥大化するため、選択中の天体のみ・
  直近Nヶ月分のみ、等の制限が要検討）

## イベント実装（ウィンドウ表示）── 条件達成型は実装済み

`data/events.gd`（`Events`オートロード）に、条件達成型イベントを一本道チェーンとして
実装済み。各イベントは`{id, title, body, requires, check}`を持ち、`requires`で前段の
イベント完了をフラグ管理する（空文字なら開始条件なし＝自動開始）。`check`は現在の
ゲーム状態を見るCallable。`main.gd`が`Missions.mission_completed`のたびに
`Events.check_progress()`を呼び、達成判定→次イベント開始を行う。`event_panel.gd`が
画面下中央にポップアップ表示し、HUDにも現在の目標を常時表示する。

最初のコンテンツとしてチュートリアル3段階（地球トロヤ群を調べる→菌を送る→
資源産出天体に代謝株を送る）を実装。
design/events.mdの残り2種は未実装のまま：

- **突発型**：条件に関係なく、低確率で毎月抽選（events.md「危機系イベント」等）。
  `Events.CHAIN`とは別の抽選プールが必要（`Colonies.monthly_tick()`と同じ
  タイミングでの判定になりそう）
- **条件達成後突発型**：条件を満たしてアンロックされたイベントプールから、
  以後低確率で抽選（research.mdの「解放イベント」＝文明の遺産発見等に近い形）
- 現状のCHAINは「1本道の直列」専用（各イベントの`requires`は1つのみ）。
  分岐・並行進行が必要になったら`requires`を配列化する等の拡張が要る

## 惑星連盟と通信ネットワーク（通信中継施設の実装）── 実装済み

詳細設計：[design/habitation.md](../design/habitation.md)「惑星連盟と通信ネットワーク」。

新規オートロード`Federation`（`data/federation.gd`）を追加し、`habitation.gd`の通信中継施設
（`comm_relay`）にようやく実際の効果を持たせた（それまでは建設コスト・維持費だけの
スタブだった）。

- 月・火星・金星3天体の人口 > 0を`events.gd`の新規イベント`federation_00_formed`が判定し、
  達成時に`Events.event_completed`シグナル経由で`Federation.formed = true`にする
  （requiresはmoon_09_send_migrantsのみ。火星・金星の移民自体は専用チュートリアル
  ステップが無く、既存のHabitation自由操作を経由してプレイヤーが自発的に到達する前提）
- 連盟状態値`Federation.trust`（0〜100、信頼度）。天体単位の政情値（`zone.stability`）とは
  別軸で、`trust_changed`シグナル経由でHUDの🤝ラベル（連盟発足前は非表示）に反映
- `Federation.has_comm_coverage(body_id)`／`has_inner_relay()`：`Bodies.is_beyond_snow_line()`
  を再利用し、スノーライン以内はどこか1箇所の中継施設で全域カバー、以遠は天体ごとに
  個別の中継施設が必要と判定
- 非カバー天体への政情値マイナス補正は`Habitation.monthly_tick()`側に実装（新規
  メカニクスを作らず、既存の政情値低下パターンにそのまま乗せた）。信頼度自体も
  非カバー天体が1つでもあれば毎月減少、無ければ回復する
- 新規イベント`federation_01_relay_network`（地球トロヤ群等スノーライン以内への
  中継施設1つ設置を促すチュートリアル。target_idは"earth_trojans"だが、checkは
  スノーライン以内のどこでも可）

残っているもの：

- 信頼度・非カバー時ペナルティの数値バランスは初期案の仮値（`TRUST_PENALTY_PER_UNCOVERED`
  ＝5.0/月、`TRUST_RECOVERY`＝2.0/月、`UNCOVERED_ZONE_STABILITY_PENALTY`＝3.0/月）。
  実プレイでの調整が必要
- 信頼度が下がった場合の具体的な追加効果（「海賊行為の活発化」の中身）は、現状は
  政情値低下→events.md「危機系イベント」の発火率上昇という間接効果止まり。信頼度
  そのものが閾値を下回った場合の専用イベント・ペナルティは未設計
- HUDの🤝ラベル以外の専用UI（連盟の詳細画面、非カバー天体一覧等）は無し

## 技術ツリー（宇宙特有技術ブランチ）── 最小実装のみ

`data/research.gd`（`Research`オートロード）を新規追加し、スタブ表示だった技術ツリーに
最初の1ノード「短距離ワープドライブ"warp_short"」を実装。research.md本体が想定する
研究蓄積システム（複数の発生源から蓄積し閾値でアンロック）は本格実装せず、まずは
調査・派遣と同じくEUを直接消費して開発する単純な形にした。

用語はレベル制（`levels: tech_id -> int`、Lv0＝未開発）：「アンロック」＝前提技術
（`requires`）のレベル条件を満たし開発に着手できる状態、「開発」＝実際にLv0→Lv1等、
1段階レベルを上げる行動そのもの（`Research.develop()`）。ワープドライブは`requires`が
空のため最初からアンロック状態にあり、開発（Lv0→Lv1）だけがコストを要する。
効果は`Missions.calc_travel_days()`の軌道差分項に倍率をかける形（`travel_time_multiplier()`、
現在のレベルのlevels[]エントリを持つ技術を全て掛け合わせる設計）。セーブデータにも対応済み。
見た目（技術ごとの個別アイコン、さやと豆型のレベルバー）は後回しで、現状はテキストのみ。

未実装のまま残っているもの：

- research.md本体の研究蓄積システム（クロノスフィア内観察・継続コスト型操作の副産物・
  危機イベント生存・異系統接触、という4つの発生源からの蓄積と閾値アンロック）
- 菌種ブランチ（species.mdの進化種）・テラフォーミングブランチ・通信インフラブランチ・
  音響共鳴ブランチは未着手。今回追加したのは「宇宙特有技術」ブランチの1ノードのみ
- 「菌強化"fungal_reinforce"」を実装（Lv1: 耐性×1.15／Lv2: ×1.3／Lv3: ×1.45＋
  スノーライン以遠の天体に追加×1.4）。`Compat.total_compatibility()`が
  `Research.resistance_multiplier()`を耐性値に掛け、`Compat.effective_compatibility()`が
  `Bodies.is_beyond_snow_line(body)`のときだけ`Research.snow_line_bonus_multiplier()`を
  追加で掛ける。`Bodies.SNOW_LINE_RADIUS`はorbit_map.gdの描画とCompatの判定が
  共有するため、UI側ではなくデータ層（`bodies.gd`）に置いた
  （`get_orbit_radius()`を新設、衛星はhost_id経由で親天体の軌道半径に解決する）
- 残るユーザー提案ノード「菌開発」（species.mdの進化種から選んで解放）は未実装。
  クロノスフィア（天体の「エリア」分割が前提）・コスモシェル／シェルマイセリウム
  （メガストラクチャー＝建造物の維持コストモデルが前提）は現状のデータモデルに無い
  概念が前提のためRC.mdの候補として扱う
- 技術ごとの個別アイコン・さやと豆型のレベルバーUI
- 解放イベント（文明の遺産発見・意思存在との遭遇）による研究蓄積を経由しない直接アンロック

## イベントウィンドウの会話化（ナビ・主人）── 案bの基盤アーキテクチャは実装済み、本編は未着手

`event_panel.gd`／`main.tscn`のEventPanelを、画面下部ドッキングのADV風バーに変更済み
（主人・ナビの2ポートレート＋吹き出し、`speech_tail.gd`で吹き出しに三角ポインタ）。

案b着手前にユーザーと詰めた5つの検討事項（2026-08-09）を踏まえ、以下のアーキテクチャを
実装済み（2026-08-10）：

- **ターン配列化**：`event_panel.gd`の`_queue`（`{title, body, image}`）を
  `{title, turns: Array[{speaker, text, side?}], image, reward}`に拡張し、キューの
  先頭を「1件のイベント表示」、内部の`_turn_index`で「その中の1ターン」を管理する
  （閉じるボタンは残りターンがあれば1ターン進め、無ければ次のイベントへ）。
  `event.dialogue`が無い既存イベント（現状の全約30件）は`event.body`をナビ単独の
  1ターン配列に自動変換する後方互換パスに乗るため、**見た目は今まで通り変わらない**。
- **話者レジストリと2スロット表示**：`master`/`navi`をビルトインとする話者レジストリ
  （`{id: {name, portrait, side}}`、`CustomDialogue.get_speaker()`）を新設。
  `MasterPortrait`/`NaviPortrait`（ノード名はそのまま、実際は左右スロットとして汎用化）は
  現在の話者に応じてtextureを切り替え、吹き出し（`NaviBubble`）とTailも1組だけ持ち、
  話者の配置サイドに応じて`BubbleRow`内の子順と`Tail.point_right`を切り替える
  （左右分の吹き出しを二重に持たない設計にした）。配置サイドの決定順は
  「①ターンの明示指定→②この会話内で既に占有中のサイド→③話者レジストリの
  デフォルト→④"right"」で、ユーザーが決めたルールそのまま。
- **長文の自動拡大**：`event_panel.gd`の`_resize_panel()`が、Bodyラベルの
  `get_combined_minimum_size().y`（`overlay_panel.gd`の`_show_tech_detail()`と同じ
  手法）を測り、`offset_top`を`clamp(必要高さ, 240px, 画面高の60%)`で組み直す
  （`offset_bottom`は常に-20のままなので下部ドッキングの位置自体は変わらない。
  上限を超えた分はScrollContainerのスクロールにそのまま任せる）。
- **カスタム会話ファイル**：新規オートロード`CustomDialogue`（`data/custom_dialogue.gd`）が
  `user://custom_dialogue/`配下の`.txt`を起動時にスキャンし、`@event_id`で区切った
  `speaker[@side]: text`形式（行頭インデントの続き行＝直前ターンへの改行付き追記）を
  パースする。`@speaker id name=... portrait=... side=...`宣言でキャラを登録
  （`master`/`navi`という予約idを使えば既存キャラの見た目を上書き＝入れ替え、
  それ以外の新規idなら追加キャラクターになる──同じ宣言の仕組みで両立）。
  `event_panel.gd`は`CustomDialogue.get_dialogue(event.id)`を最優先で使い、無ければ
  デフォルトにフォールバックする。ファイルを削除すれば自動的にデフォルトに戻る。
- **報酬情報の分離**：`Events.format_reward()`に書式を切り出し、`event_panel.gd`は
  本文と別枠の`RewardLabel`に、`overlay_panel.gd`の`show_events()`も同じ書式で
  一覧に表示するようにした（吹き出し本文には含めない）。

動作確認：ヘッドレス実行でパース・スクリプトエラー無しを確認済み。`user://custom_dialogue/
tutorial_01_dispatch_metabolism.txt`にmaster/naviの掛け合い＋第三者話者（`elder`、
`@speaker`宣言のみでside未指定）を含むテストファイルを置き、パーサが期待通りのターン配列
（続き行の改行付き結合含む）を生成することも確認済み。**見た目（吹き出しの向き・
自動拡大の実際のサイズ感・第三者が右スロットに入る様子）はヘッドレスでは検証できないため
未確認**──実機でこのテストファイルを見ながら確認してほしい（`godot-experiment/run.bat`で
起動し、チュートリアル最初のイベントを開く）。

残っているもの：

- **案bの本編（未着手）**：`events.gd`の既存約30イベントは今回自動変換パスに乗っただけで、
  実際の主人・ナビの掛け合いには書き起こされていない。段階的に進める方針は変わらず
  （まずチュートリアル部分＝tutorial_01〜moon_09だけ）、`event.dialogue`配列を直接
  書くか、上記のカスタム会話ファイル形式で試験的に書いてみるかは要検討。
- 吹き出しの配色（現状は全話者共通の1色）は今回のスコープ外。主人・第三者ごとに
  変えるかは案bの本編と合わせて検討。
- `_resize_panel()`のchrome（ヘッダー・ポートレート名等の余白）は厳密な計測ではなく
  概算値。実機で見た目がずれていたら数値調整が必要。

## イベントカスタム機能の補助（実装済み、ユーザー提案）

配信向けに、非技術者でも台詞・達成演出画像を差し替えられるようにしたいという提案
（2026-08-14）。台詞側は`custom_dialogue.gd`（`user://custom_dialogue/`）で既に実装済み
だったが、（a）フォーマットを手書きする前提でハードルが高い、（b）達成演出画像
（`celebration_image`）には上書き機構が無い、という2点が残っていた。

- `data/custom_images.gd`を新設（`CustomImages`オートロード）。`custom_dialogue.gd`の
  画像版で、`user://custom_images/<event_id>.<webp|png|jpg|jpeg>`があれば
  `event_panel.gd`の達成演出画像を上書きする。ファイルを削除すればデフォルトへ
  自動フォールバックする（`custom_dialogue.gd`と同じ方針）。`celebration_image`を
  元々持たないイベントでも新規に達成演出画像を追加できる
  - 単純な`load()`はres://（.import済み）前提で、user://に置いた.import無し画像は
    `Resource file not found`で失敗すると実機確認済み。`Image.load()`で直接デコードし
    `ImageTexture.create_from_image()`でTexture2D化する経路を使う
- `event_panel.gd`の`_on_event_completed()`は`CustomImages.get_celebration_image()`を
  優先し、無ければ`event.celebration_image`にフォールバックする
- `godot-experiment/custom/events/<event_id>_sample/`に、events.gdの全37イベント分の
  サンプルフォルダを生成済み（`dialogue.txt`、`celebration_image`を持つ2件
  `moon_09_send_migrants`・`federation_00_formed`のみ実際の画像を複製した`image.webp`も
  同梱）。各`dialogue.txt`には書式説明と編集手順をコメントで埋め込み済み
- `godot-experiment/apply_custom_events.bat`（英語のみ。cmd.exeのコードページ問題で
  日本語を書かない方針——PITFALLS.md #14参照）が、`custom/events/`配下の`_sample`が付いて
  いないフォルダを`user://custom_dialogue/`・`user://custom_images/`へコピーする。
  コピー先はGodotのuser://実体（`%APPDATA%\Godot\app_userdata\MyCells Godot
  Experiment\`）に直接依存するため、`config/name`が変わると要追従。既存ファイルを
  上書きするだけで、ソース側フォルダが無くなった分の削除（プルーニング）はしない
  （誤って意図しないファイルまで消さないための安全側の設計）
- `godot-experiment/clear_custom_events.bat`（ユーザー提案2026-08-15、追加実装）を新設。
  `apply_custom_events.bat`は上記の通り削除を行わないため、「反映を戻す」には専用の
  クリアツールが要ることが分かった。引数無しなら確認を挟んで`custom_dialogue/`の`*.txt`・
  `custom_images/`の対応拡張子を全クリア、`clear_custom_events.bat <event_id>`のように
  イベントID引数を渡せば確認無しでそのイベント1件だけクリアする（`.bak`等クリア対象外の
  ファイルは触らない）
- `godot-experiment/open_custom_events.bat`（ユーザー提案2026-08-15、追加実装。初回は
  `custom/events/`側を開く実装で作ったが、「反映する側＝`user://`側を開きたい」という
  訂正を受けて作り直した）を新設。`user://custom_dialogue/`・`user://custom_images/`
  （`%APPDATA%\Godot\app_userdata\MyCells Godot Experiment\`配下、無ければ作成してから）
  の2つをエクスプローラーで開く。反映（apply）が実際にできているかの確認や、手動での
  ファイル削除に使う
- `custom/README.md`に使い方（コピー→`_sample`を外す→編集→bat実行→再起動）と、元に
  戻す手順（`clear_custom_events.bat`、全体／1件指定の両方）、反映先を直接見る手順
  （`open_custom_events.bat`）を記載
- `.gitignore`に`godot-experiment/custom/events/*/`を除外・`*_sample/`のみ再許可する
  パターンを追加。配信者が実際に作る「有効化フォルダ」（`_sample`無し）が誤ってコミット
  されないようにする
- 実機確認：`moon_09_send_migrants_sample`・`tutorial_01_dispatch_metabolism_sample`を
  コピーして`_sample`を外し、`apply_custom_events.bat`実行→両イベント分が
  `user://custom_dialogue/`・`user://custom_images/`へコピーされること、ヘッドレスで
  `CustomDialogue.get_dialogue()`・`CustomImages.get_celebration_image()`がそれぞれ
  正しく取得できること、上書きの無いイベントでは`null`が返ることを確認済み。続けて
  `clear_custom_events.bat tutorial_01_dispatch_metabolism`で該当1件のみクリアされ
  （既存の`.bak`ファイルや他イベントは無傷）、引数無し実行（確認プロンプトに`y`）で
  残り全件クリアされることも確認済み。`open_custom_events.bat`実行→
  `custom_dialogue`・`custom_images`の2ウィンドウがエクスプローラーで開くことを確認済み
  （テスト後、生成物・有効化フォルダは削除済み）

### カスタムキャラクター登録サンプルの追加（ユーザー提案2026-08-15）

master/navi以外の第三者話者を登録する`@speaker`の書式自体は元々あったが、実際に使える
サンプル（画像・書き方の実例）が無く「設定方法が無い」状態だった。`sandbox/`のChatGPT生成
キャラクターシート（`ChatGPT_chara2_1〜4.png`、各1536×可変高さ・8列グリッド、1〜2行目が
バストアップ、3〜4行目が同キャラのデフォルメ全身版）から16キャラクター分・32画像を
切り出してサンプル化した。

- `godot-experiment/custom/characters_sample/portraits/`に32枚（`<キャラ名>_bust.png`／
  `<キャラ名>_chibi.png`）を配置。列幅192px固定（`chara_cells2/`の既存分割と同じグリッド
  基準）で機械的に切り出し、境界のズレが無いことを目視確認済み
- `godot-experiment/custom/characters_sample/speakers.txt`に、書式説明＋`@speaker`宣言の
  実例（`elder_captain`・`pirate_redhead`の2件、portraitパスは適用後の実際の置き場である
  `user://custom_dialogue/portraits/...`を指す）を用意
- **バグ修正**：`event_panel.gd`の`_load_portrait()`は単純な`load()`を使っていたため、
  カスタムキャラのuser://ポートレート（.import無し）は`custom_images.gd`と同じ理由で
  読み込みに失敗していた（実機確認済み、`portrait=res://...`のビルトインmaster/naviだけ
  たまたま動いていた）。`res://`はexport後も壊れないよう従来通り`load()`のまま、それ以外は
  `Image.load()`＋`ImageTexture.create_from_image()`に分岐する形に修正
- `apply_custom_events.bat`は`custom/characters/`（`characters_sample/`をコピー→
  `_sample`を外したもの）があれば、`speakers.txt`を`user://custom_dialogue/
  _custom_characters.txt`へ、`portraits/`の中身を`user://custom_dialogue/portraits/`へ
  コピーする。イベントの中身をechoする行で`(...)`が`if`ブロックの丸括弧と衝突し
  テキストが欠けるバグを実機で発見・修正（`(speakers.txt)`→`- speakers.txt`に変更。
  `.bat`内で丸括弧を含む文字列をechoする際は要注意——PITFALLS.md行き候補）
- `clear_custom_events.bat`に`characters`引数を追加。`_custom_characters.txt`と
  `portraits/`の中身をクリアする。引数無しの全クリアにも同様に組み込み済み
- `.gitignore`に`godot-experiment/custom/characters/`を追加（`characters_sample/`は
  文字列が異なるため無条件で対象外、`events/`側のような否定パターンは不要）
- `custom/README.md`にカスタムキャラクターの使い方・元に戻す手順を追記
- 実機確認：`characters_sample`をコピーして`characters`にリネームし、
  `apply_custom_events.bat`実行→`_custom_characters.txt`・`portraits/`32枚が
  正しい場所へコピーされること、ヘッドレスで`CustomDialogue.get_speaker("elder_captain")`
  が正しい名前・portraitパスを返すこと、`_load_portrait()`と同じロジック
  （`Image.load()`＋`ImageTexture.create_from_image()`）でそのポートレートが実際に
  デコードできること（192×274）、未知の話者idはnavi設定にフォールバックすることを確認。
  続けて`clear_custom_events.bat characters`で該当分のみクリアされること、引数無しの
  全クリアでもカスタムキャラ分が一緒にクリアされることを確認済み（テスト後、生成物・
  有効化フォルダは削除済み）

## トロフィー的リソースシンクとユーザー素材の追加（ユーザーからの提案、要検討）

資源が余ること自体は許容するが、ゲームバランスに影響しない消費先が欲しいという
提案。実装するかは要相談、優先度・詳細設計は未着手。

- **トロフィー的な技術ツリー・専用品**：バランスに関係しない資源シンクとして、
  達成すると見た目や演出が増える系の技術ツリー・専用アイテムを検討。交易品開発の
  ような案は銀河マップ実装後になりそうなので、当面は下記のBGM・アイコン・
  画像まわりが現実的な第一弾候補
- **BGM・アイコン・画像のアンロック要素**：「曲を完成させるとBGMが増える」
  「アイコンを選べる（現状アイコン選択UI自体が無いので新規実装が必要）」
  「ユーザー画像・ナビ画像で選べる画像を増やす」等。BGM選曲機能（`music.gd`、
  3曲から選択可）は実装済みだが、現状は最初から3曲とも選べる状態で「アンロック」
  の概念はまだ無い
- **実績解除・ショップ機能（要検討）**：上記のアンロック要素は、ニューゲームで
  やり直しても一度解放したものは使い続けたい、という性質のもの。セーブデータ
  （`save_system.gd`）とは別の「ユーザー情報」として自動登録される実績・ショップ
  システムが必要になる。BGM選曲・音量が`user://settings.cfg`（セーブデータと
  独立、ニューゲームをまたいで保持）に永続化されている仕組みがそのまま土台に
  使えそう（例：`unlocked_bgm`のような配列を同じファイルに追加する等）。実績の
  発火条件（何を達成したらアンロックか）は未設計
- **メガストラクチャーは対象外**：上記の恒久アンロックとは切り分け、コスモシェル等の
  メガストラクチャーは今まで通り天体ごと・プレイごとに毎回建造するコストのままで
  良いという方針

## BGM・画像のユーザー取り込み（追加専用フォルダ、ユーザーからの提案、要検討）

自分で用意したBGM・画像を追加、または既存素材と入れ替えられるようにしたいという
提案。実装するかは要相談、優先度・詳細設計は未着手。

- 追加専用フォルダに音声・画像ファイルを置くと、選曲・選択肢の一覧に自動的に
  増える形を想定。`res://`はエクスポート時に固定されるため、`user://`配下の
  フォルダ（例：`user://custom_bgm/`）を起動時にスキャンする方式が候補
- 現状の`music.gd`は`TRACKS`配列に`preload()`で3曲を静的に埋め込む方式のため、
  ユーザー提供曲を動的に読み込むには`load()`＋`DirAccess`でのフォルダ走査に
  作り替える必要がある（プリロードとは別の仕組みになる）
- 「元のファイルはバイナリにしても良いように、別フォルダ扱い」との要望通り、
  同梱の既存素材（`godot-experiment/audio/`・`images/`）とユーザー追加分の
  フォルダは分離して扱う想定（同梱素材を将来的に`.pck`等でバイナリ化しても、
  ユーザー追加フォルダ側の仕組みには影響しない切り分け）

## 提案（Stellaris風の機能・要検討）

ユーザーから聞かれて追加した候補。実装するかは要相談。

- **天体一覧リスト**：design/ui.md「3. 天体一覧リスト」に設計済みだが未実装。
  Stellarisの惑星リストに相当。複数天体をソート可能な表で比較できると、
  詳細パネル（1天体ずつ）を補完できる
- **通知ログ／アラート一覧**：Stellarisの通知フィード相当。イベント実装（上記）と
  相性が良く、「見逃したイベント・警告を後から確認できる」導線として一緒に
  検討すると良さそう
- **政策・継続的な運用方針の切り替え**：gameloop.md①スフィア投入の「潤沢/飢餓/
  競合/特異/混合」は初回一括設定だが、Stellarisの勅令（Edicts）のように
  ゲーム中でも方針を切り替えられると、中盤以降の意思決定に幅が出る
- **エンドゲーム危機**：events.md「危機系イベント」を終盤に大規模化させる形。
  Stellarisの「危機」相当。優先度は低め（まず通常ループの完成度を上げる方が先）

## 早期経済バランスの改善案（ユーザーからの提案、要検討）

移民直後の資金不足（habitation.md「移民の黒字条件」参照）をきっかけに出た、
早期〜中盤の収入構造そのものに関する提案。実装するかは要相談、優先度・詳細設計は未着手。

- **天体の収入構造そのものの見直し**：現状「全ての菌を送るほど収入が増える」という
  単純な構造になっているが、この設計で良いか自体が保留事項。他の提案（下記）を
  検討する前提として、まずここの方針を固める必要がある
- **地球の収入を増やすイベント**：地球（chronos）に全ての基本株を定着させると
  地球の収入が増加するイベント。ただし移民先の建物の維持費で徐々に赤字方向へ
  傾いていく、という構造とセットで検討する。月・火星は資源が豊富ではないため、
  金星を次の有望な資源天体として位置づけ、同じ原理（全種定着→収入増イベント）を
  他の天体にも展開していく想定
- **資源調査採掘船（新規ミッション種別）── 実装済み**：新規オートロード`Mining`
  （`data/mining.gd`）を追加。通常の調査船が群（Bodies.is_swarm()）から新しい個別
  小天体を発見するのと同じ形で、群自身を対象にEU・金属・レアメタルから1つ以上選んで
  派遣する（`Missions.start_mining()`。既に発見済みの1天体を掘り下げる操作ではない
  ──「群の中から資源に富む新しい天体を探す」という初期の意図を取り違え、一度
  個別天体対象の実装をしてしまい、実プレイで指摘されて群対象に作り直した経緯がある）。
  選んだ資源ごとに個別の日数を乱数決定し、最短のものが見つかった時点でミッション完了
  （他の資源は競り負けた扱いで探索難度は上がらない）。発見した新規天体は
  `Bodies.discover_new_body()`と同じ手順でその群のdiscovered配列に加わり、見つかった
  資源の採掘ストリームがその場で立ち上がる。発見の翌月から月次収入としてBodies側の
  eu/metal/rare_metalに加算される（Colonies.monthly_tick()の代入を上書きせず加算する
  順序、`orbit_map.gd`のColonies→Mining→Economyの並びで担保）。同じ群・同じ資源を
  繰り返し発見するほど次回の探索日数が指数関数的に伸びる（`GROWTH_RATE=1.4`、
  `Mining.search_attempts`は天体単位ではなく群単位で数える）。総埋蔵量は発見した
  新規天体の組成（`Bodies.composition_resource_multiplier()`、M型=金属に強い等、
  既存の小惑星スペクトル分類をそのまま流用）で変動し、月産量ぶんずつ消費され尽きると
  自動終了する。UIは`detail_panel.gd`（群の詳細に「資源採掘」欄。稼働中の採掘一覧＋
  新規探索ボタン）・`overlay_panel.gd`（`show_resource_picker()`、資源選択の
  チェックボックス）。採掘発見天体は調査発見天体と違い`kind:"mining"`タグを持ち、
  「発見済み天体」一覧からは除外される（入植も建設もできない一時的な天体のため。
  稼働状況は群自身の「資源採掘」欄で確認する）。

  残っているもの：
  - 各定数（探索日数レンジ・GROWTH_RATE・総埋蔵量・DEPLETION_MONTHS=15ヶ月）は
    実プレイでの調整が必要な初期案の仮値
  - L4/L5で資源の偏りを持たせる案は、実在研究では両者に明確な組成差が確認されて
    いないため「演出上の脚色」の扱いになる。今回は見送り、将来の拡張候補として保留
  - 埋蔵量が尽きた後の天体は「発見済み天体」一覧から見えなくなる（跡形も無く消える）
    形で決着。再調査で同じ天体に新しい鉱脈を見つけさせる案は見送り、将来の拡張候補として保留
- **トロヤ群の最大天体数の制限**：現状トロヤ群は調査するたびに新規天体を無制限に
  発見できる「発見の母集団」になっているが、菌を送れる天体数に上限を設ける案。
  単純にやるなら、一定数を発見した後は追加の調査船を送れない（それ以上発見
  できない）ようにする形が候補

## 光熱反射メガストラクチャー・スノーライン以遠の経済（一部実装、ユーザー提案）

詳細設計：[design/habitation.md](../design/habitation.md)「光熱反射メガストラクチャー」。
水星のような近日点の高温天体にミラー＋制御装置（計4エリアスロット）を建て、
スノーライン以遠の寒冷天体1つの菌類適合率にボーナスを掛ける仕組みは実装済み
（`habitation.gd`の`thermal_reflector`/`thermal_control`、`compatibility.gd`）。
この発端になった「スノーライン以遠は人間居住の維持費を上げる」という提案（A案）は、
B（水星のガイドイベント）→C（光熱反射メガストラクチャー）を先に進める判断のもと
一旦後回しにしていたが、ユーザーがガニメデへ移住した際に「想定した維持費上昇が
起きていない」と気付いたことをきっかけに、倍率部分のみ実装した（RTG型熱源施設は
design未確定のため見送り、後述）。

- `Habitation`に`SNOWLINE_UPKEEP_MULTIPLIER`を追加。`_zone_upkeep()`（旧`total_upkeep()`の
  ゾーン単位ヘルパー、天体別内訳表示のために既に切り出し済み）が
  `Bodies.is_beyond_snow_line(Bodies.find_body(body_id))`を見て、スノーライン以遠なら
  ゾーンの維持費合計（施設＋ジオデシック＋コスモシェル）に一律で掛ける。初期値1.5倍→
  3.0倍→5.0倍と実プレイのたびに引き上げた（1.5倍：収入455−維持費330で依然黒字、
  3.0倍：全菌max定着でも収入845−維持費660で依然黒字）。5.0倍で「厳しい中で追加の
  建物を建てるか現状維持かの選択が生まれる」ラインを狙っている
- `fungal_reinforce`Lv3の`snow_line_bonus_multiplier()`と同じ「スノーライン以遠かどうか」の
  二値判定に揃え、寒さの度合いによる連続的な倍率にはしていない（`habitation.gd`の
  汚染濃度計算が使う環境severity比例と違う設計にした理由はコード側コメント参照）

残っているもの：

- **RTG型熱源施設**：レアメタルを消費して`SNOWLINE_UPKEEP_MULTIPLIER`を緩和する施設案。
  design側にも数値仕様が無く未確定のため見送った
- **人間居住側との接続**：光熱反射メガストラクチャーの効果は現状、菌の適合率
  （`Compatibility.effective_compatibility()`）のみに掛かる。照射先の天体では
  `SNOWLINE_UPKEEP_MULTIPLIER`も緩和する、という接続はまだ未設計のまま
- **反射制御装置の建設不可理由の表示**：ジオデシックドームの`_geodesic_disabled_reason()`
  に相当する理由表示（「ミラーが○基足りません」等）が無く、条件未達の間はボタンが
  ただ押せないだけになっている
- **数値バランス**：`THERMAL_REFLECTOR_COMPAT_MULTIPLIER`（1.25倍）、ミラー・制御装置の
  建設費／維持費（8000EU・15000EU等）はいずれも初期案の仮値。実プレイでの調整が必要
- **複数天体への同時照射**：反射制御装置は建設時に照射先を1つ選ぶ排他ロック方式で、
  複数を別々の天体（水星以外の高温天体を含む）に建てれば理論上は同時に複数天体を
  照射できる設計にしてあるが、実プレイでの動作確認はまだ
- **水星の移民リスク**：「移民の危険性（一歩間違うと大事故）」という提案も検討したが
  未着手。放射冷却技術のレベルが低い状態で人口が増えると低確率で一括ペナルティ、
  という汚染イベント・暴動イベントと同型の仕組みが候補
- **外惑星への指向性送電**：光熱反射メガストラクチャー、またはgalaxy.md「コズミックマイス
  空間展開」（太陽依存型、本体は現状未実装）を拡張し、外惑星コロニーの光量不足
  （species.md「光合成株は恒星圏外縁では実質ゼロ」）を軽減する案。3案の中で最も
  規模が大きく、優先度は低め

## 中距離ワープドライブ（実装済み、ユーザー提案）

土星以降への到達日数を、既存の`warp_short`（Lv1のみ・`travel_time_mult: 0.6`）だけでは
短縮しきれない、という提案。「換算日数がしきい値以上の区間にのみ強力に効く新規ノード」
（中距離）と「既存ノードのLv2拡張（全区間に一律で効く）」の2案を検討し、後者は近距離
区間まで縮んでしまう懸念があったため、既存の設計言語（スノーライン以遠の菌類耐性等、
特定天体・特定問題に対する専用技術という文法）にも沿う中距離案を採用して実装した。

- `research.gd`に`warp_mid`（中距離ワープドライブ、`requires: warp_short Lv1`、
  cost 15000EU・dev_days 45・`travel_time_mult: 0.4`・`min_days_threshold: 100.0`）を追加
- `Research.travel_time_multiplier()`は元々`_current_level_effect_product()`（該当キーを
  持つ技術を無条件に掛け合わせる共通ヘルパー）を使っていたが、しきい値付きの技術は
  この前提が成り立たないため専用ループに変更。引数`base_unmodified_days`（倍率適用前・
  未研究状態での換算日数＝`BASE_DAYS + diff * DAYS_PER_MONTH_DIFF`）を受け取り、
  `min_days_threshold`を下回る技術はその区間では積から除外する
- `missions.gd`の`_travel_days_from()`は、倍率適用前の換算日数を計算してから
  `Research.travel_time_multiplier(base_unmodified_days)`に渡す形に変更
- 数値確認：土星（換算693日）は短距離のみで419日、両方開発で173日。木星（換算270日）は
  短距離のみで166日、両方で72日。小惑星帯・ケレス（換算76〜96日）はしきい値未満のため
  中距離の効果を受けず、短距離のみの日数のまま
- `cost`/`dev_days`/`travel_time_mult`/`min_days_threshold`はいずれも初期案の仮値。
  実プレイでの調整が必要
- 到達可能距離そのものを伸ばす`cruising_range`（`research.gd`、速度ではなく航続距離の技術）
  とは役割が独立しており、混同の心配は無い
- 土星到達前後を促す専用イベント（`events.gd`の`snow_06_warp_drive`が木星前に
  `warp_short`を促すのと同型）は未着手のまま。追加するかは要検討

## 長距離ワープドライブ（実装済み、ユーザー提案）

土星の衛星に基地を置いても天王星まで300日以上かかる、という指摘（2026-08-14）から始まった。
`warp_mid`をフルレベルにしても土星衛星→天王星は324日で、`warp_mid`と同型の
「閾値以上に一律倍率」ノードをもう1段足すだけでは海王星・冥王星・カイパーベルトと
天体が増えるたびにまた1段足す羽目になる。公転周期は距離の1.5乗で伸びる（ケプラーの
第3法則）ため、`raw_days`（軌道月差ベース）は実際のAU距離差以上に開きが加速し、
線形倍率では圧縮が追いつかないと判明した。そこで「今後どれだけ遠い天体を追加しても
最大到達日数がBASE_DAYS込みで100日未満に収まる」ことを目標に、倍率ではなく
指数飽和カーブへ切り替える`warp_long`を追加した。

- `research.gd`に`warp_long`（長距離ワープドライブ、`requires: warp_mid Lv1`、
  cost 45000EU・dev_days 75・`travel_saturation_cap: 85.0`・
  `travel_saturation_scale: 300.0`）を追加
- `Research.saturated_raw_days(raw_days)`を新設：`cap * (1 - exp(-raw_days / scale))`で
  `raw_days`を圧縮する。`raw_days`がどれだけ大きくても`cap`（85日）に漸近するため、
  値が際限なく伸びない。未開発なら`raw_days`をそのまま返す
- `missions.gd`の`_travel_days_from()`は`Research.level_of("warp_long") > 0`のとき
  `travel_time_multiplier()`の線形倍率ではなく`saturated_raw_days()`を使う——
  短距離・中距離ワープドライブとは重ねがけせず、開発後はそちらを置き換える
  （`cosmo_shell`が`geodesic_dome`を置き換えるのと同じ非加算パターン）
- 数値確認（`cap=85`・`scale=300`）：火星15日・木星59日・土星（地球起点）86日・
  天王星（土星起点）93日・海王星（土星起点）94日・冥王星（土星起点）94日・
  カイパーベルト（土星起点）94日。目標の「最大100日未満」を満たし、天王星以遠は
  ほぼ`cap`に張り付くため今後さらに遠い天体を追加しても大きく伸びない
- `cost`/`dev_days`/`travel_saturation_cap`/`travel_saturation_scale`はいずれも
  初期案の仮値。実プレイでの調整が必要

## 維持費の天体別内訳表示（実装済み、ユーザー提案）

収支一覧（`overlay_panel.gd`の`show_economy()`）は元々、`Habitation.total_upkeep()`が
全天体・全ゾーンを横断して合算した維持費合計を1行表示するのみだった。産出側は既に
`show_economy()`内で天体ごとの個別リスト表示があったため、同じ並びで維持費も天体別に
見せてほしい、という提案を実装した。

- `Habitation`に`_zone_upkeep(body_id)`（1天体分の維持費計算を`total_upkeep()`と共有する
  内部ヘルパー）と`upkeep_by_body()`（`{body_id, body_name, upkeep}`の配列、
  `Bodies.all_bodies()`の並び順＝太陽系の内側から外側、維持費0の天体は除外）を追加
- `show_economy()`の維持費表示を、単一の合計行から`upkeep_by_body()`を辿る天体別の
  リスト表示に変更（見出し行に合計を残しつつ、産出リストと対になる形式に統一）
- この内訳表示のおかげで「スノーライン以遠は維持費が上がっていないのでは」という
  ユーザーの気付き（2026-08-11）につながり、「光熱反射メガストラクチャー・
  スノーライン以遠の経済」のA案（維持費への環境倍率）実装のきっかけになった

## 発電所の意義（未着手、ユーザー提案）

現状、発電所（`habitation.gd`の`FACILITIES.power_plant`）が絡んで発生する問題は
「ゾーン内に1つも無いと政情値-2/月」（`power_plant_count == 0`の分岐）だけで、
農場のような明確なボトルネックが無い。農場は同じ「0なら-2/月」に加えて**人口の
自然増加自体を止める**という強い効果を持ち（`farm_count == 0`の分岐、食料不足
暴動イベントの理由付けにも直結）、「農場の存在意義」が明確なのに対し、発電所には
対になる効果が無い。

design/habitation.md「解決する依存」表では発電所の役割は「エネルギーの星間流通
コスト」──農場が食糧の星間流通コストを解決するのと対になる想定だが、この効果は
コード側で未実装のまま（維持費の数値も「実装時に調整」の仮値扱い）。

- 農場＝食糧、発電所＝エネルギーの対称性に沿うなら、発電所が0のゾーンではEUに
  何らかのペナルティ（産出減・追加コスト等）を掛ける形が候補。ただし食料と違い
  EUはゲーム全体の主要リソースのため、農場と同じ「増加が止まる」型だと影響範囲が
  大きすぎる可能性があり、慎重な設計が必要
- 別案として、発電所を「他の施設の維持費をEUではなく別リソース（金属等）で一部
  肩代わりする」施設にする、あるいは大規模施設（造船所・議会等）の建設前提条件に
  する、といった依存関係を持たせる案も考えられる
- 現状は「意義が薄い」という問題提起のみで、具体的な実装方針は未決定
