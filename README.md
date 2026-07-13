# MyCells

菌類の宇宙進化をシミュレートする思考実験ゲーム。

クロノスフィア（時間加速閉鎖空間）に菌類を投入し、進化を観察・誘導しながら
ラグランジュポイント→惑星圏→恒星圏へと拡大していくゴッドビュー型シミュレーション。

現在はGodot 4.7でプロトタイピング中（`godot-experiment/`）。エンジン選定の経緯は
[docs/engine-comparison.md](docs/engine-comparison.md) を参照。

---

## 起動

Godot 4.7が必要（`winget install --id GodotEngine.GodotEngine`）。

```bash
cd godot-experiment
./run.bat          # メインシーンを直接実行
./open-editor.bat  # エディタを開く
```

うまくいかない場合は`godot-experiment/run.log`にエラーが出力される。

---

## 実装済みの主な機能

- **恒星系マップ**：太陽軸基準の同心円リング＋演出的公転。ドラッグでパン、ホイールでズーム
- **暦**：地球の公転を基準クロックとし、既定で3分=1か月（30度/月）。速度倍率 x1〜x200
- **衛星ビュー**：惑星選択時に詳細パネルから切り替え可能なメインUIビュー（現在は木星の衛星4つ）
- **トロヤ群(L4/L5)・小惑星帯**：地球・木星のトロヤ群と小惑星帯は「発見の母集団」。調査するたびに
  実在の小惑星スペクトル分類（M型/S型/C型）に基づく組成を持つ新規天体を発見する
- **調査船・菌の派遣ミッション**：EU消費・日数のかかる非同期ミッション。移動中の船をマップ上に表示
- **EU経済**：月次の収支ティック、調査・派遣コスト、赤字表示
- **メニューバー**：技術ツリー（未実装スタブ）・菌種一覧・調査ミッション一覧・収支一覧・ヘルプ
- **天体アイコン**：居住状況（塗り/破線/淡色）・用途バッジ（絵文字）・衛星バッジ・赤字バッジ・
  未調査アイコンの3+1レイヤー（詳細は design/ui.md「2.5」）

---

## ディレクトリ構成

```
godot-experiment/
├── project.godot
├── run.bat / open-editor.bat
├── data/
│   ├── bodies.gd       ← 天体データ（惑星・トロヤ群・小惑星帯・衛星）+ 組成/発見ロジック
│   ├── economy.gd       ← EU通貨（autoload: Economy）
│   ├── missions.gd      ← 調査/派遣ミッション（autoload: Missions）
│   └── base_strains.gd  ← 基本株7種（autoload: Strains）
├── scenes/
│   └── main.tscn / main.gd  ← HUD・メニュー・詳細パネルの配線
└── scripts/
    ├── orbit_map.gd      ← 恒星系/衛星マップの描画・公転・入力（システム/衛星ビュー共用）
    ├── planet_dot.gd     ← 天体1つの見た目（色・アイコン・選択状態）
    ├── labels_layer.gd   ← 非回転のラベル追従レイヤー
    ├── detail_panel.gd   ← 天体詳細・発見/衛星一覧・調査/派遣アクション
    ├── overlay_panel.gd  ← メニューから開く汎用オーバーレイ
    ├── ui_style.gd       ← リンク風ボタンの共通スタイル（autoload: UiStyle）
    ├── stage.gd          ← マップの中央寄せ
    └── ship_marker.gd    ← 移動中の船の見た目
```

`Bodies` / `Economy` / `Missions` / `Strains` / `UiStyle` は全てautoload（シングルトン）。

---

## 設計ドキュメント（design/）

| ファイル | 内容 |
|---------|------|
| [overview.md](design/overview.md) | 発展段階・世界観・ゲームのコンセプト |
| [parameters.md](design/parameters.md) | 全パラメータ一覧 |
| [mechanics.md](design/mechanics.md) | 初期株・群計算・個体スキル vs 群スキル |
| [evolution.md](design/evolution.md) | 進化種詳細・発現条件・行き詰まり |
| [evolution-tree.md](design/evolution-tree.md) | 進化分岐図（Mermaid） |
| [species.md](design/species.md) | 基本株・進化種クロステーブル・環境適合率の算出式 |
| [environment.md](design/environment.md) | 環境変数一覧・操作可否 |
| [events.md](design/events.md) | イベントテーブル・連鎖例 |
| [scenarios.md](design/scenarios.md) | シナリオモード設計（SC-01〜SC-07） |
| [gameloop.md](design/gameloop.md) | ゲームループ・4フェーズ設計・小天体調査フロー |
| [culture.md](design/culture.md) | 共鳴音源（菌糸の歌） |
| [economy.md](design/economy.md) | EU通貨・輸送遅延・富の偏在 |
| [research.md](design/research.md) | 研究ツリー・アンロック体系 |
| [pressure.md](design/pressure.md) | 罰系（資源不足・外圧・天敵・ロジスティクス） |
| [habitation.md](design/habitation.md) | 人間居住・管理区域・トロヤトランスファー |
| [ui.md](design/ui.md) | 恒星系マップ・天体アイコン・詳細パネルのUI仕様 |

技術的な検討は [docs/engine-comparison.md](docs/engine-comparison.md)（ゲームエンジン比較）を参照。

---

## 関連

将来的に [WhatIfImpossible](https://github.com/Theronium/WhatIfImpossible) に
`git subtree` で統合予定。

```bash
# 統合時のコマンド（WhatIfImpossible側で実行）
git subtree add --prefix=MyCells https://github.com/Theronium/MyCells main
```
