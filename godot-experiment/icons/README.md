# アイコン素材について

## 施設アイコン（エリアグリッド、使用中）

`FACILITY_ICON`（detail_panel.gd）は現在 **Material Symbols**（Google、**Apache License 2.0**、
"Filled"スタイル）を使用している。塗りつぶしの太いシルエットで、20〜36pxの小サイズでの
視認性を前提に設計されているため、下記「経緯」の問題を解消できた。

| ファイル | 元アイコン名（Material Symbols） |
|---|---|
| facility_habitat.svg | home（塗りつぶし） |
| facility_farm.svg | psychiatry（塗りつぶし） |
| facility_power_plant.svg | bolt（塗りつぶし） |
| facility_purifier.svg | compost（塗りつぶし） |
| facility_stabilizer.svg | security（塗りつぶし。施設名も「安定化施設」→「治安機構」に変更） |
| facility_comm_relay.svg | cell_tower（塗りつぶし） |
| facility_shipyard.svg | anchor（塗りつぶし） |
| facility_parliament.svg | account_balance（塗りつぶし、議事堂） |

農場・浄化施設・安定化施設は当初agriculture/filter_alt/shieldを使っていたが、実機レビューで
psychiatry/compost/securityに差し替え済み（旧選定は`git log`参照）。

取得元：`https://cdn.jsdelivr.net/npm/@material-symbols/svg-400@{version}/outlined/{name}-fill.svg`
（`@material-symbols/svg-400`はGoogleのMaterial Symbolsを個別SVGとして再配布するnpm
パッケージ。ダウンロード後、`<svg>`タグに`fill="#fff"`を追加している──元ファイルは
fill未指定＝SVG既定の黒のため）。ライセンス全文：
<https://www.apache.org/licenses/LICENSE-2.0>

## 環境軸アイコン（未使用）

環境軸（温度・気圧・重力・放射線・酸性度）は最終的に画像アイコンをやめ、
`_make_axis_card()`の枠付きカード＋自前`_draw()`ゲージバーに置き換えた
（下記「経緯」参照）。以下のgame-icons.net（**CC BY 3.0**）アイコンは絵柄に戻す方針に
なった場合のためファイルだけ残してある。

| ファイル | 元アイコン名 | 作者 |
|---|---|---|
| axis_temp_hot.svg | thermometer-hot | [Delapouite](https://delapouite.com) |
| axis_temp_cold.svg | thermometer-cold | [Delapouite](https://delapouite.com) |
| axis_radiation.svg | radioactive | [Lorc](https://lorcblog.blogspot.com) |
| axis_pressure.svg | windsock | [Delapouite](https://delapouite.com) |
| axis_gravity.svg | planet-core | [Delapouite](https://delapouite.com) |
| axis_acid.svg | acid-blob | [Lorc](https://lorcblog.blogspot.com) |

CC BY 3.0はクレジット表記が利用条件。ゲーム内クレジット画面を作る際はこの一覧を使う。
ライセンス全文：<https://creativecommons.org/licenses/by/3.0/>

## 経緯（同じ罠を踏まないためのメモ）

施設アイコンは元々game-icons.net（線画・CC BY 3.0）を使っていたが、以下の順で
問題が発覚し、最終的にMaterial Symbolsへの差し替えに至った。

1. SVGを16〜24pxで表示 → 潰れて見えない
2. サイズを32〜36pxまで拡大 → まだジャギーが出る
3. 原因調査：`.import`の`mipmaps/generate`が既定で`false`。512x512のSVGを
   22〜36pxまで縮小する際、ミップマップ無しだとGPUが正しく縮小フィルタをかけられず
   ジャギーになる。全アイコンで`mipmaps/generate=true`に修正・再インポート
   （`.godot/imported`削除→`--headless --editor --quit-after 300 --path .`で強制再生成）。
4. それでも「線が細い」という指摘は変わらず。SVGラスタライズよりgame-icons.net側の
   PNG書き出しの方が綺麗にならないか検証したが、PNGは4-bitインデックスカラー
   （滑らかなアルファ勾配を持てない）で、結果的に改善なし。
5. 結論：game-icons.netの線画スタイル自体がこのサイズ域（20〜36px）に向いていない
   （塗りつぶしパスの絵柄そのものが細いため、stroke-widthを太らせるような簡単な
   調整もできない）。環境軸は先に文字バッジ・ゲージバーへ切り替え済みだったため、
   一時的に施設グリッドも漢字1文字バッジ（住・農・電・浄・安・通・造・議）に
   揃えたが、絵柄を諦めたくないという要望を受け、太い塗りつぶしシルエットの
   Material Symbols "Filled"に差し替えて現在に至る。
