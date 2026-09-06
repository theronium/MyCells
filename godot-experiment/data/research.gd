extends Node

## design/research.md「技術ツリー」の最小実装。design/research.md本体が想定する
## 研究蓄積（複数の発生源から蓄積し閾値でアンロック）は本格実装せず、まずは
## EUを直接消費して開発する単純な形にする（調査・派遣と同じコスト構造で揃える）。
##
## 用語の整理（ユーザー合意）：
## 「アンロック」＝この技術を開発できる状態かどうか（requiresの前提レベルを満たしているか）。
## 「開発」＝実際にLv0→Lv1等、1段階レベルを上げる行動そのもの。
## requiresが空の技術（ワープドライブ等）は前提条件が無いため最初からアンロック状態にあり、
## 開発（Lv0→Lv1）だけがコストを要する行動になる。

signal tech_developed(tech_id: String, new_level: int)
signal development_started(tech_id: String, days: int)
## overlay_panel.gd「技術ツリーの残り日数がリアルタイムに減っていかない」という指摘への
## 対応。tech_developedは実際にレベルが上がった瞬間にしか飛ばないため、開発中の
## 「残りN日」表示を毎日更新するにはこちらが要る（tick_day()の最後で無条件に発火）。
signal day_ticked()

## design/research.md「ブランチ構成」のブランチID→表示名・色。技術ツリー画面の
## GraphFrame（カテゴリ枠）の色分けに使う。残りのブランチ（テラフォーミング・通信
## インフラ等）を追加する際はここにエントリを足すだけでよい。
const BRANCHES := {
	"space": {"label": "宇宙特有技術", "color": Color(0.890, 0.635, 0.302, 0.35)},
	"fungal": {"label": "菌種", "color": Color(0.290, 0.671, 0.620, 0.35)},
	"migration": {"label": "移民", "color": Color(0.55, 0.55, 0.85, 0.35)},
	"galaxy": {"label": "FTL・銀河進出", "color": Color(0.70, 0.40, 0.80, 0.35)},
	"nuclear": {"label": "核変換", "color": Color(0.55, 0.80, 0.30, 0.35)},
}

## levels: [{cost, dev_days, ...効果...}, ...]。配列のインデックス0がLv1の内容（Lv0は
## 「未開発」で効果を持たない）。requires: [{tech_id, min_level}, ...]。dev_daysは
## develop()実行後、実際に効果が反映されるまでの日数（Missions.active・DISPATCH_COSTと
## 同じ「コストは即時徴収・完了は日数待ち」パターン。tick_day()参照）。branchはBRANCHES
## のキー（技術ツリー画面のGraphFrame分類に使う）。
const TECH := {
	"warp_short": {
		"id": "warp_short", "name": "短距離ワープドライブ", "branch": "space",
		"desc": "軌道差による移動日数を短縮する（宇宙特有技術ブランチ）。既に移動中のミッションには影響しない。",
		"requires": [],
		"levels": [
			{"cost": 5000.0, "dev_days": 30, "travel_time_mult": 0.6},
		],
	},
	## 土星以遠の長距離区間専用（ユーザー提案2026-08-11）。短距離ワープドライブは
	## 全区間に一律で効くため、土星（地球からBASE_DAYS込みで約690日）のような遠距離は
	## 依然として長すぎる。かといって短距離側を強化すると近距離区間まで数日レベルまで
	## 縮んでしまい「実在の天文学的正確性を優先」方針と相性が悪い（design/habitation.md）。
	## そこで「換算日数（BASE_DAYS込み・倍率適用前の距離そのもの）が一定以上の区間にのみ
	## 効く」専用ノードにした。min_days_thresholdはtravel_time_multiplier()が参照する
	## （travel_time_multを持つ技術のうち、このキーを持つものだけ閾値判定を行う）。
	"warp_mid": {
		"id": "warp_mid", "name": "中距離ワープドライブ", "branch": "space",
		"desc": "軌道差による移動日数が長い区間（目安：短縮前で100日以上、土星以遠が対象）に限り、大幅に短縮する（宇宙特有技術ブランチ）。短距離ワープドライブと重ねて開発することで、対象区間ではさらに縮む。近距離区間には効かない。",
		"requires": [{"tech_id": "warp_short", "min_level": 1}],
		"levels": [
			{"cost": 15000.0, "dev_days": 45, "travel_time_mult": 0.4, "min_days_threshold": 100.0},
		],
	},
	## 天王星より先（海王星・冥王星・カイパーベルト、design/gameloop.md「航続距離拡張」）へ
	## 伸びていく前提だと、warp_mid同様の「閾値以上に一律倍率」パターンをもう1段重ねるだけでは
	## 天体を追加するたびにまた1段重ねる羽目になる——公転周期は距離の1.5乗で伸びる
	## （ケプラーの第3法則）ため、raw_days（軌道月差ベース）は実際のAU距離差以上に開きが
	## 加速し、線形倍率では圧縮が追いつかない（ユーザー指摘2026-08-14）。そこで本技術のみ
	## 倍率ではなく指数飽和カーブ（saturated_raw_days()、raw_daysがどれだけ大きくても
	## travel_saturation_capに漸近する）に切り替える。cap=85・scale=300はBASE_DAYS込みの
	## 上限がどの区間でも100日未満に収まるよう選んだ値（この先どれだけ遠い天体を追加しても
	## 際限なく伸びない）。短距離・中距離ワープドライブとは重ねがけせず、本技術が完了したら
	## そちらの倍率を置き換える（cosmo_shellがgeodesic_domeを置き換えるのと同じ非加算パターン）。
	"warp_long": {
		"id": "warp_long", "name": "長距離ワープドライブ", "branch": "space",
		"desc": "軌道差による移動日数の圧縮方式を、距離が伸びるほど圧縮率が指数的に強まる方式へ切り替える（宇宙特有技術ブランチ）。天王星以遠のような超長距離区間でも移動日数はBASE_DAYS込みで100日未満の上限に漸近するため、この先さらに遠い天体が追加されても際限なく伸びることはない。開発後は短距離・中距離ワープドライブの倍率ではなく本技術の圧縮式が使われる（重ねがけではなく置き換え）。",
		"requires": [{"tech_id": "warp_mid", "min_level": 1}],
		"levels": [
			{"cost": 45000.0, "dev_days": 75, "travel_saturation_cap": 85.0, "travel_saturation_scale": 300.0},
		],
	},
	## 恒星系内版の「航続距離」（galaxy.md「検知距離とFTL通信」の恒星間版と対になる発想）。
	## Bodies.get_distance_from_earth_au()は月0.0026AU・地球トロヤ群/金星/火星が概ね
	## 0.3〜1AU・小惑星帯が1.4AU台・木星が4.2AU・土星が8.5AU・天王星が18AU・海王星が29AU・
	## 冥王星/カイパーベルトが38〜40AU、と実際の距離比に準拠して分布する。各レベルの
	## cruising_range_auはこの分布に合わせて「月のみ」→「内惑星圏」→「小惑星帯」→
	## 「木星圏」→「土星圏」→「天王星以遠まで全域」という発見段階を刻む。
	## BASE_CRUISING_RANGE_AU（未研究時の初期値、月をぎりぎり含む）はMissions側で参照する。
	"cruising_range": {
		"id": "cruising_range", "name": "航続距離拡張", "branch": "space",
		"desc": "調査船・移民船が地球から到達できる距離を段階的に伸ばす（宇宙特有技術ブランチ）。未研究の間は月までしか届かない。",
		"requires": [],
		"levels": [
			{"cost": 3000.0, "dev_days": 30, "cruising_range_au": 1.0},
			{"cost": 6000.0, "dev_days": 45, "cruising_range_au": 2.0},
			{"cost": 12000.0, "dev_days": 60, "cruising_range_au": 5.0},
			{"cost": 20000.0, "dev_days": 75, "cruising_range_au": 10.0},
			{"cost": 30000.0, "dev_days": 90, "cruising_range_au": 20.0},
			{"cost": 45000.0, "dev_days": 105, "cruising_range_au": 41.0},
		],
	},
	"fungal_reinforce": {
		"id": "fungal_reinforce", "name": "菌強化", "branch": "fungal",
		"desc": "全株の耐性値を底上げし、適合率を上げやすくする（菌種ブランチ）。Lv3でスノーライン以遠の天体にも追加ボーナスが掛かり、実用的な生息が可能になる。",
		"requires": [],
		"levels": [
			{"cost": 2000.0, "dev_days": 30, "resistance_mult": 1.15},
			{"cost": 4000.0, "dev_days": 45, "resistance_mult": 1.3},
			{"cost": 7000.0, "dev_days": 60, "resistance_mult": 1.45, "snow_line_bonus": 1.4},
		],
	},
	"gravity_adaptation": {
		"id": "gravity_adaptation", "name": "重力順応技術", "branch": "migration",
		"desc": "人工重力アシスト構造・強化外骨格等で重力の影響を構造的に相殺する（移民ブランチ）。惑星の質量そのものを変えるわけではないが、天体固有の重力に対応できるようになったという前提のもと、ジオデシックドームなど居住施設建造の前提技術となる。前提となる技術は無く、単独で研究に着手できる。",
		"requires": [],
		"levels": [
			{"cost": 6000.0, "dev_days": 45},
		],
	},
	## 高温（design/habitation.md「建設自体を阻む環境条件」）による建設ブロックを常時
	## 無視できるようにする技術。重力順応技術と同じ立て付け（惑星側の実際の値を書き換え
	## ず、判定だけを迂回する）だが、性質は非対称──酸性度は「建設資材自体が腐食する」
	## 静的な耐久性の問題でテラフォーミングでしか解消できないのに対し、高温は「排熱先が
	## 無い」動的な熱収支の問題で、放射冷却（ラジエーター）という工学的解決策が現実的に
	## 成立するため、こちらは技術で迂回できる、という設計上の区別。
	"radiative_cooling": {
		"id": "radiative_cooling", "name": "放射冷却技術", "branch": "migration",
		"desc": "熱をラジエーターで惑星外まで逃がし、極端な高温環境でもドーム内部の温度上昇を抑える（移民ブランチ）。惑星の実際の温度は変えないが、開発後は高温を理由にしたドーム・コスモシェルの建設制限を受けなくなる──つまり温度を無視して建設できるようになる（重力順応技術が重力を理由にした建設制限を無視できるようにするのと同じ扱い）。",
		"requires": [],
		"levels": [
			{"cost": 6000.0, "dev_days": 45},
		],
	},
	"geodesic_dome": {
		"id": "geodesic_dome", "name": "ジオデシックドーム", "branch": "migration",
		"desc": "半球ドームでエリア単位のテラスフィア環境を人工的に提供する（移民ブランチ）。天体そのものの環境を変えるのではなく、建造物自体が環境を作り出す。研究解放後、エリアに実際に建設できるようになる。ドーム自体は気温・気圧・放射線は遮断できても天体固有の重力までは変えられないため、重力順応技術を前提とする。",
		"requires": [{"tech_id": "gravity_adaptation", "min_level": 1}],
		"levels": [
			{"cost": 4000.0, "dev_days": 30},
		],
	},
	"cosmo_shell": {
		"id": "cosmo_shell", "name": "コスモシェル", "branch": "migration",
		"desc": "天体全体を覆う全球シェルで、天体単位のテラスフィア環境を提供する（メガストラクチャー級）。ジオデシックドームの上位互換で、既存のジオデシックへの投資は持ち越されない。",
		"requires": [{"tech_id": "geodesic_dome", "min_level": 1}],
		"levels": [
			{"cost": 60000.0, "dev_days": 90},
		],
		## メガストラクチャー級という規模感を伝えるイメージ（overlay_panel.gd
		## _show_tech_detail()）。他の技術には無い任意フィールド（無ければ通常表示のまま）。
		"image": "res://images/cosmo_shell.webp",
	},
	"migrant_ship": {
		"id": "migrant_ship", "name": "移民船建造", "branch": "migration",
		"desc": "地球圏から人間居住が可能な天体へ移民船を派遣する（移民ブランチ）。居住区を含む管理区域施設（居住区・農場・発電所・浄化施設・治安機構・通信中継施設）は全てLv1で一括解放する。前提となる技術は無く、天体側がテラスフィア環境を満たしていればいつでも研究に着手できる。",
		"requires": [],
		"levels": [
			{"cost": 5000.0, "dev_days": 30, "population_per_ship": 50.0},
			{"cost": 8000.0, "dev_days": 45, "population_per_ship": 100.0},
			{"cost": 12000.0, "dev_days": 60, "population_per_ship": 200.0},
		],
	},
	## design/research.md「核変換プローブブランチ」。菌の研究蓄積を経由しない
	## 「地球圏（人類文明）側の技術」という位置づけのため、migrant_ship等と同じく
	## requiresを空にする（テラフォーミングとは独立した系統、その前提条件にもしない）。
	## max_zはEvolvedSpecies「核変換宿主種」定着済みの天体で変換可能な原子番号上限
	## （Phase 3のEU→金属変換メカニクスが参照する想定、現時点では値を持たせるだけ）。
	"nuclear_probe_civilian": {
		"id": "nuclear_probe_civilian", "name": "核変換プローブ（民生グレード）", "branch": "nuclear",
		"desc": "マイコプラズマギカ（生物的核変換細菌）用のコンタクトプローブを実用化する（核変換ブランチ）。Z≤20の軽元素変換を解禁するが、効果はEvolvedSpecies「核変換宿主種」が定着した天体でのみ発揮される。前提となる技術は無く、単独で研究に着手できる。",
		"requires": [],
		"levels": [
			{"cost": 10000.0, "dev_days": 60, "max_z": 20},
		],
	},
	## 変換ロス率を段階的に低減する多段技術（cruising_range等と同じ「絶対値を段階的に
	## 積み増す」パターン）。loss_rateは「変換時に失われる割合」なので低いほど良い。
	"nuclear_probe_mass_production": {
		"id": "nuclear_probe_mass_production", "name": "プローブ量産技術", "branch": "nuclear",
		"desc": "コンタクトプローブの製造精度を高め、核変換時のロス率を段階的に下げる（核変換ブランチ）。",
		"requires": [{"tech_id": "nuclear_probe_civilian", "min_level": 1}],
		"levels": [
			{"cost": 8000.0, "dev_days": 45, "loss_rate": 0.5},
			{"cost": 16000.0, "dev_days": 60, "loss_rate": 0.35},
			{"cost": 30000.0, "dev_days": 75, "loss_rate": 0.2},
		],
	},
	## wiim_024「国家管理品目」設定に準じ、民生グレードよりコスト・開発日数を一段重くする。
	## pressure.mdの政情値等を追加ゲートとする案はdesign/research.md「未確定事項」のまま
	## 据え置き、現時点ではrequires_techのみで解禁する。
	"nuclear_probe_military": {
		"id": "nuclear_probe_military", "name": "核変換プローブ（軍事グレード）", "branch": "nuclear",
		"desc": "重元素まで扱える高精度プローブを実用化する（核変換ブランチ）。Z>50の重元素変換を解禁する。国家管理品目という設定のため民生グレードより重いコストを要する。",
		"requires": [{"tech_id": "nuclear_probe_civilian", "min_level": 1}],
		"levels": [
			{"cost": 40000.0, "dev_days": 90, "max_z": 999},
		],
	},
	## design/galaxy.md「前提技術ノード：FTL通信・FTLエンジン」。この2つが揃うまで
	## 恒星系外へは出られない（片方だけでは出られない）。cosmo_shellよりさらに後半の
	## 到達点という位置づけのため、コスト・開発日数はメガストラクチャー級より一段重くする。
	"ftl_comms": {
		"id": "ftl_comms", "name": "FTL通信", "branch": "galaxy",
		"desc": "恒星系外との通信・信号検知を解禁する（FTL・銀河進出ブランチ）。異星文明の存在を検知できるようになるが、まだ物理的な移動はできない。前提となる技術は無く、単独で研究に着手できる。",
		"requires": [],
		"levels": [
			{"cost": 80000.0, "dev_days": 90},
		],
	},
	"ftl_engine": {
		"id": "ftl_engine", "name": "FTLエンジン", "branch": "galaxy",
		"desc": "恒星系外への物理的な移動（コスモライケンのFTL航法）を解禁する（FTL・銀河進出ブランチ）。本技術が未開発の間は恒星系外へ出られない。",
		"requires": [{"tech_id": "ftl_comms", "min_level": 1}],
		"levels": [
			{"cost": 150000.0, "dev_days": 120},
		],
	},
	## design/galaxy.md「天体航行技術」。short距離ワープドライブ(warp_short)が恒星系内の
	## 移動"日数"をtravel_time_multで縮めるのに対し、こちらは恒星間FTL移動の"日数あたり
	## 資源消費"（未実装のFTLミッションコストで参照予定のftl_cost_per_day_mult）を下げる
	## ——移動時間はそのまま、必要搭載量（EU・金属・レアメタル）だけ減る、という役割分担。
	## FTLエンジンが無ければ短縮する対象（日数コスト）自体が存在しないため、galaxyブランチ
	## の中でもftl_engineより後段に置く。
	"celestial_navigation": {
		"id": "celestial_navigation", "name": "天体航行技術", "branch": "galaxy",
		"desc": "恒星間FTL移動の日数あたり資源消費を抑える航法技術（FTL・銀河進出ブランチ）。FTLエンジン解禁後の運用コストを現実的な範囲に抑えるための技術で、FTL自体を解禁するものではない。",
		"requires": [{"tech_id": "ftl_engine", "min_level": 1}],
		"levels": [
			{"cost": 100000.0, "dev_days": 100, "ftl_cost_per_day_mult": 0.8},
			{"cost": 200000.0, "dev_days": 150, "ftl_cost_per_day_mult": 0.6},
		],
	},
	## design/galaxy.md「コズミックマイス空間展開」。天体依存型・太陽依存型は排他選択
	## （SpaceExpansion.start_deployment()側で一度選んだら変更不可）だが、研究自体は両方
	## 個別に開発できる（どちらを選ぶかは展開開始時、研究時点では決めない）。天体依存型は
	## 「既存インフラの延長」というコンセプト通り太陽依存型よりコストを抑える——design/
	## galaxy.md「解禁条件」の閾値A＜閾値Bという非対称性を、研究蓄積閾値ではなくコストの
	## 非対称性として表現する（research.gdは研究蓄積を実装しない、Phase 1コメント参照）。
	## 天体依存型はさらに「④フェーズ運用実績のある天体が1つ以上」という状態条件を
	## SpaceExpansion.can_start_body_type()で別途チェックする（requiresでは表現できない
	## 天体状態の条件のため、thermal_controlのcan_build_at()と同じ扱い）。
	"space_expansion_body": {
		"id": "space_expansion_body", "name": "宙域展開（天体依存型）", "branch": "galaxy",
		"desc": "母天体のエネルギー収支に依存し、その近傍軌道上に構造物として広がる宙域展開を解禁する（FTL・銀河進出ブランチ）。既存の④フェーズ運用実績を土台にするため、太陽依存型より低コストで着手できる。前提となる技術は無く、単独で研究に着手できる。",
		"requires": [],
		"levels": [
			{"cost": 60000.0, "dev_days": 100},
		],
	},
	"space_expansion_free": {
		"id": "space_expansion_free", "name": "宙域展開（太陽依存型）", "branch": "galaxy",
		"desc": "太陽光のみに依存し、天体の定着状況と無関係に惑星の公転軌道上へリング状展開する宙域展開を解禁する（FTL・銀河進出ブランチ）。天体の巡り合わせから完全に独立する代わり、天体依存型より重いコストを要する。前提となる技術は無く、単独で研究に着手できる。",
		"requires": [],
		"levels": [
			{"cost": 120000.0, "dev_days": 130},
		],
	},
	## cruising_range等と同じ「絶対値を段階的に積み増す」多段技術。area_capは展開面積の
	## 上限（抽象単位）——実際にこの上限まで生成するにはSpaceExpansion.generate_area()の
	## 生成コストを別途払う必要がある（design/galaxy.md「研究による上限解除は『広げてよい
	## 範囲』を決めるだけ」）。
	"space_expansion_area": {
		"id": "space_expansion_area", "name": "宙域展開面積拡張", "branch": "galaxy",
		"desc": "コズミックマイス空間展開の展開面積上限を段階的に引き上げる（FTL・銀河進出ブランチ）。上限を引き上げても、実際に面積を広げるには別途生成コストが要る。",
		"requires": [],
		"levels": [
			{"cost": 20000.0, "dev_days": 60, "area_cap": 10.0},
			{"cost": 40000.0, "dev_days": 90, "area_cap": 25.0},
			{"cost": 70000.0, "dev_days": 120, "area_cap": 50.0},
		],
	},
	## design/research.md「元素鋳造ブランチ」（wiim_124出典）。核変換プローブ（軍事グレード）
	## が前提（design/research.mdの依存関係）。FTL理論導出済み（Research.ftl_unlocked()）・
	## 太陽依存型展開の規模条件はtech.requiresでは表現できない複合条件のため、
	## ElementCasting.can_unlock()側でRESEARCH.level_of("coherent_harvest_array")と
	## 合わせてチェックする。
	"coherent_harvest_array": {
		"id": "coherent_harvest_array", "name": "分散コヒーレント収穫網", "branch": "galaxy",
		"desc": "恒星系規模に分散したカシミール板アレイでゼロ点エネルギーを収穫し、トポロジカル鋳型による元素変換を行う（FTL・銀河進出ブランチ、出典wiim_124）。核変換プローブ（軍事グレード）とFTL理論導出済み・太陽依存型展開の一定規模到達が揃って初めて意味を持つ、終盤の到達点。",
		"requires": [{"tech_id": "nuclear_probe_military", "min_level": 1}],
		"levels": [
			{"cost": 150000.0, "dev_days": 150},
		],
	},
}

var levels: Dictionary = {}  # tech_id -> int（現在のレベル。未開発は0）
var in_progress: Dictionary = {}  # tech_id -> {target_level, days_left, total_days}

func level_of(tech_id: String) -> int:
	return int(levels.get(tech_id, 0))

func max_level(tech_id: String) -> int:
	return TECH.get(tech_id, {}).get("levels", []).size()

## 前提技術のレベル条件を満たしているか（requiresが空なら常にtrue）。
func is_unlocked(tech_id: String) -> bool:
	var tech: Dictionary = TECH.get(tech_id, {})
	if tech.is_empty():
		return false
	for req in tech.get("requires", []):
		if level_of(req.tech_id) < req.min_level:
			return false
	return true

func can_develop(tech_id: String) -> bool:
	if in_progress.has(tech_id):
		return false
	if not is_unlocked(tech_id):
		return false
	var next_level: int = level_of(tech_id) + 1
	if next_level > max_level(tech_id):
		return false
	var cost: float = TECH[tech_id].levels[next_level - 1].cost
	return Economy.total_eu >= cost

func is_in_progress(tech_id: String) -> bool:
	return in_progress.has(tech_id)

func days_left_for(tech_id: String) -> int:
	return int(in_progress.get(tech_id, {}).get("days_left", 0))

## Lv0→Lv1のように1段階だけレベルを上げる。複数レベル一気に、はできない
## （各段階でrequires・costを個別に判定させるため）。コストは即時徴収するが、効果が
## 実際に反映される（levels[]が上がる）のはdev_days日後──tick_day()参照。同じtech_idを
## 重ねて開発することはできない（can_develop()がin_progress中を弾く）。
func develop(tech_id: String) -> bool:
	if not can_develop(tech_id):
		return false
	var next_level: int = level_of(tech_id) + 1
	var level_data: Dictionary = TECH[tech_id].levels[next_level - 1]
	if not Economy.spend(level_data.cost):
		return false
	var days: int = int(level_data.get("dev_days", 0))
	if days <= 0:
		levels[tech_id] = next_level
		tech_developed.emit(tech_id, next_level)
	else:
		in_progress[tech_id] = {"target_level": next_level, "days_left": days, "total_days": days}
		development_started.emit(tech_id, days)
	return true

## Missions.tick_day()と同じ日次パターン。orbit_map.gdの日次ループから呼ぶ。
func tick_day() -> void:
	var completed: Array = []
	for tech_id in in_progress:
		in_progress[tech_id].days_left -= 1
		if in_progress[tech_id].days_left <= 0:
			completed.append(tech_id)
	for tech_id in completed:
		var target_level: int = in_progress[tech_id].target_level
		in_progress.erase(tech_id)
		levels[tech_id] = target_level
		tech_developed.emit(tech_id, target_level)
	day_ticked.emit()

## 現在のレベルのlevels[]エントリが`key`を持つ技術を全て掛け合わせる（同種の効果を持つ
## 技術が将来増えても、個別に条件分岐を足さず対応できるようにする共通ヘルパー）。
func _current_level_effect_product(key: String) -> float:
	var mult: float = 1.0
	for tech_id in TECH:
		var lv: int = level_of(tech_id)
		if lv <= 0:
			continue
		var level_data: Dictionary = TECH[tech_id].levels[lv - 1]
		if level_data.has(key):
			mult *= float(level_data[key])
	return mult

## 移動日数短縮の合成倍率（短距離・中距離ワープドライブ等）。base_unmodified_daysは倍率適用前
## （どの技術も未研究の状態）の区間換算日数（BASE_DAYS込み）。中距離ワープドライブ
## （"warp_mid"）のようにlevels[]エントリがmin_days_thresholdを持つ技術は、base_unmodified_days
## がそれ未満の区間には効かせない──_current_level_effect_product()は「該当キーを持つ技術は
## 常に掛け合わせる」という前提のため、この条件付き除外だけは専用ループにする。
func travel_time_multiplier(base_unmodified_days: float = INF) -> float:
	var mult: float = 1.0
	for tech_id in TECH:
		var lv: int = level_of(tech_id)
		if lv <= 0:
			continue
		var level_data: Dictionary = TECH[tech_id].levels[lv - 1]
		if not level_data.has("travel_time_mult"):
			continue
		var threshold: float = float(level_data.get("min_days_threshold", 0.0))
		if base_unmodified_days < threshold:
			continue
		mult *= float(level_data["travel_time_mult"])
	return mult

## 長距離ワープドライブ開発後、軌道差分日数（raw_days）を指数飽和カーブで圧縮する
## （missions.gd _travel_days_from()から呼ぶ）。travel_time_multiplier()の線形倍率と違い、
## raw_daysがどれだけ大きくてもtravel_saturation_capに漸近するため、天王星以遠に天体が
## 増えても値は際限なく伸びない。未開発なら圧縮せずraw_daysをそのまま返す。
func saturated_raw_days(raw_days: float) -> float:
	var lv: int = level_of("warp_long")
	if lv <= 0:
		return raw_days
	var level_data: Dictionary = TECH["warp_long"].levels[lv - 1]
	var cap: float = float(level_data.get("travel_saturation_cap", 0.0))
	var scale: float = float(level_data.get("travel_saturation_scale", 1.0))
	return cap * (1.0 - exp(-raw_days / scale))

## 適合率算出時、株の耐性値に掛ける合成倍率（菌強化等）。Compat.total_compatibility()参照。
func resistance_multiplier() -> float:
	return _current_level_effect_product("resistance_mult")

## スノーライン以遠の天体にのみ追加で掛かる合成倍率（菌強化Lv3等）。
## Bodies.is_beyond_snow_line()と組み合わせてCompat.effective_compatibility()が使う。
func snow_line_bonus_multiplier() -> float:
	return _current_level_effect_product("snow_line_bonus")

## design/galaxy.md「移動日数に応じた追加コスト」の日数あたりEU・金属・レアメタル係数に
## 掛ける合成倍率（天体航行技術等）。FTLミッションのコスト計算が実装される際に参照する想定
## （現時点ではFTLミッション自体が未実装のため、このgetterは先行して用意してあるだけ）。
func ftl_cost_per_day_multiplier() -> float:
	return _current_level_effect_product("ftl_cost_per_day_mult")

## 移民船1隻あたりの輸送人数（migrant_shipの現在レベルのlevels[]から直接参照）。
## 他の倍率系（_current_level_effect_product）と違い他技術と掛け合わせる値ではないため専用にする。
func population_per_ship() -> float:
	var lv: int = level_of("migrant_ship")
	if lv <= 0:
		return 0.0
	return float(TECH["migrant_ship"].levels[lv - 1].get("population_per_ship", 0.0))

## 未研究時でも月には届く初期値（Bodies.get_distance_from_earth_au("luna")=0.0026AUに
## 余裕を持たせた値）。cruising_range_au()のフォールバックとしてMissionsからも参照される。
const BASE_CRUISING_RANGE_AU := 0.01

## 現在の航続距離（AU）。cruising_range技術のレベルに応じた絶対値（population_per_ship()と
## 同じ理由でmultiplicativeな_current_level_effect_product()は使わない）。Missions側の
## Bodies.get_distance_from_earth_au(body)との比較で到達可否を判定する。
func cruising_range_au() -> float:
	var lv: int = level_of("cruising_range")
	if lv <= 0:
		return BASE_CRUISING_RANGE_AU
	return float(TECH["cruising_range"].levels[lv - 1].get("cruising_range_au", BASE_CRUISING_RANGE_AU))

## design/galaxy.md「前提技術ノード」：FTL通信・FTLエンジンの両方が開発済みかどうか。
## 銀河マップ・恒星系外への移動を解禁するかどうかの判定に使う。
func ftl_unlocked() -> bool:
	return level_of("ftl_comms") > 0 and level_of("ftl_engine") > 0

## design/research.md「核変換プローブブランチ」：民生グレードが研究済みかどうか
## （EvolvedSpecies「核変換宿主種」が効果を発揮するための追加条件、Phase 3で使用予定）。
func nuclear_probe_unlocked() -> bool:
	return level_of("nuclear_probe_civilian") > 0

## 現在変換可能な原子番号の上限。民生グレード未研究なら0（変換不可）、民生グレードのみ
## なら20、軍事グレードまで研究済みなら999（上限なし相当）。cruising_range_au()と同じ
## 「絶対値を段階ごとに上書き」パターン（multiplicativeな_current_level_effect_product()
## は使わない）。
func max_transmutable_z() -> int:
	if level_of("nuclear_probe_military") > 0:
		return int(TECH["nuclear_probe_military"].levels[0].get("max_z", 999))
	if level_of("nuclear_probe_civilian") > 0:
		return int(TECH["nuclear_probe_civilian"].levels[0].get("max_z", 20))
	return 0

## 未研究時のロス率（プローブ量産技術に一切投資していない状態）。核変換プローブ
## （民生グレード）だけを研究した直後の初期値で、BASE_CRUISING_RANGE_AUと同じ
## 「研究前提の技術が無くても最低限成立する」フォールバック値の役割を持つ。
const BASE_TRANSMUTE_LOSS_RATE := 0.7

## 現在の変換ロス率（低いほど良い）。プローブ量産技術のレベルに応じた絶対値
## （cruising_range_au()と同じパターン）。
func transmute_loss_rate() -> float:
	var lv: int = level_of("nuclear_probe_mass_production")
	if lv <= 0:
		return BASE_TRANSMUTE_LOSS_RATE
	return float(TECH["nuclear_probe_mass_production"].levels[lv - 1].get("loss_rate", BASE_TRANSMUTE_LOSS_RATE))

## design/galaxy.md「コズミックマイス空間展開」：型ごとの研究解禁状態。
## SpaceExpansion.can_start_body_type()/can_start_free_type()が呼ぶ。
func space_expansion_body_unlocked() -> bool:
	return level_of("space_expansion_body") > 0

func space_expansion_free_unlocked() -> bool:
	return level_of("space_expansion_free") > 0

## 現在の展開面積上限（抽象単位）。cruising_range_au()と同じ「絶対値を段階ごとに上書き」
## パターン。未研究なら0（＝展開を始めていても生成できる面積が無い）。
func space_expansion_area_cap() -> float:
	var lv: int = level_of("space_expansion_area")
	if lv <= 0:
		return 0.0
	return float(TECH["space_expansion_area"].levels[lv - 1].get("area_cap", 0.0))

## design/research.md「元素鋳造ブランチ」の技術面ゲート（分散コヒーレント収穫網が
## 研究済みか）。FTL理論導出済み・太陽依存型展開の規模条件はElementCasting側で
## 別途チェックする（この関数はTECHレベルの条件のみ）。
func coherent_harvest_array_unlocked() -> bool:
	return level_of("coherent_harvest_array") > 0

## 「ニューゲーム」用。
func reset() -> void:
	levels = {}
	in_progress = {}

func get_save_state() -> Dictionary:
	return {"levels": levels, "in_progress": in_progress}

func load_save_state(data: Dictionary) -> void:
	levels = data.get("levels", {}).duplicate()
	in_progress = data.get("in_progress", {}).duplicate(true)
