extends Node

## TODO.md「イベント実装（ウィンドウ表示）」のうち、まず条件達成型をチュートリアル用の
## チェーンとして実装したもの。events.mdの突発型・条件達成後突発型はまだ含まない
## （将来、CHAINとは別のプールとして追加する想定）。
##
## 各イベントは {id, title, body, requires, check} を持つ。requires=""は開始条件なし
## （自動開始）、それ以外は指定idのイベントが完了済みであることが開始条件になる。
## checkはCallable（引数無し・bool返し）で、現在の達成条件を毎回評価する。
## reward（任意、{eu, metal, rare_metal}）を持たせると、そのイベントが_active_idになった
## 瞬間（_try_start_next()）にEconomy.grant()で加算される――「これから必要になる行動の
## コストを、その行動の指示と同時に渡す」設計（economy.md追記予定）。以前は「1つ前の
## イベントの達成報酬」として渡していたが、プレイヤーから見て「なぜこの報酬がここで
## 貰えるのか」が繋がりにくく、金額を誤ると次の行動に何ヶ月〜何年も待たされる不具合が
## 実プレイで発生した（月への菌の派遣がEU不足で始められない等）。1回のみ加算されるよう
## _rewarded（save_system.gd経由で永続化）で二重付与を防ぐ（load_save_state()は
## _try_start_next()を呼び直すため、ガード無しだとロードのたびに再付与されてしまう）。
##
## 金額の方針：チュートリアル直後の行動（moon_04・moon_05等）はプレイヤーの手が止まらない
## よう満額＋余裕を持たせる。技術開発・建設・移民船（moon_07〜09）のような大きな投資は
## 満額を渡さず一部だけにし、実際の採取・時間経過にも意味を持たせる。
##
## 完全な一本道ではなく、同じrequiresを共有する分岐を許容する（例：mars_06は
## mars_05と同じrequiresのvenus_07とは独立に、プレイヤー操作を待たず自動収束する）。
## _active_id（HUD等が表示する「今の目標」）は分岐が複数同時に成立可能な間、CHAIN内で
## 先に出てくる方だけが選ばれる（_try_start_next()参照）。プレイヤー操作を必要としない
## 背景イベント（mars_06等）は、プレイヤー操作が必要な分岐（venus_07等）より後ろに置くことで
## 「今すぐ何をすればいいか」の表示を占有しないようにする。

signal event_started(event: Dictionary)
signal event_completed(event_id: String)
signal chain_completed()

## constにできない：checkのラムダ（func():...）はコンパイル時定数式として扱われないため
## （GDScriptの制約）。読み取り専用として使うだけなのでstatic varで代用する。
static var CHAIN := [
	{
		"id": "tutorial_01_survey_trojans",
		"title": "チュートリアル：最初の調査",
		"body": "地球圏トロヤ群を調べてみましょう。トロヤ群の点を選択し、詳細パネルから「調査船を送る・新規発見」を実行してください。",
		"requires": "", "target_id": "earth_trojans",
		"check": func() -> bool:
			return Bodies.find_body("earth_trojans").get("discovered", []).size() > 0,
	},
	{
		"id": "tutorial_02_dispatch_trojans",
		"title": "チュートリアル：菌を送る",
		"body": "調査で見つかった天体に菌を送ってみましょう。発見済み天体を1つ選び、「菌を送る」を実行してください。",
		"requires": "tutorial_01_survey_trojans", "target_id": "earth_trojans",
		"check": func() -> bool:
			for d in Bodies.find_body("earth_trojans").get("discovered", []):
				if Colonies.has_colony(d.id):
					return true
			return false,
	},
	{
		"id": "tutorial_03_metal_production",
		"title": "チュートリアル：資源を掘る",
		"body": "菌はエネルギーだけでなく、金属・レアメタルも産出できます。株ごとの得意分野が影響し、代謝株は資源採取が得意です。地球圏（起点）を選び、「増援を送る」で代謝株を送ってみましょう。",
		"requires": "tutorial_02_dispatch_trojans", "target_id": "chronos",
		## chronos限定にすると、プレイヤーが（先の派遣を見越して）代謝株を先に金星・火星へ
		## 直接送った場合にこのイベントだけ永久に未達成のまま残り、check_progress()が
		## _active_idしか見ない実装と組み合わさって以降のチェーン全体が進まなくなる
		## 不具合があった。「任意の天体」まで緩めるとeuropa（最初から代謝株コロニーが
		## 稼働中）で即達成になりチュートリアルとして機能しなくなるため、chronos（指示通り）と
		## venus・mars（後続イベントを見越して先に送った場合）だけを見る。
		"check": func() -> bool:
			for target in ["chronos", "venus", "mars"]:
				for entry in Colonies.get_colony(target).get("species", []):
					if entry.key == "metabolism":
						return true
			return false,
	},
	## 月開拓チェーン（moon_04〜09）：火星テラフォーミングより手前に置く。地球から最も近く
	## 移動コストが最小、かつ月のAXIS_CLASSES（bodies.gd）は重力影響値を火星より意図的に
	## 緩めてあるため、真の第一移民先として無理なく通過できる。ここで金属・レアの採取と
	## 移民の一連の流れ（調査→派遣→備蓄→技術開発→建設→移民船）を一通り経験させることで、
	## 火星到達までに資源がすっからかんになる問題を和らげつつ、火星編（mars_10〜12だった
	## 移民手順）を省略できる──重力順応技術等はここで一度取得すれば天体を問わず使い回せる
	## ため、火星側は「調査・派遣・テラフォーミング」だけに専念できる。
	{
		"id": "moon_04_survey",
		"title": "月開拓：調査",
		"body": "地球から最も近い月を調べましょう。地球圏（起点）を選び、天体名の右にある「衛星ビュー」から月を選び、「調査船を送る」を実行してください。ここまでのチュートリアルでEUを使い切っている頃合いなので、この目標の開始時に調査船ぶんの資金を支給します。",
		"requires": "tutorial_03_metal_production", "target_id": "luna",
		"check": func() -> bool:
			return Bodies.find_body("luna").get("explored", false),
		## Missions.SURVEY_COST(300EU)/SURVEY_METAL_COST(30金属)に少し余裕を持たせた額。
		## チュートリアル終了時点のEU残高は100前後まで落ち込むため（tutorial_0x合計1900EU、
		## 開始2000EU）、この額が無いと調査船すら送れない。金属はEconomy.total_metal=200の
		## 種銭に余裕があるため必須ではないが、探索を重ねて減っていた場合の保険として渡す。
		"reward": {"eu": 500.0, "metal": 40.0, "rare_metal": 0.0},
	},
	{
		"id": "moon_05_dispatch",
		"title": "月開拓：菌を送り込む",
		"body": "月に胞子株・耐久株・代謝株の3株を送ってください（この目標の開始時に3株ぶんの資金を支給します）。真空・低重力への適応が始まり、代謝株の金属・レアメタル産出が本格化します。適合率が低いうちは個体数が減っていくので、菌選択画面で株数を2〜3に増やして送ると、適応が発現するまでの猶予を稼げます（増やした分のコストは自己負担になります）。",
		"requires": "moon_04_survey", "target_id": "luna",
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("luna").get("species", []):
				keys.append(entry.key)
			return "spore" in keys and "armor" in keys and "metabolism" in keys,
		## Missions.DISPATCH_COST(800EU)×3株＝2400EUをほぼ満額まかなう（実プレイで、
		## ここのEU不足のまま待つと数十ヶ月かかる不具合が報告されたため）。金属は
		## DISPATCH_METAL_COST(10)×3＝30をまかなう。3株を超えて追加で送る場合の
		## 上乗せ分は自己負担のまま（無制限に満額保証すると×n機能の駆け引きが消える）。
		"reward": {"eu": 2500.0, "metal": 30.0, "rare_metal": 0.0},
	},
	{
		"id": "moon_06_stockpile",
		"title": "月開拓：資源を溜める",
		"body": "月のコロニーが金属・レアメタルを産出し始めます。ドーム＋居住区の建設費が貯まるまで、時間経過（速度倍率を上げると早く進みます）で待ちましょう。",
		"requires": "moon_05_dispatch", "target_id": "luna",
		"check": func() -> bool:
			return Economy.total_metal >= Habitation.GEODESIC_METAL_COST + Habitation.FACILITIES["habitat"].metal_cost \
				and Economy.total_rare_metal >= Habitation.GEODESIC_RARE_COST + Habitation.FACILITIES["habitat"].rare_cost,
	},
	{
		"id": "moon_07_migration_tech",
		"title": "月移民：技術開発",
		"body": "人類移民には3つの技術が必要です。技術ツリーを開き、重力順応技術・ジオデシックドーム・移民船建造を開発してください（ジオデシックドームは重力順応技術を先に開発しないと選べません）。ここで開発した技術は月に限らず、今後どの天体でも使い回せます。",
		"requires": "moon_06_stockpile", "target_id": "luna",
		"check": func() -> bool:
			return Research.level_of("gravity_adaptation") > 0 \
				and Research.level_of("geodesic_dome") > 0 \
				and Research.level_of("migrant_ship") > 0,
		## 技術3つの合計研究費は6000+4000+5000=15000EU。moon_04・moon_05と違って満額は
		## 渡さない（研究は「時間をかけて投資する」大きな支出として残す方針、chain冒頭の
		## コメント参照）が、実プレイでの想定より passive income が遅い（chronosの初期株の
		## 実際の産出は月数EU〜、数十ヶ月かけて個体数上限に近づくまでは低いまま）と判明した
		## ため、以前よりは厚めにした。
		"reward": {"eu": 3000.0, "metal": 0.0, "rare_metal": 0.0},
	},
	{
		"id": "moon_08_build_dome_and_habitat",
		"title": "月移民：ドームと居住区を建設",
		"body": "月を選び、管理区域欄のエリアグリッドから空きエリアを1つ選んでください。「ジオデシックドームを建設」を実行し、完成を待ってから同じエリアで「居住区を建設」を実行します（どちらも建設には数十日かかります）。",
		"requires": "moon_07_migration_tech", "target_id": "luna",
		## ドーム4000EU＋居住区3000EU＝7000EUの一部（同じく満額は渡さない）。
		"reward": {"eu": 1500.0, "metal": 0.0, "rare_metal": 0.0},
		"check": func() -> bool:
			for a in Habitation.get_zone("luna").areas:
				if a.facility == "habitat":
					return true
			return false,
	},
	{
		"id": "moon_09_send_migrants",
		"title": "月移民：移民船を送る",
		"body": "居住区の準備が整いました。管理区域欄の「移民船を送る」を実行してください。到着すると月に人類の人口が発生します──地球から最も近く、重力の負荷も入門向けに調整された、人類にとって最初の移民先です。",
		"requires": "moon_08_build_dome_and_habitat", "target_id": "luna",
		"check": func() -> bool:
			return Habitation.get_zone("luna").population > 0.0,
		## Missions.MIGRATE_COST(4000EU)/MIGRATE_METAL_COST(300)/MIGRATE_RARE_COST(100)の
		## 一部。金属・レアは月コロニー以外にほぼ稼ぎ手が無いため、EUより手厚めの割合にした。
		"reward": {"eu": 1000.0, "metal": 100.0, "rare_metal": 40.0},
		## 人類として初めての移民成功という節目のため、達成ポップアップ（event_panel.gd
		## _on_event_completed()）を通常のテキストのみの表示より大きくして絵を添える。
		## 他のイベントには無い任意フィールド（無ければ通常表示のまま）。
		"celebration_image": "res://images/moon_migration_touchdown.webp",
		"celebration_body": "月面基地に、人類として初めての定住者が降り立ちました。地球を仰ぎ見るドームの下で、新しい生活が始まります。",
	},
	{
		"id": "mars_00_fungal_prep",
		"title": "火星テラフォーミング：菌強化Lv1",
		## 菌強化（fungal_reinforce）は全株の耐性値を底上げする（compatibility.gd
		## total_compatibility()のResearch.resistance_multiplier()）。火星は複数軸が
		## そこそこ過酷（bodies.gd AXIS_CLASSES["mars"]）で、特に光合成株・代謝株は
		## Lv0のままだと初期適合率が20%を割り込み群崩壊リスクの帯に入りやすいため
		## （Compat.growth_modifier()）、火星到達前にLv1（2000EU、最安）だけは
		## 済ませておく前提にする。Lv2・Lv3は任意（スノーライン超えにはLv3が別途必要、
		## snow_02_fungal_reinforce参照）。
		"body": "火星への定着に備え、技術ツリーで「菌強化」をLv1まで開発してください。全株の耐性値が底上げされ、火星到達直後の適合率が20%を割り込んで個体数が減り始めるリスクを抑えられます。",
		"requires": "moon_09_send_migrants", "target_id": "",
		"check": func() -> bool:
			return Research.level_of("fungal_reinforce") >= 1,
	},
	{
		"id": "mars_04_survey",
		"title": "火星テラフォーミング：調査",
		"body": "月への定着が済んだら、次はいよいよ本格的なテラフォーミング候補、火星です。金星より軸影響値が全体的に低く、扱いやすい入門向けの天体です。火星を選び、「調査船を送る」を実行してください。",
		"requires": "mars_00_fungal_prep", "target_id": "mars",
		"check": func() -> bool:
			return Bodies.find_body("mars").get("explored", false),
	},
	{
		"id": "mars_05_dispatch",
		"title": "火星テラフォーミング：菌を送り込む",
		"body": "火星に光合成株・胞子株・耐久株・代謝株の4株を送ってください（複合適応が無いと個体数が増えても頭打ちになります）。特に光合成株・代謝株は適合率が低く出やすいので、菌選択画面で株数を2〜3に増やして送り、適応が発現するまで個体数が持ちこたえられるようにしましょう。",
		"requires": "mars_04_survey", "target_id": "mars",
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("mars").get("species", []):
				keys.append(entry.key)
			return "photo" in keys and "spore" in keys and "armor" in keys and "metabolism" in keys,
	},
	{
		"id": "venus_07_metabolism_dispatch",
		"title": "金星テラフォーミング：菌を送り込む",
		## requiresはmars_06_terraform_complete（火星の大気収束＝プレイヤー操作不要で
		## 完了まで100+ヶ月かかりうる）ではなく、あえてmars_05_dispatch（火星に菌を
		## 送り終えた時点）にしている。火星の完了待ちで金星の着手までブロックすると、
		## 待機中プレイヤーがその間ずっと何もできない無駄な待ち時間になっていた
		## （火星は以後CHAIN後方のmars_06として、プレイヤー操作を挟まず背景で自動完了する）。
		"body": "火星の次は金星（高温・高圧・強酸性の3軸フル環境）です。金星には最初から耐久株が定着しています。耐久株が生きている状態で胞子株・代謝株を送り「胞子＋耐久＋代謝」の組み合わせが揃うと、金星にいる全ての株（これから送る光合成株も含む）が毎月「適応」の抽選を受けるようになり、環境への耐性値を段階的に獲得していきます（適合率がある時いきなり跳ね上がって見えるのはこの抽選が当たったためです）。金星を選び、「増援を送る」で【必須】光合成株・代謝株・胞子株の3つを送ってください。適合率はかなり低く出ますが、菌選択画面で株数を多め（3〜5）に増やして送れば、適応が発現するまで個体数を持ちこたえさせられます。万一耐久株が全滅していた場合は組み合わせが揃わず適応が一切発現しないため、先に耐久株を送り直してください。火星の大気収束は菌を送り終えていれば背景で並行して進むので、待たずに着手できます。",
		"requires": "mars_05_dispatch", "target_id": "venus",
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("venus").get("species", []):
				keys.append(entry.key)
			return "photo" in keys and "metabolism" in keys and "spore" in keys and "armor" in keys,
	},
	{
		"id": "venus_08_species_emerged",
		"title": "金星テラフォーミング：新種の発現を待つ",
		"body": "定着を維持し続けると、条件が整った株から大気産生種（気温・気圧担当）と硫黄代謝種（酸性担当・EU/金属副収入）が発現します。時間経過（速度倍率を上げると早く進みます）で待ちましょう。",
		"requires": "venus_07_metabolism_dispatch", "target_id": "venus",
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("venus").get("species", []):
				keys.append(entry.key)
			return "atmo_producer" in keys and "sulfur_metabolizer" in keys,
	},
	{
		"id": "venus_09_terraform_complete",
		"title": "金星テラフォーミング：大気収束を待つ",
		## mars_06_terraform_complete同様、「完了」ではなく「待つ」にしている理由は
		## そちらのコメント参照（進行中の間もこのtitleがそのまま表示されるため）。
		"body": "大気産生種・硫黄代謝種の働きで、気温・気圧・酸性が少しずつ地球圏水準へ収束していきます。完了まで、時間経過（速度倍率を上げると早く進みます）で待ちましょう。",
		"requires": "venus_08_species_emerged", "target_id": "venus",
		"check": func() -> bool:
			return Bodies.find_body("venus").get("atmosphere_type", "") == "earth_like",
	},
	{
		"id": "snow_01_mars_shipyard",
		"title": "スノーライン超え：火星に造船所を建設",
		## requiresはmars_05_dispatch（venus_07・mars_06と同じ分岐点）にする。移民船建造技術は
		## moon_07_migration_techで取得済みの前提（天体を問わず使い回せる、moon_07のコメント
		## 参照）だが、火星自身はまだドームを建てていないため、造船所の前にまず（月と同じ手順で）
		## ジオデシックドームが要ることを本文で案内する。venus_07同様、完了までに時間のかかる
		## 他分岐（金星編・火星大気収束）の待機中もプレイヤーが手を動かせるようにする。
		"body": "火星の管理区域にジオデシックドームを建設し（未建設の場合）、同じ管理区域に造船所を建設してください。造船所を持つ天体は、目的地に近ければ地球圏の代わりに出発点として自動的に選ばれます──火星は地球圏より木星圏に近いため、以後の遠征日数が短縮されます。",
		"requires": "mars_05_dispatch", "target_id": "mars",
		"check": func() -> bool:
			for a in Habitation.get_zone("mars").areas:
				if a.facility == "shipyard":
					return true
			return false,
	},
	{
		"id": "snow_02_fungal_reinforce",
		"title": "スノーライン超え：菌強化Lv3",
		## target_idは特定の天体に紐付かない（技術ツリーでの開発のみが必要な行動のため）ので
		## 空のままにする。moon_07_migration_techのようにtarget_idを流用して天体を光らせる
		## 手も検討したが、この技術はスノーライン以遠の全天体に効くため特定の1天体を選ぶと
		## かえって誤解を招くと判断した。
		"body": "技術ツリーで「菌強化」をLv3まで開発してください。Lv3になるとスノーライン（火星と小惑星帯の間）以遠の天体でも追加の耐性ボーナスが働くようになり、実用的な生息が可能になります。",
		"requires": "snow_01_mars_shipyard", "target_id": "",
		"check": func() -> bool:
			return Research.level_of("fungal_reinforce") >= 3,
	},
	{
		"id": "snow_03_survey_ceres",
		"title": "スノーライン超え：ケレスを調査",
		"body": "小惑星帯唯一の準惑星、ケレスを調査しましょう。ケレスを選び、「調査船を送る」を実行してください。",
		"requires": "snow_02_fungal_reinforce", "target_id": "ceres",
		"check": func() -> bool:
			return Bodies.find_body("ceres").get("explored", false),
	},
	{
		"id": "snow_04_jupiter_colonize",
		"title": "スノーライン超え：木星へ定着",
		"body": "木星へ菌を送りましょう。菌強化Lv3の耐性ボーナスがあれば、スノーライン以遠でも十分な適合率を確保できます。木星を選び、「菌を送る」を実行してください。",
		"requires": "snow_03_survey_ceres", "target_id": "jupiter",
		"check": func() -> bool:
			return Colonies.has_colony("jupiter"),
	},
	{
		"id": "mars_06_terraform_complete",
		"title": "火星テラフォーミング：大気収束を待つ",
		## この文言はevent_panel.gdの達成ポップアップ（"達成：%s"）でも使い回されるため、
		## 完了前は「待つ」、達成後は「達成：〜大気収束を待つ」となる。以前はここに
		## 「火星テラフォーミング：完了」を置いていたが、進行中（未達成）の間もこの
		## titleがHUDの「目標：」・detail_panel.gdの🎯ヒント・イベント一覧にそのまま
		## 表示されるため、「まだ終わっていないのに完了と表示される」誤解の原因になっていた
		## （実際にはBodies.apply_terraform_progress()が月0.6%ずつ軸を収束させ、進捗100%で
		## atmosphere_typeがearth_likeになった時点で初めてcheck()がtrueになる）。
		##
		## requiresはmars_05_dispatchのまま（venus_07と同じ）だが、CHAINの末尾に置くことで
		## _try_start_next()がvenus_07側を優先して_active_idに選ぶ（ファイル冒頭コメント
		## 参照）。プレイヤー操作は要らないので、HUDの「今の目標」表示を占有しなくてよい。
		"body": "定着を維持し続けると、光合成株から大気産生種が発現し、火星の大気組成が少しずつ地球型へ収束していきます──大気産生種が発現するまでは進捗が動きません。時間経過（速度倍率を上げると早く進みます）で待ちましょう。金星の作業と並行して進みます。",
		"requires": "mars_05_dispatch", "target_id": "mars",
		"check": func() -> bool:
			return Bodies.find_body("mars").get("atmosphere_type", "") == "earth_like",
	},
]

var _completed: Dictionary = {}
var _active_id: String = ""
var _finished: bool = false
var _rewarded: Dictionary = {}  # event id -> true（開始時報酬を既に付与済みか）

func _ready() -> void:
	_try_start_next()

## 「ニューゲーム」用。
func reset() -> void:
	_completed = {}
	_active_id = ""
	_finished = false
	_rewarded = {}
	_try_start_next()

func current_objective_text() -> String:
	if _active_id == "":
		return ""
	return _find(_active_id).get("title", "")

## overlay_panel.gd「未完了のイベント一覧」用。idを渡さず外部から参照できる公開版の_find()。
func get_event(id: String) -> Dictionary:
	return _find(id)

## event_panel.gd起動時の同期用。Eventsはオートロードなのでシーンより先に_ready()が走り、
## 最初のevent_startedは誰も聞いていない状態で発火済みになる。event_panel.gdは接続後に
## これを呼んで、聞き逃した分を追いつく。
func get_active_event() -> Dictionary:
	if _active_id == "":
		return {}
	return _find(_active_id)

## UI表示用：チェーン全体の状態を返す（[{title, state, requires_title}]）。
## stateは"完了"/"進行中"/"未開始"。requires_titleは未開始の場合に「何を終えれば
## 始まるか」を示すため（空なら前提無し＝順番待ちしているだけ）。
##
## "進行中"はevent.id == _active_idではなく、requiresが満たされているかどうかで判定する。
## 分岐（ファイル冒頭コメント参照）がある場合、_active_idはCHAIN内で先に出てくる方
## （プレイヤー操作が要る方）にしか付かないため、_active_id一致だけで判定すると
## 背景で並行進行中の方（mars_06等）が実際には進行中なのに「未開始・要：（既に完了済の
## イベント）達成」と表示されてしまう（要求は満たしているのに、という誤解の元になる）。
func chain_status() -> Array:
	var result: Array = []
	for event in CHAIN:
		var state: String
		if _completed.has(event.id):
			state = "完了"
		elif event.requires == "" or _completed.has(event.requires):
			state = "進行中"
		else:
			state = "未開始"
		result.append({
			"title": event.title, "body": event.body, "state": state,
			"requires_title": _find(event.requires).get("title", ""),
		})
	return result

## save_system.gd用。
func get_save_state() -> Dictionary:
	return {"completed": _completed, "active_id": _active_id, "finished": _finished, "rewarded": _rewarded}

## save_system.gd用。_active_id・_finishedはセーブから復元せず、_completedだけを
## 復元してから_try_start_next()で毎回組み直す。CHAINにこのセーブ後に新しいイベントが
## 追加されている場合（開発中にイベントを継ぎ足した等）、旧セーブの_active_id/_finishedが
## 空／trueのまま固定化されて新しいイベントが二度と始まらない、という不整合を防ぐため
## （_try_start_next()は_completedにあるIDだけを見て次のイベントを探すので、CHAIN側が
## 伸びていれば自然に拾い直せる）。event_startedの再発火はevent_panel.gd・main.gdの
## 同期のため_try_start_next()内で行われる──_rewarded（付与済みidの記録）は_completedと
## 同様そのまま復元する。これが無いと、ロードのたびに_try_start_next()が同じ_active_idを
## 再度「開始」扱いにして報酬を再付与してしまう（_grant_start_reward()参照）。
func load_save_state(data: Dictionary) -> void:
	_completed = data.get("completed", {})
	_rewarded = data.get("rewarded", {})
	_active_id = ""
	_finished = false
	_try_start_next()

## Missions完了などゲーム状態が変わった後に呼ぶ。_active_idだけでなくCHAIN全体を毎回
## 先頭から見直し、requiresを満たし・check()も真になっているイベントを連鎖的に完了させる。
## 「_active_idの1件だけを見る」実装だと、プレイヤーがガイドの順番通りに進めず先の操作を
## 済ませてしまった場合（例：tutorial_03の指示通りchronosへ送らず、venus_04を見越して
## 金星へ直接代謝株を送った等）、手前のイベントが未達成のまま残り続け、後ろの状態が
## 実際には完了していても永久に気付けなかった（金星テラフォーミングが完了しているのに
## イベント一覧に残り続け、火星のイベントへ進まない不具合の原因）。
##
## ブロックされている（requires未達 or check()がまだfalse）イベントは、以前はそこで
## for文全体をbreakしてスキャンを打ち切っていたが、これだとCHAIN内の分岐（ファイル冒頭
## コメント参照）で、片方が長時間ブロックされている間もう片方が既に完了していても
## 検出できなかった（例：mars_06が収束待ちの間、先に済んだvenus_07が拾われない）。
## continueでその項目だけ読み飛ばし、残り全項目を毎回スキャンすることで、分岐を
## 独立に進行させる。
func check_progress() -> void:
	var advanced := false
	var completed_one := true
	while completed_one:
		completed_one = false
		for event in CHAIN:
			if _completed.has(event.id):
				continue
			if event.requires != "" and not _completed.has(event.requires):
				continue
			if not event.check.call():
				continue
			_completed[event.id] = true
			event_completed.emit(event.id)
			completed_one = true
			advanced = true
	if advanced:
		_try_start_next()

func _find(id: String) -> Dictionary:
	for event in CHAIN:
		if event.id == id:
			return event
	return {}

func _try_start_next() -> void:
	for event in CHAIN:
		if _completed.has(event.id):
			continue
		if event.requires != "" and not _completed.has(event.requires):
			continue
		_active_id = event.id
		_grant_start_reward(event)
		event_started.emit(event)
		return
	_active_id = ""
	if not _finished and _completed.size() > 0:
		_finished = true
		chain_completed.emit()

## _rewardedで一度きりに保証してからEconomy.grant()する（ファイル冒頭コメント参照）。
func _grant_start_reward(event: Dictionary) -> void:
	if _rewarded.has(event.id):
		return
	var reward: Dictionary = event.get("reward", {})
	if reward.is_empty():
		return
	_rewarded[event.id] = true
	Economy.grant(
		float(reward.get("eu", 0.0)), float(reward.get("metal", 0.0)), float(reward.get("rare_metal", 0.0))
	)
