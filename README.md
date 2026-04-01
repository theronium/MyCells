# MyCells

菌類の宇宙進化をシミュレートする思考実験ゲーム。

クロノスフィア（時間加速閉鎖空間）に菌類を投入し、進化を観察・誘導しながら
ラグランジュポイント→惑星圏→恒星圏へと拡大していくゴッドビュー型シミュレーション。

---

## 起動

```bash
npm install
npm run dev        # http://localhost:3031
```

---

## ゲームの流れ

```
① 投入設計（SetupScene）
    株を複数選択・個体数指定、環境・時間倍率を設定して確定
      ↓ 確定後は変更不可
② クロノスフィア（SphereScene）
    世代が自動進行。時間倍率のみ変更可。
      ↓ 任意のタイミングで放出
③ 胞子放出（ReleaseScene）
    移動先を選択して放出。再収容も可。
      ↓ 放出後は介入不可
④ 天体近傍（ApproachScene）
    スキル・胞子耐久度に応じて定着判定
      ↓
⑤ 天体表面（SurfaceScene）
    テラフォーミング・資源採取・胞子砲台化など
    次の天体へ再放出、またはスフィアに再収容
```

---

## ディレクトリ構成

```
MyCells/
├── index.html
├── src/
│   ├── main.js              ← Phaser 3 エントリポイント
│   ├── scenes/
│   │   ├── SetupScene.js    ← 投入設計画面
│   │   ├── SphereScene.js   ← クロノスフィア（シミュレーション）
│   │   ├── ReleaseScene.js  ← 胞子放出・移動先選択
│   │   ├── ApproachScene.js ← 天体近傍・定着判定
│   │   ├── SurfaceScene.js  ← 天体表面・操作
│   │   └── GameOverScene.js ← 群崩壊・終了結果表示
│   └── core/
│       ├── GameState.js       ← ゲーム状態のシングルトン
│       ├── Simulation.js      ← 世代シミュレーションループ
│       ├── SpeciesData.js     ← 進化種データ定義（34種）
│       └── EvolutionEngine.js ← クロステーブル判定エンジン
└── design/                  ← 設計ドキュメント
```

---

## データ設計

### GameState（`src/core/GameState.js`）

ゲーム全体の状態を保持するシングルトン。

| フィールド | 説明 |
|-----------|------|
| `setup` | 投入設計（株・環境・時間倍率・終了世代）。確定後ロック |
| `colony` | 群の現在状態（世代・個体数・エネルギー・器官数など） |
| `colony.strains` | 現在の菌種構成 `[{ key, label, population }]` |
| `colony.evolvedSpecies` | 発現済み進化種のID配列 |
| `colony.experiencedEvents` | 経験済みイベント `['famine','flare',...]` |
| `environmentFlags` | 現在の環境フラグ（EvolutionEngineが参照） |
| `diversity` | 派生値：生存株数 / 7 |
| `history` | 投入履歴（最大10件） |

#### 基本株（`BASE_STRAINS`）

| key | 名称 | 進化の傾向 |
|-----|------|----------|
| `spore` | 胞子株 | 拡散・耐久系 |
| `photo` | 光合成株 | エネルギー・感知系 |
| `motor` | 運動株 | 推進・探索系 |
| `armor` | 耐久株 | 防護・適合系 |
| `symbiont` | 共生株 | 統合・シェルマイセリウム系 |
| `metabolism` | 代謝株 | 採取・改変系 |
| `neural` | 神経株 | 通信・知性系 |

---

### 進化種（`src/core/SpeciesData.js`）

クロステーブルにより条件を満たした世代で確率的に発現する。

**カテゴリ一覧**

| category | 内容 | 種数 |
|---------|------|-----|
| `adapt` | 特定環境への適合 | 7 |
| `terraform` | テラフォーミング・改変 | 4 |
| `resource` | 資源採取 | 3 |
| `disperse` | 拡散・胞子 | 5 |
| `defense` | 防護・耐久 | 5 |
| `comm` | 通信・ネットワーク | 5 |
| `intel` | 知性・思考・創発 | 5 |

**発現条件の構造（trigger）**

| フィールド | 型 | 説明 |
|-----------|-----|------|
| `strains` | string[] | 必要な株キーの配列（全て存在すること） |
| `balancedAll` | bool | 全株が10〜50%内の均衡配合 |
| `minDiversity` | number | 最低多様性（0.0〜1.0） |
| `minOrgans` | number | 最低器官数 |
| `minGen` | number | 最低世代数 |
| `minPop` | number | 最低総個体数 |
| `thinkingLevel` | number | 最低思考レベル（0〜3） |
| `environment` | string | 必要な環境フラグ |
| `events` | string[] | 経験済みイベント（`famine` / `flare` / `collision` / `split`） |

**効果の構造（effect / onEvolve）**

| フィールド | 説明 |
|-----------|------|
| `effect` | 毎世代加算されるボーナス |
| `onEvolve` | 発現時に一度だけ適用されるボーナス |
| `baseRate` | 基本進化率（0.0〜1.0）。毎世代の発現確率は `baseRate × 0.02` |

---

### 環境フラグ（`environmentFlags`）

EvolutionEngineが参照するフラグ。SurfaceScene等から設定する。

| フラグ | 発生タイミング |
|-------|-------------|
| `planet` | 岩石惑星に定着 |
| `gas_giant` | ガス惑星に定着 |
| `vacuum` | 宇宙空間・真空環境 |
| `high_temp` | 金星相当・恒星近傍 |
| `low_temp` | 外縁天体・氷天体 |
| `low_gravity` | 小天体・彗星 |
| `flare` | 恒星フレアイベント発生時 |
| `famine` | 飢餓状態（エネルギー≤10） |
| `lagrange` | ラグランジュ点に定着 |

---

## 設計ドキュメント（`design/`）

| ファイル | 内容 |
|---------|------|
| [overview.md](design/overview.md) | 発展段階・世界観・ゲームのコンセプト |
| [parameters.md](design/parameters.md) | 全パラメータ一覧 |
| [mechanics.md](design/mechanics.md) | 初期株・群計算・個体スキル vs 群スキル |
| [evolution.md](design/evolution.md) | 進化種詳細・発現条件・行き詰まり |
| [evolution-tree.md](design/evolution-tree.md) | 進化分岐図（Mermaid） |
| [species.md](design/species.md) | 基本株・進化種クロステーブル草案 |
| [environment.md](design/environment.md) | 環境変数一覧・操作可否 |
| [events.md](design/events.md) | イベントテーブル・連鎖例 |
| [scenarios.md](design/scenarios.md) | シナリオモード設計（SC-01〜SC-06） |
| [gameloop.md](design/gameloop.md) | ゲームループ・4フェーズ設計 |

---

## 関連

将来的に [WhatIfImpossible](https://github.com/Theronium/WhatIfImpossible) に
`git subtree` で統合予定。

```bash
# 統合時のコマンド（WhatIfImpossible側で実行）
git subtree add --prefix=MyCells https://github.com/Theronium/MyCells main
```
