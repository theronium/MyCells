# TODO

`godot-experiment` プロトタイプの今後の予定。design/ドキュメントの構想のうち、
まだ実装していない・部分実装のものをここに残す。**既存システム（Bodies/Colonies/
Economy/Missions）の拡張のみ**を対象とする。今のプロトタイプに影響先が無い
新規システムの構想は[RC.md](RC.md)（候補止まり）を参照。

## 他の天体もテラフォーミングを実行

現状、`purpose == "改"`（テラフォーミング進行中）を持つのは金星だけで、
起動時に`main.gd`が耐久株コロニーを直接seedしている（`_seed_initial_colonies()`）。

`Bodies.apply_terraform_progress()` / `ATMOSPHERE_TARGETS`の`target_axes`は
`atmosphere_type`さえ設定されていれば任意の天体で動く汎用実装にしてあるので、
仕組み自体の拡張は不要。残っているのは：

- どの天体をテラフォーミング対象にするか（火星＝thin_co2が候補）
- `purpose = "改"`をプレイヤー操作でいつ・どうやって設定するか
  （現状は初期データに固定で書いてあるだけ。派遣時に選べる、等の検討が必要）
- 金星のような「最初から進行中」ではなく、プレイヤーが派遣した瞬間から
  ゼロ%スタートするケースのUI導線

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

## セーブ＆ロード機能（複数スロット）

現状、`Bodies.BODIES`/`TROJAN_BODIES`（調査済み状況・組成・軸・テラフォーミング進捗等）も
`Colonies.colonies`・`Missions.active`・`Economy`の総量も、すべて実行時メモリのみで
永続化されていない。終了すると全て消える。

- シリアライズ対象：`Bodies`側の可変フィールド（explored/composition/axes/
  atmosphere_type/axes_original/terraform_progress/status/purpose/info/eu/metal/
  rare_metal/species_status）、`Colonies.colonies`、`Missions.active`、
  `Economy`の各total、経過日数（`orbit_map.gd`の`_last_day`）
- Godot標準のJSON化 or `ConfigFile`を`user://`配下に複数スロット名で保存する形が
  シンプル（例：`user://saves/slot1.json`）
- ロード時は`Bodies.BODIES`等を保存データで丸ごと差し替えるのではなく、
  該当フィールドだけ復元する方が安全（IDで突き合わせて上書き）

## イベント実装（ウィンドウ表示）── 条件達成型は実装済み

`data/events.gd`（`Events`オートロード）に、条件達成型イベントを一本道チェーンとして
実装済み。各イベントは`{id, title, body, requires, check}`を持ち、`requires`で前段の
イベント完了をフラグ管理する（空文字なら開始条件なし＝自動開始）。`check`は現在の
ゲーム状態を見るCallable。`main.gd`が`Missions.mission_completed`のたびに
`Events.check_progress()`を呼び、達成判定→次イベント開始を行う。`event_panel.gd`が
画面下中央にポップアップ表示し、HUDにも現在の目標を常時表示する。

最初のコンテンツとしてチュートリアル2段階（地球トロヤ群を調べる→菌を送る）を実装。
design/events.mdの残り2種は未実装のまま：

- **突発型**：条件に関係なく、低確率で毎月抽選（events.md「危機系イベント」等）。
  `Events.CHAIN`とは別の抽選プールが必要（`Colonies.monthly_tick()`と同じ
  タイミングでの判定になりそう）
- **条件達成後突発型**：条件を満たしてアンロックされたイベントプールから、
  以後低確率で抽選（research.mdの「解放イベント」＝文明の遺産発見等に近い形）
- 現状のCHAINは「1本道の直列」専用（各イベントの`requires`は1つのみ）。
  分岐・並行進行が必要になったら`requires`を配列化する等の拡張が要る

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
