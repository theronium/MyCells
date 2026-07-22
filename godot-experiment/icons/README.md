# アイコン素材について

## 天体ポートレート（detail_panel.gdヘッダーで使用中）

`planet_terran.svg`（青い海＋緑の大陸）・`planet_rocky.svg`（月のような土色でクレーター）・
`planet_ringed.svg`（環を持つ氷惑星）はKenney.nl等の配布物ではなく、Claudeが自作した
オリジナルSVG（グラデーション球体＋クリップした模様）。外部ライセンスの制約は無い。

96x96 viewBoxで、軌道図の極小ドット（planet_dot.gd、直径10〜14px）向けではなく、
detail_panel.gdの選択中天体ヘッダー（状態を色で示す必要がない箇所）への「肖像」用途。
`show_body()`から`_update_portrait()`で天体IDに応じて出し分け（`chronos`→terran、
`jupiter`/`saturn`/`uranus`/`neptune`→ringed、それ以外の調査済み単体天体→rocky、
未調査・群は非表示）。画面での見た目は実機で確認済み。

## UIアイコンフォント（施設バッジ・軌道図・衛星ビューリンク、使用中）── フォント化

施設バッジ（`FACILITY_ICON`、detail_panel.gd）・軌道図の天体ドット丸置き換え（`PLANET_ICON`
/`GLOBE_ICON`/`MOON_ICON`/`SUNNY_ICON`/`ROCK_ICON`、orbit_map.gd）・衛星ビューリンクの
アイコン（`ORBIT_ICON`、detail_panel.gd）は**アイコン画像ではなくフォントのグリフ**として
描画している。`fonts/material_symbols_ui.ttf`は**Material Symbols**（Google、
**Apache License 2.0**、"Filled"スタイル・weight 400）のグリフを、使用中の14個だけに
絞ったサブセットフォント（3.2KB）。個別SVGダウンロード方式（旧）からの移行理由・作り方は
以下。

天体ドットの丸置き換え（`planet_dot.gd`の`dot_icon`、どのグリフを使うかは
`orbit_map.gd`の`_dot_icon_for()`が天体ごとに決める）は土星だけ`ringed`という専用フラグ
だったが、通常惑星・衛星ビュー中の衛星にも対象を広げた際、天体の種類ごとに描画側で
分岐する汎用的な`dot_icon: String`（空なら従来通り丸のまま）に変更した。

### 個別SVG方式をやめた理由

Godotのテクスチャインポートは`.import`の`mipmaps/generate`が既定`false`で、これを
アイコン追加のたびに手動でtrueに直す必要があった（下記「経緯」参照、二度踏んだ罠）。
フォント描画はテクスチャのインポート設定に関係なく必要サイズで直接レンダリングされる
ため、この手間が構造的に無くなる。副次的にファイルサイズも大きく減る
（旧：SVG 8個で数KB、新：フォント1個3.2KB）。

### 使用中のグリフとコードポイント

| 用途 / キー | アイコン名（Material Symbols） | コードポイント |
|---|---|---|
| facility: habitat | home | U+E9B2 |
| facility: farm | psychiatry | U+E123 |
| facility: power_plant | bolt | U+EA0B |
| facility: purifier | compost | U+E761 |
| facility: stabilizer（施設名も「安定化施設」→「治安機構」に変更） | security | U+E32A |
| facility: comm_relay | cell_tower | U+EBBA |
| facility: shipyard | anchor | U+F1CD |
| facility: parliament（議事堂） | account_balance | U+E84F |
| 軌道図: 土星の丸置き換え | planet | U+F387 |
| 軌道図: 通常惑星・準惑星の丸置き換え（群を除く） | public | U+E80B |
| 軌道図: 衛星ビュー中の全衛星の丸置き換え | dark_mode | U+E51C |
| 軌道図: 太陽の丸置き換え（惑星ビュー中心の丸は対象外） | brightness_7 | U+E3AC |
| 軌道図: 群（小惑星帯・トロヤ群）の丸置き換え | change_history | U+E86B |
| 衛星ビューリンク（Header/MoonViewIcon、detail_panel.gd） | orbit | U+F426 |

コードポイントは新（Material Symbols）と旧（Material Icons、2020年頃で更新停止した
旧世代アイコンフォント）で異なるものがある（例：homeは旧e88a／新e9b2）ため、必ず
`variablefont/*.codepoints`（下記リポジトリ）側の値を使うこと。GDScript側は
`""`のような`\uXXXX`エスケープでグリフ文字を埋め込んでいる（コードエディタ上では
未割当のPrivate Use Area文字のため何も表示されず、空文字に見えるが正常）。

環天体の丸置き換えは当初orbitアイコン（U+F426、輪が複数）を試したが、実機レビューで
「輪が1本のplanetアイコンの方が土星のシルエットとして分かりやすい」となりplanet
（U+F387）に差し替え済み。外したorbitは後日、衛星ビューリンクのアイコンとして
再利用した（「複数の衛星を見る」の意味に合うため）。

通常惑星・衛星の丸置き換えでは、globe系（globe/globe_asia/globe_uk等）・moon系
（bedtime/moon_stars/nightlight等）とも候補が複数あったが、直径14〜18px程度のドットでは
字面の差が読み取れずカテゴリが増えるだけで視認性が下がると判断し、カテゴリごとに1種類
（通常惑星=public、衛星=dark_mode）へ絞った。天体の状態（定着状況）は引き続き
`dot_color`（アイコンの塗り色）で表現するため、アイコンの種類自体は「土星／通常惑星／
衛星／太陽／群」というカテゴリの識別にのみ使う。

太陽は当初sunny（U+E81A）を使ったが、実機レビューで「何か違う」との指摘を受け
brightness_7（U+E3AC）に差し替えた。群（小惑星帯・トロヤ群）は不定形な岩の集まりを
表すため、rock/asteroidという名前のアイコンはMaterial Symbolsに無く、代わりに単純な
三角形change_history（U+E86B）を採用した──不定形の岩を厳密に描くより、丸・globe・
moonと明確に見分けが付く単純な多角形形状の方が小サイズでの視認性を優先する
この方針（上記）に合う。

### サブセットフォントの作り方（アイコン追加時の再生成手順）

ソースは<https://github.com/google/material-design-icons>
（`variablefont/MaterialSymbolsOutlined[FILL,GRAD,opsz,wght].ttf`、10.6MB、
FILL/GRAD/opsz/wght可変軸を持つ全アイコン込みのバリアブルフォント。同ライセンス
Apache 2.0）。ローカルの`fonttools`（`pip install fonttools`、`pyftsubset`含む）で
以下の2段階に絞り込む。

```sh
# 1. 可変軸をFilled/weight400の静的インスタンスに固定
python -m fontTools.varLib.instancer \
  "MaterialSymbolsOutlined[FILL,GRAD,opsz,wght].ttf" \
  FILL=1 GRAD=0 opsz=24 wght=400 \
  -o symbols_filled_static.ttf

# 2. 使用中コードポイントだけにサブセット化
python -m fontTools.subset symbols_filled_static.ttf \
  --unicodes=U+e84f,U+f1cd,U+ea0b,U+e761,U+e9b2,U+e123,U+e32a,U+ebba,U+f387,U+f426,U+e80b,U+e51c,U+e3ac,U+e86b \
  --output-file=material_symbols_ui.ttf \
  --layout-features='' --no-hinting --desubroutinize \
  --name-IDs='' --drop-tables+=STAT
```

アイコンを追加する場合は`--unicodes`にコードポイントを足して再生成し、
`fonts/material_symbols_ui.ttf`を上書き→Godotエディタを一度開くか
`--headless --editor --quit-after 60 --path .`で再インポートする
（新規ファイル・変更ファイルは`.import`が無いか古いと読み込めないため）。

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
