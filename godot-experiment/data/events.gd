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
## 完全な一本道ではなく、同じrequiresを共有する分岐を許容する（例：mars_10_farm_harvestは
## mars_05と同じrequiresのvenus_07_metabolism_dispatchとは独立に進行する）。
## _active_id（HUD等が表示する「今の目標」）は分岐が複数同時に成立可能な間、CHAIN内で
## 先に出てくる方だけが選ばれる（_try_start_next()参照）。プレイヤー操作を必要としない
## 背景イベント（mercury_00_heat_warning等）は、プレイヤー操作が必要な分岐より後ろに
## 置くことで「今すぐ何をすればいいか」の表示を占有しないようにする。

signal event_started(event: Dictionary)
signal event_completed(event_id: String)
signal chain_completed()
## requiresを満たして「進行中」になった全イベントに1回ずつ発火する（_active_idに
## 選ばれるかどうかは問わない）。event_startedは_try_start_next()が選んだ単一の
## _active_idにしか飛ばないため、mercury_00_heat_warning等「あえて後方に置いて
## _active_idを譲る」背景イベント（ファイル冒頭コメント参照）が進行中になっても
## ウィンドウが一切立ち上がらず、プレイヤーがその存在に気付けない問題があった
## （かつては火星テラフォーミングの背景イベントで同じ問題が起きていた、という指摘）。
## event_panel.gdがこれも聞いて同じキューに積むことで、_active_idかどうかに
## 関わらず「進行中になった」ことを漏れなく通知する。
signal event_became_reachable(event: Dictionary)

## constにできない：checkのラムダ（func():...）はコンパイル時定数式として扱われないため
## （GDScriptの制約）。読み取り専用として使うだけなのでstatic varで代用する。
static var CHAIN := [
	## 以前はtutorial_01=調査→02=派遣→03=代謝株を地球圏へ、の順だったが、代謝株
	## （energy_level=3、chronos初期3株の最高値photoと同格の上、metal_level=3・
	## rare_metal_level=2も持つ）を最初に送った方が、その後の調査・派遣コストが掛かる前に
	## 地球圏の月産EUを底上げできる（実測+5EU/月）。加えて代謝株を送るのに事前の調査は
	## 不要（chronosは開始時から探索済み）なため、実質1ステップ早く着手できる。
	## economy.gdの開始EU見直し（総額の恒常的な赤字対策）と合わせて、序盤の資金繰りを
	## 楽にする狙い。
	{
		"id": "tutorial_01_dispatch_metabolism",
		"title": "チュートリアル：地球圏を強化する",
		"body": "まずは地球圏（起点）の菌糸網を強化しましょう。代謝株はエネルギーだけでなく金属・レアメタルの産出も得意です。地球圏（起点）を選び、「増援を送る」で代謝株を送ってみましょう。",
		"requires": "", "target_id": "chronos",
		## detail_panel.gd（action_buttonの発光）・overlay_panel.gd（菌選択画面での
		## 該当株の強調）が参照する。「イベントで触るメニュー・選ぶ菌を光らせておきたい」
		## という要望への対応（PITFALLS.md参照）。hint_speciesが無いイベント（任意の株で
		## 良いtutorial_03等）は強調無しの従来表示のまま。
		"hint_action": "dispatch", "hint_species": ["metabolism"],
		## chronos限定にすると、プレイヤーが先の派遣を見越して代謝株を金星・火星へ直接送った
		## 場合にこのイベントだけ永久に未達成のまま残り、check_progress()が_active_idしか
		## 見ない実装と組み合わさって以降のチェーン全体が進まなくなる不具合があった。
		## 「任意の天体」まで緩めるとeuropa（最初から代謝株コロニーが稼働中）で即達成になり
		## チュートリアルとして機能しなくなるため、chronos（指示通り）とvenus・mars
		## （後続イベントを見越して先に送った場合）だけを見る。
		"check": func() -> bool:
			for target in ["chronos", "venus", "mars"]:
				for entry in Colonies.get_colony(target).get("species", []):
					if entry.key == "metabolism":
						return true
			return false,
	},
	## design/gameloop.md「航続距離」。地球トロヤ群は実距離約1AUで月(0.0026AU)より
	## はるかに遠く、航続距離拡張Lv1（1AU）を開発しないと調査船が届かない。
	##
	## ユーザー指摘（2026-08-10）：「トロヤ調査／月移民／トロヤへ菌を送る／月移民２」の
	## ように月とトロヤの2系統が互い違いに起こっていたため、ここをtutorial_01の直後
	## （トロヤ着手前の技術投資）へ移した。以前はmoon_05_dispatchの直後（月開拓ブロックの
	## 内側）に置いていたが、それだと月開拓の一部→トロヤ→月移民の残り、という順序に
	## なってしまっていた。以後はトロヤ（tutorial_02〜04）が完全に終わるまで月開拓・
	## 月移民（moon_04〜09、moon_07のコメント参照）は一切始まらない一本道になる。
	{
		"id": "tutorial_05_cruising_range",
		"title": "チュートリアル：航続距離を伸ばす",
		"body": "月より遠くへ調査船・移民船を送るには、航続距離を伸ばす技術が必要です。技術ツリーを開き、「航続距離拡張」をLv1まで開発してください。トロヤ群で確保する資源が、この後の月移民・火星・金星のテラフォーミング費用の主な原資になります。",
		## 「いきなりトロヤ群へ向かわせる理由が無い」というユーザー指摘（2026-08-10）への
		## 対応。月移民や火星・金星のテラフォーミングにこれから必要な資源をトロヤ群から
		## 調達する、という動機付けを会話に持たせた。案b（TODO.md「イベントウィンドウの
		## 会話化」）の最初の実例──event.dialogueを直接書いた最初のイベント（他は
		## まだevent.bodyの自動1ターン変換のまま）。bodyはイベント一覧（overlay_panel.gd）
		## 等の非会話表示用に短い要約として残す。
		"dialogue": [
			{"speaker": "navi", "text": "月への移民や、金星・火星のテラフォーミングには、まだ確保していない資源が必要です。"},
			{"speaker": "master", "text": "地球圏だけでは足りないのか？"},
			{"speaker": "navi", "text": "はい。特に金属・レアメタルは、これからの技術開発や建設に対して地球圏の産出だけでは心細い量です。"},
			{"speaker": "navi", "text": "幸い、近くに地球トロヤ群という小天体の集まりがあります。ここを調査して菌を送り、資源採掘船も出せば、月移民や火星・金星の開発費用に充てられます。"},
			{"speaker": "master", "text": "近くにあるなら、すぐ向かえばいいんじゃないか？"},
			{"speaker": "navi", "text": "それが、トロヤ群は月よりずっと遠く、今の航続距離では調査船が届きません。"},
			{"speaker": "navi", "text": "まずは技術ツリーで「航続距離拡張」をLv1まで開発しましょう。開発が終われば、トロヤ群はもちろん、金星・火星方面にも調査船を送れるようになります。"},
			{"speaker": "master", "text": "分かった。まずはそこからだな。"},
		],
		"requires": "tutorial_01_dispatch_metabolism", "target_id": "",
		"hint_tech": [{"tech_id": "cruising_range", "min_level": 1}],
		"check": func() -> bool:
			return Research.level_of("cruising_range") >= 1,
		## cruising_range Lv1のコスト(3000EU)をほぼ満額まかなう。tutorial_01の代謝株派遣
		## （800EU＋10金属）を払った直後の残高でも開発できるようにする額。金属は
		## SURVEY_METAL_COST(30)分を添えて、開発完了後すぐにトロヤ群へ調査船を送れるように
		## する。
		"reward": {"eu": 2500.0, "metal": 30.0, "rare_metal": 0.0},
	},
	{
		"id": "tutorial_02_survey_trojans",
		"title": "チュートリアル：最初の調査",
		"body": "航続距離が伸びたので、地球圏トロヤ群を調べてみましょう。トロヤ群の点を選択し、詳細パネルから「調査船を送る・新規発見」を実行してください。",
		"requires": "tutorial_05_cruising_range", "target_id": "earth_trojans",
		"hint_action": "survey",
		"check": func() -> bool:
			return Bodies.find_body("earth_trojans").get("discovered", []).size() > 0,
		## トロヤ着手をtutorial_01の直後に移した（tutorial_05のコメント参照）ことで、
		## 月開拓ブロックの資金（旧moon_04・moon_05の報酬）がこのトロヤ区間より後ろに
		## 回ったため、ここでSURVEY_COST(300EU)を満額＋余裕をまかなっておく。無いと
		## 続くtutorial_03（菌の派遣・800EU）・tutorial_04（採掘船・300EU）の両方を
		## 資金不足なく行えない。
		"reward": {"eu": 500.0, "metal": 30.0, "rare_metal": 0.0},
	},
	{
		"id": "tutorial_03_dispatch_trojans",
		"title": "チュートリアル：菌を送る",
		"body": "調査で見つかった天体に菌を送ってみましょう。発見済み天体を1つ選び、「菌を送る」を実行してください。",
		"requires": "tutorial_02_survey_trojans", "target_id": "earth_trojans",
		"hint_action": "dispatch",
		"check": func() -> bool:
			for d in Bodies.find_body("earth_trojans").get("discovered", []):
				if Colonies.has_colony(d.id):
					return true
			return false,
	},
	## 資源調査採掘船（Mining/mining.gd）のチュートリアル紹介。
	##
	## ユーザー指摘（2026-08-10）：以前はtutorial_03（菌を送る）と同じrequires
	## （tutorial_02_survey_trojans）を共有する並行分岐だったため、両方が同時に
	## 「到達可能」になっていた。トロヤ群は菌を送るまで未定着の発見天体が残るため、
	## detail_panel.gdの「先に菌を送ってください（未定着の発見天体があります）」
	## 表示（_update_action_button()参照）が出続け、採掘船を送りたいだけなのに
	## 案内が噛み合わない状態になっていた。requiresをtutorial_03_dispatch_trojansに
	## 変更し、菌を送り終えてから採掘を案内する一本道にした。
	##
	## EUを勧める理由：経済シミュレーションで金属・レアメタル狙いの採掘と比較したところ、
	## moon_07以降の資金待ちを短縮する効果はEU狙いが圧倒的に大きかった（moon_07〜09の
	## 支出はEUがほぼ全て律速で、金属・レアは常に潤沢だったため）。採掘船を複数（2〜3隻）
	## 並行して送るとさらに効果が積み上がる。
	{
		"id": "tutorial_04_mining_trojans",
		"title": "チュートリアル：資源を採掘する",
		"body": "トロヤ群には、発見した天体へ菌を送るだけでなく、資源調査採掘船で新しい資源天体を探すこともできます。トロヤ群の点を選択し、詳細パネルから「資源調査採掘船を送る・新規探索」を実行してEUを選んで送ってみましょう（見つかった資源は翌月から追加の収入になり、この先の月移民チェーンの技術開発・建設費用の足しになります）。複数隻を並行して送ると、より早く資金を確保できます。金属・レアメタルは他の産出源で足りることが多いため、まずはEU狙いがおすすめです。",
		"requires": "tutorial_03_dispatch_trojans", "target_id": "earth_trojans",
		"hint_action": "mine",
		"check": func() -> bool:
			for d in Bodies.find_body("earth_trojans").get("discovered", []):
				if not Mining.status_for(d.id).is_empty():
					return true
			return false,
		## ユーザー報告（2026-08-10）：「採掘船を送って待っている間に月が変わってEUが
		## マイナスになる」。地球圏（chronos）は開始時から居住区・農場・発電所等の維持費
		## （約80EU/月、economy.gd冒頭コメント参照）を抱えており、初期株の産出だけでは
		## 恒常的な赤字になる。以前はこの赤字期間中に月開拓（moon_04・05）の収入も並行して
		## 積み上がっていたが、トロヤ・月の順序入れ替え（moon_04のコメント参照）で月開拓が
		## 完全に後ろへ回ったため、tutorial_02〜04（採掘船の移動・探索日数を含めると
		## 1〜2ヶ月規模）の間は赤字を相殺する収入源が無い。ここに採掘船の待ち時間ぶんの
		## 赤字を吸収できるだけの額を渡す。
		"reward": {"eu": 400.0, "metal": 0.0, "rare_metal": 0.0},
	},
	## 月開拓〜月移民（moon_04〜09）：火星テラフォーミングより手前に置く。地球から最も近く
	## 移動コストが最小、かつ月のAXIS_CLASSES（bodies.gd）は重力影響値を火星より意図的に
	## 緩めてあるため、真の第一移民先として無理なく通過できる。ここで金属・レアの採取と
	## 移民の一連の流れ（調査→派遣→技術開発→建設→移民船）を一通り経験させることで、
	## 火星到達までに資源がすっからかんになる問題を和らげつつ、火星編（mars_10〜12だった
	## 移民手順）を省略できる──重力順応技術等はここで一度取得すれば天体を問わず使い回せる
	## ため、火星側は「調査・派遣・テラフォーミング」だけに専念できる。
	##
	## requiresはtutorial_04_mining_trojans（トロヤ群の資源採掘開始）。ユーザー指摘
	## （2026-08-10、tutorial_05のコメント参照）で、月開拓（moon_04〜05）とトロヤが
	## 互い違いに起こらないよう、月開拓〜月移民（moon_04〜09）を丸ごとトロヤの後ろへ
	## 移した。以前は月開拓がtutorial_01の直後（トロヤより前）にあったが、そちらの
	## 資金源だったreward（旧moon_04・moon_05）はtutorial_02・tutorial_05側へ移した。
	{
		"id": "moon_04_survey",
		"title": "月開拓：調査",
		"body": "地球から最も近い月を調べましょう。地球圏（起点）を選び、天体名の右にある「衛星ビュー」から月を選び、「調査船を送る」を実行してください。ここまでのトロヤ群での活動でEUを使い切っている頃合いなので、この目標の開始時に調査船ぶんの資金を支給します。",
		"requires": "tutorial_04_mining_trojans", "target_id": "luna",
		"hint_action": "survey",
		"check": func() -> bool:
			return Bodies.find_body("luna").get("explored", false),
		## Missions.SURVEY_COST(300EU)/SURVEY_METAL_COST(30金属)に少し余裕を持たせた額。
		## この時点では既にトロヤ調査・派遣・採掘（tutorial_02〜04）を終えており、採掘船の
		## 月次収入も乗り始めているはずだが、日数の使い方次第で残高に差が出るため、
		## 以前（月開拓が最初だった頃）と同じ額をそのまま渡す。
		"reward": {"eu": 500.0, "metal": 40.0, "rare_metal": 0.0},
	},
	{
		"id": "moon_05_dispatch",
		"title": "月開拓：菌を送り込む",
		"body": "月に胞子株・耐久株・代謝株の3株を送ってください（この目標の開始時に3株ぶんの資金を支給します）。真空・低重力への適応が始まり、代謝株の金属・レアメタル産出が本格化します。ここではまず1株ずつで様子を見るのがおすすめです（この後の技術開発費に資金を残しておく必要があるため）。個体数が減っていく場合は、菌強化の開発や適応の発現を待つことでも回復します。",
		"requires": "moon_04_survey", "target_id": "luna",
		"hint_action": "dispatch", "hint_species": ["spore", "armor", "metabolism"],
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("luna").get("species", []):
				keys.append(entry.key)
			return "spore" in keys and "armor" in keys and "metabolism" in keys,
		## Missions.DISPATCH_COST(800EU)×3株＝2400EUをほぼ満額まかなう（実プレイで、
		## ここのEU不足のまま待つと数十ヶ月かかる不具合が報告されたため）。金属は
		## DISPATCH_METAL_COST(10)×3＝30をまかなう。3株を超えて追加で送る場合の
		## 上乗せ分は自己負担のまま（無制限に満額保証すると×n機能の駆け引きが消える）。
		##
		## 以前は本文で「適合率が低ければ株数を2〜3に増やす」ことを直接勧めていたが、
		## ユーザー報告（「月に3つの菌を送る時にどれかの個数を2以上にすると、トロヤ群の
		## 調査か菌を送る前にEUが尽きてしまう」）を受けて外した。当時は月開拓
		## （moon_04・05）がトロヤより前にあり、この直後のtutorial_05_cruising_range
		## （3000EU）がこの時点の残高をほぼ全額要求していたため。2026-08-10のトロヤ／
		## 月の順序入れ替え（moon_04のコメント参照）でtutorial_05はトロヤ着手前へ移り、
		## 直後の大きな支出はmoon_07_migration_tech（15000EU、reward3000EUで一部まかなう
		## だけの設計）になった。ここでもまだ多少の余裕しか無いため、積極的に勧める文言は
		## 復活させない。株数を増やす機能自体（自己負担のトレードオフ）は残す。
		"reward": {"eu": 2500.0, "metal": 30.0, "rare_metal": 0.0},
	},
	## ユーザー指摘（2026-08-10）：「トロヤ調査／月移民／トロヤへ菌を送る／月移民２」の
	## ように月とトロヤの2系統が互い違いに起こっていたので、月開拓・月移民は一本の
	## ブロックに纏め、トロヤ（tutorial_02〜04）が完全に終わるまで開始しないようにした。
	## requiresをtutorial_04_mining_trojans（トロヤ群での資源採掘の開始）からmoon_05_dispatch
	## （月開拓ブロックの完了）へ変更──moon_04・moon_05・moon_07〜09が配列順そのままに
	## 連続する一本道になるため、途中で他系統（トロヤ・火星等）のイベントに割り込まれない。
	{
		"id": "moon_07_migration_tech",
		"title": "月移民：技術開発",
		"body": "人類移民には3つの技術が必要です。技術ツリーを開き、重力順応技術・ジオデシックドーム・移民船建造を開発してください。合計15000EUで、この時点では確実に資金が不足します。トロヤ群への追加の採掘船（一時収入）で補いましょう。同じ資源・同じ群を繰り返し探すほど探索日数が伸びるので、複数の群・資源を試すと効率的です。待つ間は右上のスピード調整を上げておきましょう。",
		## ユーザー指摘（2026-08-10）：「月移民の技術3つでは確実に資源が不足するので、
		## トロヤ群への採掘船を勧める・採掘回数が増えるほど探索日数が伸びることを説明・
		## 実施後はスピード調整で高速にしておくことを勧める」に対応。search_attempts
		## がswarm×resource_key単位でGROWTH_RATE=1.4の指数で伸びる仕様（mining.gd参照）を
		## 明示し、同じ場所への連投だけに頼らないよう案内する。
		"dialogue": [
			{"speaker": "navi", "text": "移民には3つの技術が必要です。重力順応技術・ジオデシックドーム・移民船建造、合計で15000EU。この時点の資金では確実に足りません。"},
			{"speaker": "master", "text": "足りない分はどうする？"},
			{"speaker": "navi", "text": "トロヤ群へ追加の資源調査採掘船を送るのがおすすめです。一時収入ですが、技術開発の間の資金源になります。"},
			{"speaker": "navi", "text": "ただし、同じ資源を同じ群で繰り返し探すほど、次の探索にかかる日数が長くなっていきます。何度も送るなら、複数の群や別の資源も試すと効率的です。"},
			{"speaker": "master", "text": "時間がかかりそうだな。"},
			{"speaker": "navi", "text": "その間は、右上のスピード調整を上げておくと待ち時間を短縮できます。技術開発・採掘船の到着を待つ間は上げたままにしておきましょう。"},
		],
		"requires": "moon_05_dispatch", "target_id": "luna",
		## overlay_panel.gd「技術ツリーで対象ツリーを光らせる」用。research.gd TECH側の
		## requires配列と同じ{tech_id, min_level}形式にしてある。まだmin_level未満の
		## ノードだけを光らせる（既に満たした技術は光らせない、_refresh_tech_graph_status()
		## 参照）。
		"hint_tech": [
			{"tech_id": "gravity_adaptation", "min_level": 1},
			{"tech_id": "geodesic_dome", "min_level": 1},
			{"tech_id": "migrant_ship", "min_level": 1},
		],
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
		"body": "居住区の準備が整いました。管理区域欄の「移民船を送る」を実行してください。到着すると月に人類の人口が発生します。なお、恒常収入が+400EU/月未満の間は送れません（採掘船の一時収入は含みません）。足りない場合はトロヤ群の菌の増強、または月への代謝株の追加派遣で恒常収入を増やしてください。",
		## ユーザー指摘（2026-08-10）：+400EU/月の条件を単に伝えるだけで、足りない場合の
		## 具体的な対処が案内されていなかった。恒常収入（採掘船を除く）を増やす2つの手段
		## （トロヤ群の菌の再定着・月への代謝株の追加派遣）を会話に落とし込んだ。
		## overlay_panel.gdの「恒常収入」欄split（economy.gd steady_monthly_income()）と
		## 対になる案内。
		"dialogue": [
			{"speaker": "navi", "text": "ドームと居住区が完成しました。管理区域欄の「移民船を送る」から、いつでも移民船を出せます。"},
			{"speaker": "master", "text": "すぐ送っていいのか？"},
			{"speaker": "navi", "text": "恒常収入が+400EU/月に届いていない場合は送れません。移民先の維持費も上乗せされるため、赤字ギリギリで移民すると後で資金不足に陥りやすいための安全策です。"},
			{"speaker": "navi", "text": "収支一覧の「恒常収入」を見てください。採掘船の「一時収入」は埋蔵量が尽きると終わってしまうので、この判定には含めていません。"},
			{"speaker": "master", "text": "恒常収入が足りない場合はどうすればいい？"},
			{"speaker": "navi", "text": "方法は大きく2つあります。"},
			{"speaker": "navi", "text": "1つ目は、トロヤ群の発見天体に胞子株・耐久株・代謝株の3株を送ることです。以前送った菌はそろそろ数が減っているはずなので、3株を揃えて送り直すと定着しやすくなります。"},
			{"speaker": "navi", "text": "2つ目は、月へ代謝株をさらに送ることです。代謝株はまだ個体数が少ないため、株数を増やして送るとその分収入が増えます。"},
			{"speaker": "master", "text": "両方合わせるとどれくらい掛かる？"},
			{"speaker": "navi", "text": "株数を目安に5つ増やすなら、1株あたり800EUで合計4000EU程度です。資金が足りなければ、速度を上げて時間を進め、資源を貯めてから実行してください。"},
		],
		"requires": "moon_08_build_dome_and_habitat", "target_id": "luna",
		"hint_action": "migrate",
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
	## 農場収穫イベント（design/habitation.md「不満」「暴動イベント」開発時の追加要望：
	## 移民イベントで居住区・造船所以外の建物の役割も示したい、に対応）。mars_00_fungal_prep
	## と同じrequires（moon_09_send_migrants）を共有するが、あえてこちらを先に置く。
	## CHAIN後方（mars_10/venus_10と同じ並び）に置いていた旧版は、requiresを満たした瞬間
	## _try_start_next()がより手前にあるmars_00_fungal_prep等を_active_idに選んでしまい、
	## 「農場を建てよう」という案内が一度もHUDに表示されないまま背景で完了する不具合が
	## あった。月移民はチュートリアルの一直線の流れなので、農場を建てるまでこちらを
	## _active_idに留める（mars_10/venus_10は移民自体が自由操作任せで、同じ扱いにすると
	## 逆にvenus_07等をいつまでも塞いでしまうため、そちらは後方に置いたまま据え置く）。
	{
		"id": "moon_10_farm_harvest",
		"title": "月移民：農場の役割",
		## 居住区のエリア（moon_08で作った1エリア目）は既にジオデシックドームで埋まっている
		## ため、農場は「別のエリアに新しいドームを建ててから」でないと着工できない
		## （施設はarea_has_terasphere()を満たすエリアにしか建てられない、can_build_at()参照）。
		## この「農場にも専用ドームが要る」という隠れコストにプレイヤーが気付けず、資金不足で
		## 暴動まで間に合わないという指摘が実際にあったため、本文で明示する。
		"body": "月の管理区域で、空いている別のエリアにジオデシックドームを建設し、同じエリアに農場を建設してください（居住区のエリアは既にドームで埋まっているため、農場には新しいドームが必要です）。農場を建設すると、食料の星間流通コストが解消されるだけでなく、住民の定着が進みやすくなります（食料不足による暴動の猶予期間は移民から6ヶ月です）。",
		"requires": "moon_09_send_migrants", "target_id": "luna",
		## GEODESIC_COST(4000EU/100金属/30レア)＋Habitation.FACILITIES["farm"]（2500EU/60金属/
		## 10レア）＝6500EU/160金属/40レアを満額＋余裕で覆う。以前は農場単体（2500EU）分しか
		## 見ておらず、「農場にも専用ドームが要る」という隠れコストを見落として資金不足の
		## まま暴動化する不具合があった（実プレイでの指摘・実際に経済シミュレーションで
		## 再現・確認済み）。
		"reward": {"eu": 7000.0, "metal": 170.0, "rare_metal": 45.0},
		"check": func() -> bool:
			for a in Habitation.get_zone("luna").areas:
				if a.facility == "farm":
					return true
			return false,
		"celebration_body": "農場の収穫が安定し、月面基地に追加の定住者が加わりました。",
	},
	## design/gameloop.md「航続距離」・events.gd並行進行方針。火星チェーン（mars_04〜）の
	## 入口。金星チェーン（venus_07〜）はガイド上requires: mars_05_dispatch（火星の基本定着
	## 完了）で一本化してあるため、このイベント自体は直接requiresにはならないが、菌強化Lv1は
	## 金星到達時にも効くため引き続き案内文で触れる（自由操作で金星へ先回りするプレイヤーにも、
	## 先に済ませておくことを推奨する形）。
	##
	## requiresは以前tutorial_03_dispatch_trojans（トロヤ群への菌の派遣完了）だったが、
	## moon_07_migration_techも同じtutorial_03をrequiresにしていたため、「トロヤ群に菌を
	## 送った途端に採掘・月移民・火星の3イベントが同時に開いてしまう」という指摘があった。
	## 「火星は月移民チェーンの後で良い」との判断で、requiresをmoon_09_send_migrants
	## （月開拓チェーンの完了）へ変更した。moon_10_farm_harvest・federation_00_formedと
	## 同じrequiresを共有することになるが、CHAIN内の物理的な並び順（moon_10→mars_00→
	## …→federation_00の順）で_active_idの奪い合いを避ける既存の仕組みがそのまま働く
	## （moon_10_farm_harvestのコメント参照）。
	{
		"id": "mars_00_fungal_prep",
		"title": "火星テラフォーミング：菌強化Lv1",
		## 菌強化（fungal_reinforce）は全株の耐性値を底上げする（compatibility.gd
		## total_compatibility()のResearch.resistance_multiplier()）。火星・金星は複数軸が
		## そこそこ過酷（bodies.gd AXIS_CLASSES["mars"/"venus"]）で、特に光合成株・代謝株は
		## Lv0のままだと初期適合率が20%を割り込み群崩壊リスクの帯に入りやすいため
		## （Compat.growth_modifier()）、到達前にLv1（2000EU、最安）だけは済ませておく前提に
		## する。Lv2・Lv3は任意（スノーライン超えにはLv3が別途必要、snow_02_fungal_reinforce
		## 参照）。
		"body": "火星への定着に備え、技術ツリーで「菌強化」をLv1まで開発してください。全株の耐性値が底上げされ、到達直後の適合率が20%を割り込んで個体数が減り始めるリスクを抑えられます（同じ耐性ボーナスは金星にも効くので、先に済ませておくと安全です）。",
		## 月開拓チェーン（moon_04〜09）が完了した後に置く（「火星イベントは月移民が
		## 済んだ後」、requires変更の経緯は上のコメント参照）。
		"requires": "moon_09_send_migrants", "target_id": "",
		"hint_tech": [{"tech_id": "fungal_reinforce", "min_level": 1}],
		"check": func() -> bool:
			return Research.level_of("fungal_reinforce") >= 1,
	},
	{
		"id": "mars_04_survey",
		"title": "火星テラフォーミング：調査",
		"body": "月への定着が済んだら、次はいよいよ本格的なテラフォーミング候補、火星です。金星より軸影響値が全体的に低く、扱いやすい入門向けの天体です。火星を選び、「調査船を送る」を実行してください。",
		"requires": "mars_00_fungal_prep", "target_id": "mars",
		"hint_action": "survey",
		"check": func() -> bool:
			return Bodies.find_body("mars").get("explored", false),
	},
	{
		"id": "mars_05_dispatch",
		"title": "火星テラフォーミング：菌を送り込む",
		"body": "火星に光合成株・胞子株・耐久株・代謝株の4株を送ってください（複合適応が無いと個体数が増えても頭打ちになります）。特に光合成株・代謝株は適合率が低く出やすいので、菌選択画面で株数を2〜3に増やして送り、適応が発現するまで個体数が持ちこたえられるようにしましょう。",
		"requires": "mars_04_survey", "target_id": "mars",
		"hint_action": "dispatch", "hint_species": ["photo", "spore", "armor", "metabolism"],
		"check": func() -> bool:
			var keys: Array = []
			for entry in Colonies.get_colony("mars").get("species", []):
				keys.append(entry.key)
			return "photo" in keys and "spore" in keys and "armor" in keys and "metabolism" in keys,
	},
	{
		"id": "venus_07_metabolism_dispatch",
		"title": "金星テラフォーミング：菌を送り込む",
		## requiresはmars_05_dispatch（火星の基本定着完了、mars_10と同じ分岐点）にする。
		## 以前はsnow_04_jupiter_colonize（火星スノーラインチェーンの末尾）まで一本化していたが、
		## 経済シミュレーションで検証したところ、木星到達には航続距離Lv2・Lv3の研究
		## （合計18000EU、無報酬）に加えて木星への輸送だけで片道約270日（chronos発、造船所
		## 経由でも約249日）かかり、スノーラインチェーン全体（snow_01〜04、無報酬の投資が
		## 合計4万EU超）を終えるまで金星の「次の目標」表示が一切出ない計算になった。金星は
		## 地球からの実距離が火星より近く（galaxy.md基準で0.28AU、火星0.53AUより近い）、
		## 必要な航続距離もLv1のまま（月チェーン内で既に解禁済み）で足りるため、はるかに
		## 遠く高価な木星到達を経由してから案内するのは目的地の距離感と逆転していた。
		## snow_01側のrequiresをこのイベント（venus_07）に変更することで、「金星と火星
		## スノーラインチェーンを同時に追わせない」という一本道の狙いは維持したまま、
		## 近くて安い金星を先に、遠くて高い木星を後に、という順序へ入れ替える
		## （allow_early_completionは、以前mars_00_fungal_prep直下にあった頃からの名残りで、
		## 自由操作で先回りしたプレイヤーを待たせない効果は変わらず持たせておく）。
		"body": "火星への定着が一段落したら、金星（高温・高圧・強酸性）にも着手しましょう。耐久株は定着済み。金星を選び「増援を送る」で光合成株・代謝株・胞子株の3つを送ってください。\n\n耐久株が生きた状態でこの3株が揃うと、金星の全株が毎月「適応」の抽選を受けて耐性値を獲得していきます。適合率が急に跳ね上がるのはこの抽選に当たった時です。\n\n適合率は最初かなり低く出ます。菌選択画面で株数を多め（3〜5）に増やして送ると、発現まで持ちこたえやすくなります。耐久株が全滅していた場合は組み合わせが揃わないため、先に送り直してください。",
		"requires": "mars_05_dispatch", "target_id": "venus",
		"allow_early_completion": true,
		"hint_action": "dispatch", "hint_species": ["photo", "metabolism", "spore"],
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
		## この文言はevent_panel.gdの達成ポップアップ（"達成：%s"）でも使い回されるため、
		## 完了前は「待つ」、達成後は「達成：〜大気収束を待つ」となる。ここに「完了」を
		## 置くと、進行中（未達成）の間もこのtitleがHUDの「目標：」・detail_panel.gdの
		## 🎯ヒント・イベント一覧にそのまま表示され、「まだ終わっていないのに完了と
		## 表示される」誤解の原因になる（実際にはBodies.apply_terraform_progress()が
		## 軸を収束させ、atmosphere_typeがearth_likeになった時点で初めてcheck()が
		## trueになる）。
		"body": "大気産生種・硫黄代謝種の働きで、気温・気圧・酸性が少しずつ地球圏水準へ収束していきます。完了まで、時間経過（速度倍率を上げると早く進みます）で待ちましょう。",
		"requires": "venus_08_species_emerged", "target_id": "venus",
		"check": func() -> bool:
			return Bodies.find_body("venus").get("atmosphere_type", "") == "earth_like",
	},
	{
		"id": "snow_01_mars_shipyard",
		"title": "スノーライン超え：火星に造船所を建設",
		## requiresはvenus_07_metabolism_dispatch（金星への菌の送り込み完了）にする。以前は
		## mars_05_dispatchだったが、経済シミュレーションで検証したところ、木星到達を含む
		## snow_01〜04の投資（航続距離Lv2・Lv3＋ドーム＋造船所＋菌強化Lv2・Lv3、無報酬で
		## 合計4万EU超）を金星より先に案内すると、木星（片道輸送だけで約249〜270日、
		## 実距離4.2AU）を経由しないと金星（実距離0.28AU、火星より近い）の案内が出ない
		## という距離感の逆転が起きていた（詳細はvenus_07_metabolism_dispatchのコメント参照）。
		## 「金星と火星スノーラインチェーンを同時に追わせない」という一本道の狙いは維持した
		## まま、近くて安い金星を先に、遠くて高い木星圏をこちらへ後回しにする。移民船建造
		## 技術はmoon_07_migration_techで取得済みの前提（天体を問わず使い回せる、moon_07の
		## コメント参照）だが、火星自身はまだドームを建てていないため、造船所の前にまず
		## （月と同じ手順で）ジオデシックドームが要ることを本文で案内する。
		"body": "金星への着手が一段落したら、火星の管理区域にジオデシックドームを建設し（未建設の場合）、同じ管理区域に造船所を建設してください。造船所を持つ天体は、目的地に近ければ地球圏の代わりに出発点として自動的に選ばれます──火星は地球圏より木星圏に近いため、以後の遠征日数が短縮されるだけでなく、航続距離もそこからの距離で判定されるようになります。",
		"requires": "venus_07_metabolism_dispatch", "target_id": "mars",
		"check": func() -> bool:
			for a in Habitation.get_zone("mars").areas:
				if a.facility == "shipyard":
					return true
			return false,
	},
	## 火星に造船所ができても、ケレス（地球からの実距離約1.8AU）は航続距離Lv1（1AU）の
	## ままでは届かない（火星起点でも約1.2AU）。以前はこのチェーンに航続距離拡張への
	## 言及が一切無く、tutorial_05_cruising_range（Lv1）と同じ扱いをケレス到達前に
	## 挟んでいなかったため、ガイド通り進めたプレイヤーが理由の説明も無いまま
	## 「調査船を送る」ボタンが無効化されて詰まる不具合があった（ユーザー報告
	## 2026-08-10）。tutorial_05と同じ立て付け（会話でLvアップを明示案内）で追加する。
	{
		"id": "snow_02_cruising_range",
		"title": "スノーライン超え：航続距離拡張Lv2",
		"body": "小惑星帯・ケレスは、火星の造船所を出発点にしても現在の航続距離（Lv1）では届きません。技術ツリーで「航続距離拡張」をLv2まで開発してください。",
		"dialogue": [
			{"speaker": "navi", "text": "火星に造船所ができたので、この先は地球ではなく火星が出発点になります。"},
			{"speaker": "master", "text": "なら、もうケレスにも届くんじゃないか？"},
			{"speaker": "navi", "text": "いえ、火星を出発点にしても、ケレスまではまだ現在の航続距離（Lv1）では足りません。"},
			{"speaker": "navi", "text": "技術ツリーで「航続距離拡張」をLv2まで開発してください。開発が終われば、小惑星帯・ケレスまで届くようになります。"},
		],
		"requires": "snow_01_mars_shipyard", "target_id": "",
		"hint_tech": [{"tech_id": "cruising_range", "min_level": 2}],
		"check": func() -> bool:
			return Research.level_of("cruising_range") >= 2,
	},
	{
		"id": "snow_03_fungal_reinforce",
		"title": "スノーライン超え：菌強化Lv3",
		## target_idは特定の天体に紐付かない（技術ツリーでの開発のみが必要な行動のため）ので
		## 空のままにする。moon_07_migration_techのようにtarget_idを流用して天体を光らせる
		## 手も検討したが、この技術はスノーライン以遠の全天体に効くため特定の1天体を選ぶと
		## かえって誤解を招くと判断した。
		"body": "技術ツリーで「菌強化」をLv3まで開発してください。Lv3になるとスノーライン（火星と小惑星帯の間）以遠の天体でも追加の耐性ボーナスが働くようになり、実用的な生息が可能になります。",
		"requires": "snow_02_cruising_range", "target_id": "",
		"hint_tech": [{"tech_id": "fungal_reinforce", "min_level": 3}],
		"check": func() -> bool:
			return Research.level_of("fungal_reinforce") >= 3,
	},
	{
		"id": "snow_04_survey_ceres",
		"title": "スノーライン超え：ケレスを調査",
		"body": "小惑星帯唯一の準惑星、ケレスを調査しましょう。ケレスを選び、「調査船を送る」を実行してください。",
		"requires": "snow_03_fungal_reinforce", "target_id": "ceres",
		"check": func() -> bool:
			return Bodies.find_body("ceres").get("explored", false),
	},
	## snow_02_cruising_rangeと同じ理由の埋め合わせ。木星（地球からの実距離約4.2AU）は
	## 航続距離Lv3（5AU）が必要だが、火星の造船所を出発点にしても約3.7AUあり、Lv2までは
	## 届かない。ケレス到達（snow_04）をきっかけに次の壁を案内する──ユーザー提案
	## （2026-08-10）通り、ケレス到着後というタイミングでLv3開発イベントを挟む。
	{
		"id": "snow_05_cruising_range",
		"title": "スノーライン超え：航続距離拡張Lv3",
		"body": "木星は、火星の造船所を出発点にしても現在の航続距離（Lv2）ではまだ届きません。技術ツリーで「航続距離拡張」をLv3まで開発してください。",
		"dialogue": [
			{"speaker": "navi", "text": "ケレスまで到達しました。次はいよいよ木星圏です。"},
			{"speaker": "master", "text": "火星の造船所からなら、もう届くんじゃないか？"},
			{"speaker": "navi", "text": "いえ、火星を出発点にしても木星まではまだ現在の航続距離（Lv2）では足りません。"},
			{"speaker": "navi", "text": "技術ツリーで「航続距離拡張」をLv3まで開発してください。開発が終われば、木星圏まで届くようになります。"},
		],
		"requires": "snow_04_survey_ceres", "target_id": "",
		"hint_tech": [{"tech_id": "cruising_range", "min_level": 3}],
		"check": func() -> bool:
			return Research.level_of("cruising_range") >= 3,
	},
	## 木星到達（snow_05）後、実際に長距離を移動する前に短距離ワープドライブを挟む
	## （ユーザー提案2026-08-11）。warp_short（research.gd「宇宙特有技術」ブランチ最初の
	## ノード）はrequires=[]で最初からアンロック済みだが、CHAIN中で一度も案内されて
	## いなかった（TODO.md「技術ツリー（宇宙特有技術ブランチ）」参照）。木星圏は
	## 地球発は元より、火星の造船所を経由しても片道200日を超えることがあり、warp_short
	## （travel_time_mult=0.6、軌道差分にのみ効きBASE_DAYSは対象外）で大きく短縮できる。
	## 次のsnow_07（木星へ菌を送る）の輸送日数自体を短縮する狙いで、木星到達より前に置く。
	{
		"id": "snow_06_warp_drive",
		"title": "スノーライン超え：短距離ワープドライブ",
		"body": "木星は近づいても遠い天体です。技術ツリーで「短距離ワープドライブ」を開発すると、軌道差による移動日数を短縮できます。",
		"dialogue": [
			{"speaker": "navi", "text": "木星圏はようやく届く距離になりましたが、実際の移動日数はまだかなり長いままです。"},
			{"speaker": "master", "text": "どれくらい掛かるんだ？"},
			{"speaker": "navi", "text": "火星の造船所を経由しても、片道200日を超えることがあります。"},
			{"speaker": "navi", "text": "技術ツリーで「短距離ワープドライブ」を開発すれば、軌道差による移動日数を6割まで短縮できます。積み込み等の固定日数には効きませんが、長距離ほど効果は大きくなります。"},
			{"speaker": "master", "text": "それなら先に開発しておいた方が良さそうだな。"},
		],
		"requires": "snow_05_cruising_range", "target_id": "",
		"hint_tech": [{"tech_id": "warp_short", "min_level": 1}],
		"check": func() -> bool:
			return Research.level_of("warp_short") >= 1,
	},
	## ユーザー指摘（2026-08-11）：木星本体はradius_kmを持たないガス惑星のため
	## area_count()が最小値1にしかならず、月・火星・金星のような本格的な移民先には
	## 構造的に向かない。一方、衛星（エウロパ4・イオ5・カリスト6・ガニメデ7エリア）は
	## 定着候補として十分な広さがある。本文で「木星本体は資源採取拠点、本命は衛星」という
	## 位置づけを明示し、次のsnow_08（エウロパ造船所）・snow_09（衛星への移民）に繋げる。
	{
		"id": "snow_07_jupiter_colonize",
		"title": "スノーライン超え：木星へ定着",
		"body": "木星へ菌を送りましょう。菌強化Lv3の耐性ボーナスがあれば、スノーライン以遠でも十分な適合率を確保できます。木星本体は固体面が無いため、主に大気圏でのガス資源採取拠点として活用します──本格的な定着先は、この後で整備する衛星になります。木星を選び、「菌を送る」を実行してください。",
		"requires": "snow_06_warp_drive", "target_id": "jupiter",
		"check": func() -> bool:
			return Colonies.has_colony("jupiter"),
	},
	## ユーザー提案（2026-08-11）：「木星のエウロパに造船所を作ろう。既に菌が定着している
	## ため作りやすい。造船所を作ったら他の衛星も調査してみよう。スノーライン以遠の攻略にも
	## 必須」。エウロパはtutorial_01のコメント通りゲーム開始時から代謝株コロニーが稼働中
	## だが、can_build_geodesic_at()/can_build_at()にhabitation.gd側で航続距離チェックを
	## 追加した（同じくユーザー指摘：ドーム完成後すぐ造船所が建てられてしまう抜け穴だった）
	## ため、木星圏の航続距離（snow_05）が解放されるまでは実際には建設できない。
	## エウロパの造船所は軌道月数142.3（木星と同じ、host_id経由）で、土星(353.5)・
	## 天王星(1008.2)・海王星(1977.5)方面への出発点として火星(22.6)よりずっと近くなり、
	## 以降のsnow_10〜のLv4〜6区間で実際に出発点として選ばれるようになる。
	{
		"id": "snow_08_europa_shipyard",
		"title": "スノーライン超え：エウロパに造船所を",
		"body": "木星の衛星エウロパには、最初から代謝株コロニーが定着しています。ジオデシックドームと造船所を建設しましょう。造船所ができたら、残る衛星（イオ・ガニメデ・カリスト）もすべて調査してみてください（探査は片道10日程度です）。エウロパの造船所は、この先スノーライン以遠を攻略するうえでも要になります。",
		"dialogue": [
			{"speaker": "navi", "text": "木星の衛星エウロパには、最初から代謝株コロニーが定着しています。ここにジオデシックドームと造船所を建てましょう。"},
			{"speaker": "master", "text": "もう定着済みなら話が早いな。"},
			{"speaker": "navi", "text": "はい。造船所ができたら、残る3つの衛星──イオ・ガニメデ・カリスト──もすべて調査してみてください。探査は片道10日程度で済みます。"},
			{"speaker": "navi", "text": "エウロパの造船所は、土星・天王星・海王星方面への出発点としても火星よりずっと近くなります。この先のスノーライン以遠の攻略にも欠かせません。"},
		],
		"requires": "snow_07_jupiter_colonize", "target_id": "europa",
		"check": func() -> bool:
			for a in Habitation.get_zone("europa").areas:
				if a.facility == "shipyard":
					return true
			return false,
	},
	## ユーザー提案（2026-08-11）：「惑星連盟に木星の加入を。木星の衛星の何れかに移民船で
	## 到達する」。ただし「加入は連盟発足後でないと発生しないように」という指摘の通り、
	## checkにFederation.formed（federation_00_formedの完了で立つ）を明示的に含める──
	## requiresは直前のsnow_08_europa_shipyardのまま（CHAIN上の一本道の位置づけ）だが、
	## それだけでは連盟発足（moon・火星・金星の人口条件）を保証しないため、二重の条件に
	## なる。通常のプレイでは連盟はこの時点までにほぼ確実に発足済みだが、稀に火星・金星の
	## 移民を後回しにしたまま木星圏まで進んだ場合、連盟発足を待つ形になる。
	{
		"id": "snow_09_federation_jupiter",
		"title": "惑星連盟：木星圏の加入",
		"body": "木星のいずれかの衛星に移民船で人類を送りましょう。木星圏が連盟の版図に加わります。スノーライン以遠の管理区域は連盟の通信網から外れやすいため、定着後は通信中継施設の増設も検討してください。",
		"dialogue": [
			{"speaker": "navi", "text": "エウロパの拠点が整いました。いよいよ木星のいずれかの衛星に、人類を移民させてみましょう。"},
			{"speaker": "master", "text": "定着すればどうなる？"},
			{"speaker": "navi", "text": "月・火星・金星に続いて、木星圏も惑星連盟の版図に加わります。ただしスノーライン以遠の管理区域は、地球圏からの通信網（中継施設1つで届く範囲）の外側になるため、その天体自身に通信中継施設が無いと連盟の信頼度が下がり続けてしまいます。"},
			{"speaker": "master", "text": "エウロパの造船所とは別に、中継施設も要るということか。"},
			{"speaker": "navi", "text": "その通りです。移民が済んだら、忘れずに建設しておきましょう。"},
		],
		"requires": "snow_08_europa_shipyard", "target_id": "",
		"check": func() -> bool:
			if not Federation.formed:
				return false
			for moon_id in ["io", "europa", "ganymede", "callisto"]:
				if Habitation.get_zone(moon_id).population > 0.0:
					return true
			return false,
		"celebration_body": "木星圏に人類の版図が広がりました。地球を盟主とする惑星連盟は、スノーラインを越えてなお勢力を伸ばしています。",
	},
	## snow_02_cruising_range／snow_05_cruising_rangeと同じ理由の埋め合わせを土星・
	## 天王星・海王星以遠にも延長する（ユーザー提案2026-08-10：「木星の次はLv4→土星、
	## 土星の次はLv5→天王星、という具合に、到達した天体をきっかけに次のLvイベントを
	## 起こす」）。それまでは木星到達（snow_06）でCHAINが終わっており、土星以遠は
	## ガイド無しの自由操作任せになっていた。地球からの実距離は土星が約8.5AU
	## （Lv4=10AUで届く）・天王星が約18.2AU（Lv5=20AU）・海王星が約29.1AU/冥王星が
	## 約38.5AU/カイパーベルトが約40.4AU（いずれもLv6=41AUで届く）で、gameloop.md
	## 「航続距離拡張（技術ツリー）」の目安表とそのまま対応する（エウロパの造船所を
	## 出発点にすると、火星の時と違って実際に出発点として選ばれるようになる──
	## snow_08_europa_shipyardのコメント参照）。
	{
		"id": "snow_10_cruising_range",
		"title": "スノーライン超え：航続距離拡張Lv4",
		"body": "土星は、現在の航続距離（Lv3）ではまだ届きません。技術ツリーで「航続距離拡張」をLv4まで開発してください。",
		"dialogue": [
			{"speaker": "navi", "text": "木星圏への定着、お疲れ様でした。次はさらに外側、土星です。"},
			{"speaker": "master", "text": "まだ先があるのか。"},
			{"speaker": "navi", "text": "はい。現在の航続距離（Lv3）では土星までは届きません。技術ツリーで「航続距離拡張」をLv4まで開発してください。"},
			{"speaker": "navi", "text": "開発が終われば、土星圏まで届くようになります。"},
		],
		"requires": "snow_09_federation_jupiter", "target_id": "",
		"hint_tech": [{"tech_id": "cruising_range", "min_level": 4}],
		"check": func() -> bool:
			return Research.level_of("cruising_range") >= 4,
	},
	{
		"id": "snow_11_saturn_colonize",
		"title": "スノーライン超え：土星へ定着",
		"body": "土星へ菌を送りましょう。木星と同様、菌強化Lv3の耐性ボーナスがあれば十分な適合率を確保できます。土星を選び、「菌を送る」を実行してください。",
		"requires": "snow_10_cruising_range", "target_id": "saturn",
		"check": func() -> bool:
			return Colonies.has_colony("saturn"),
	},
	{
		"id": "snow_12_cruising_range",
		"title": "スノーライン超え：航続距離拡張Lv5",
		"body": "天王星は、現在の航続距離（Lv4）ではまだ届きません。技術ツリーで「航続距離拡張」をLv5まで開発してください。",
		"dialogue": [
			{"speaker": "navi", "text": "土星への定着、お疲れ様でした。次は天王星です。"},
			{"speaker": "master", "text": "まだ続くのか……"},
			{"speaker": "navi", "text": "はい。現在の航続距離（Lv4）では天王星までは届きません。技術ツリーで「航続距離拡張」をLv5まで開発してください。"},
			{"speaker": "navi", "text": "開発が終われば、天王星圏まで届くようになります。"},
		],
		"requires": "snow_11_saturn_colonize", "target_id": "",
		"hint_tech": [{"tech_id": "cruising_range", "min_level": 5}],
		"check": func() -> bool:
			return Research.level_of("cruising_range") >= 5,
	},
	{
		"id": "snow_13_uranus_colonize",
		"title": "スノーライン超え：天王星へ定着",
		"body": "天王星へ菌を送りましょう。天王星を選び、「菌を送る」を実行してください。",
		"requires": "snow_12_cruising_range", "target_id": "uranus",
		"check": func() -> bool:
			return Colonies.has_colony("uranus"),
	},
	{
		"id": "snow_14_cruising_range",
		"title": "スノーライン超え：航続距離拡張Lv6",
		"body": "海王星・冥王星・カイパーベルトは、現在の航続距離（Lv5）ではまだ届きません。技術ツリーで「航続距離拡張」をLv6まで開発してください。",
		"dialogue": [
			{"speaker": "navi", "text": "天王星への定着、お疲れ様でした。残るは海王星以遠、太陽系の最果てです。"},
			{"speaker": "master", "text": "これで最後か？"},
			{"speaker": "navi", "text": "はい。現在の航続距離（Lv5）では海王星・冥王星・カイパーベルトのどれにも届きません。技術ツリーで「航続距離拡張」をLv6まで開発してください。"},
			{"speaker": "navi", "text": "開発が終われば、太陽系全域に手が届くようになります。"},
		],
		"requires": "snow_13_uranus_colonize", "target_id": "",
		"hint_tech": [{"tech_id": "cruising_range", "min_level": 6}],
		"check": func() -> bool:
			return Research.level_of("cruising_range") >= 6,
	},
	{
		"id": "snow_15_outer_reaches",
		"title": "スノーライン超え：太陽系全域への到達",
		"body": "海王星へ菌を送りましょう。航続距離Lv6により、冥王星・カイパーベルトを含む太陽系のあらゆる天体に手が届くようになっています。海王星を選び、「菌を送る」を実行してください。",
		"requires": "snow_14_cruising_range", "target_id": "neptune",
		"check": func() -> bool:
			return Colonies.has_colony("neptune"),
		"celebration_body": "海王星に菌が定着しました。航続距離拡張Lv6により、冥王星やカイパーベルトを含む太陽系のあらゆる天体に手が届くようになっています。",
	},
	## design/galaxy.md「コズミックマイス空間展開」の紹介イベント。トリガーの候補として
	## federation_00_formed（惑星連盟発足、月・火星・金星の3天体定着のみが条件で実際には
	## 中盤の早い段階に発火する）とsnow_XXチェーンのどこかが検討されたが、galaxy.mdが
	## 「後半にだけ開放される高コストな技術」と位置づけているのに対し、federation_00_formed
	## はあまりに早すぎる。snow_09_federation_jupiter（木星圏加入）もスノーラインチェーンの
	## 中間点でしかなく、まだ土星・天王星・海王星が残っている。snow_15_outer_reaches
	## （太陽系全域への到達＝天体ベースの拡張の実質的な終着点）の直後に置くことで、
	## 「もう新しい天体を探す段階は終わった、次は天体と天体の間の空間そのものへ」という
	## 切り替えを一本道の終端で自然に演出する。二者択一（天体依存型／太陽依存型）の
	## どちらか一方でも研究すれば完了とする（両方の研究を強制しない）。
	{
		"id": "snow_16_space_expansion_intro",
		"title": "太陽系の外側ではなく、内側へ——宙域展開",
		"body": "太陽系のあらゆる天体に手が届くようになりました。次の拡張軸は、新しい天体を探すことではなく、既に手にした恒星系そのものに構造物として広がる「宙域展開」です。天体に定着せず、公転軌道上にリング状の菌糸網を広げます。技術ツリーで「宙域展開（天体依存型）」または「宙域展開（太陽依存型）」のどちらかを開発してみましょう。",
		"dialogue": [
			{"speaker": "navi", "text": "海王星への定着で、太陽系のあらゆる天体に手が届くようになりました。"},
			{"speaker": "master", "text": "これでこの恒星系はやり尽くしたということか？"},
			{"speaker": "navi", "text": "天体だけを見ればそうですが、まだ手つかずの空間が残っています。天体に定着するのではなく、公転軌道そのものにリング状の菌糸網を広げる「宙域展開」です。"},
			{"speaker": "master", "text": "天体を介さずに、か。どんな利点がある？"},
			{"speaker": "navi", "text": "2つの型があります。天体依存型は、既に定着させた天体の運用実績を土台にできるので比較的低コストで着手できます。太陽依存型は天体の巡り合わせから完全に独立できますが、その分コストが重くなります。"},
			{"speaker": "master", "text": "どちらか一方しか選べないのか？"},
			{"speaker": "navi", "text": "はい、展開を始める型は一度選ぶと変更できません。恒星系全体のエネルギー収支に効く操作――通信中継化や磁場防護など――も、この宙域展開の上にだけ追加できます。まずはどちらかを技術ツリーで開発してみましょう。"},
		],
		"requires": "snow_15_outer_reaches", "target_id": "",
		"hint_tech": [
			{"tech_id": "space_expansion_body", "min_level": 1},
			{"tech_id": "space_expansion_free", "min_level": 1},
		],
		"check": func() -> bool:
			return Research.level_of("space_expansion_body") > 0 or Research.level_of("space_expansion_free") > 0,
		"celebration_body": "宙域展開の技術が確立しました。太陽系全域への到達とはまた違う拡張の形――恒星系そのものに広がる菌糸網が、この先の展開を支えていきます。",
	},
	## 惑星連盟（design/habitation.md「惑星連盟と通信ネットワーク」）。requiresはmoon_09の
	## まま（月チェーンの完了だけを前提にする）にして、checkが月・火星・金星3天体の人口を
	## 独立に見る――火星・金星の移民自体は本チェーンに専用ステップが無く、既存の
	## Habitation自由操作（衛星ビュー→エリア建設→移民船を送る）を経由してプレイヤーが
	## 自発的に到達する前提（habitation.gdはbody_idを問わない汎用実装のため、月と同じ
	## 手順がそのまま火星・金星にも使える）。
	{
		"id": "federation_00_formed",
		"title": "惑星連盟の発足",
		"body": "月・火星・金星の3天体に人類が定着すると、地球を盟主とする惑星連盟が発足します。連盟は天体間の通信網に支えられており、通信の届かない管理区域では治安が乱れやすくなります。",
		"requires": "moon_09_send_migrants", "target_id": "",
		"check": func() -> bool:
			return Habitation.get_zone("luna").population > 0.0 \
				and Habitation.get_zone("mars").population > 0.0 \
				and Habitation.get_zone("venus").population > 0.0,
		"celebration_body": "月・火星・金星――地球以外の3天体に、ついに人類が根を下ろしました。地球を盟主とする惑星連盟がここに発足します。ただし連盟は通信網があってこそ機能するもの。スノーラインを超えた管理区域には、独自の通信中継施設が必要になります。",
		"celebration_image": "res://images/federation_founding.webp",
	},
	{
		"id": "federation_01_relay_network",
		"title": "惑星連盟：通信網の整備",
		"body": "連盟の通信網を確保しましょう。スノーライン以内（水星・金星・地球圏・火星等）は、いずれか1天体に通信中継施設を1つ建設すれば全域をカバーできます。地球トロヤ群など、既に定着済みの天体に建てるのがおすすめです。",
		"requires": "federation_00_formed", "target_id": "earth_trojans",
		"check": func() -> bool:
			return Federation.has_inner_relay(),
	},
	## 農場収穫イベント（design/habitation.md「不満」「暴動イベント」開発時の追加要望：
	## 移民イベントで居住区・造船所以外の建物の役割も示したい、に対応）。火星・金星は
	## 移民自体がプレイヤーの自由操作任せ（下記mars_10のコメント参照）で、いつ満たされるか
	## 読めないため、CHAIN後方に置いてプレイヤー操作を必要としない背景イベントのまま扱う
	## （ファイル冒頭コメントの「背景イベントは後ろに置く」方針）。月版（moon_10_farm_harvest）
	## だけはmoon_09_send_migrantsの直後（このファイルの上の方）に置いている──月移民は
	## チュートリアルの一直線の流れなので、農場を建てるまで_active_idとしてHUDに留まり続けて
	## 欲しい（後方に置くとmars_00_fungal_prep等、requiresを共有する先の分岐に_active_idを
	## 奪われ、「農場を建てよう」という案内が一度もプレイヤーの目に触れないまま完了する
	## 不具合があった）。人口ボーナスはrewardフィールドではなくevent_completedシグナル経由で
	## Habitation._on_event_completed()が付与する（理由はhabitation.gd側のコメント参照：
	## mars_10/venus_10は_active_idにならないまま完了しうるため）。
	{
		"id": "mars_10_farm_harvest",
		"title": "火星移民：農場の役割",
		## 火星・金星には月のような専用の「移民船を送る」チュートリアルステップが無く
		## （federation_00_formedのコメント参照）、既存のHabitation自由操作を経由して
		## プレイヤーが自発的に移民させる前提のため、checkでpopulation>0まで含めて判定する。
		"body": "火星に移民し、管理区域に農場を建設すると、住民の定着が進みやすくなります（居住区のエリアは既にドームで埋まっているため、農場には空いている別のエリアに新しいドームを建ててからになります）。",
		"requires": "mars_05_dispatch", "target_id": "mars",
		"check": func() -> bool:
			if Habitation.get_zone("mars").population <= 0.0:
				return false
			for a in Habitation.get_zone("mars").areas:
				if a.facility == "farm":
					return true
			return false,
		"celebration_body": "農場の収穫が安定し、火星の管理区域に追加の定住者が加わりました。",
	},
	{
		"id": "venus_10_farm_harvest",
		"title": "金星移民：農場の役割",
		"body": "金星に移民し、管理区域に農場を建設すると、住民の定着が進みやすくなります（居住区のエリアは既にドームで埋まっているため、農場には空いている別のエリアに新しいドームを建ててからになります）。",
		"requires": "venus_07_metabolism_dispatch", "target_id": "venus",
		"check": func() -> bool:
			if Habitation.get_zone("venus").population <= 0.0:
				return false
			for a in Habitation.get_zone("venus").areas:
				if a.facility == "farm":
					return true
			return false,
		"celebration_body": "農場の収穫が安定し、金星の管理区域に追加の定住者が加わりました。",
	},
	## 水星専用のガイド（design/habitation.md「建設自体を阻む環境条件（高温）」）。水星は
	## 航続距離Lv1（tutorial_05_cruising_range）の時点でトロヤ群・金星・火星と同格に
	## 到達可能だが、CHAIN中のどこにも「水星」が登場せず、実プレイで一度も案内されない
	## まま放置されがちだった（ユーザー指摘2026-08-10：「水星にイベントが無いのは
	## 手落ち感がある」）。水星を熱→エネルギー変換メガストラクチャーの舞台にする案も
	## 検討したが、WIIM wiim_121「水星の熱機関」が「発電目的では176日周期の需給ギャップを
	## 埋めるフライホイール蓄積が材料強度の壁に突き当たり物理的に不可能」と結論づけている
	## ため見送った。同じ記事は「発電を諦めれば、水星は不可能ではなくコストの地理的勾配の
	## 問題になる」とも結論しており、これはradiative_cooling技術（建設自体を阻む高温条件を
	## 常時無視できるようにする）としてまさに実装済み。足りなかったのは「水星は高温で
	## ドームが建たない、放射冷却技術が要る」ことを事前に伝える案内だけだったため、
	## 新規メカニクスを増やさずこの最小限のガイドイベントだけを追加する。
	##
	## ユーザー指摘（2026-08-12）：この案内で「テラフォーミングで気温を下げるまで待つ」と
	## 言っているにもかかわらず、水星はbodies.gdでpurpose=""のままだったため
	## Colonies._advance_terraform()が動かず、この選択肢が実際には機能していなかった。
	## purpose="改"に変更（bodies.gd）して火星・金星と同じ仕組みを有効化したので、
	## checkもRadiative Cooling技術単体ではなくHabitation.construction_blocked_by_heat()
	## （技術・テラフォーミングどちらの経路でも解消済みならfalseを返す）を見るように変更し、
	## ダイアログの2つの選択肢が両方とも実際に機能する状態にした。
	##
	## 同じ指摘で、requiresがtutorial_05_cruising_range（航続距離Lv1、実質チェーン2番目の
	## イベント）のままだと案内が早すぎるとの意見があったため、mars_00_fungal_prep
	## （火星テラフォーミング：菌強化Lv1）の直後へ変更した。「環境がそのままでは定着できない
	## →対策技術が要る」という教訓を火星で学んだ直後に水星へ展開する形にし、ゲーム序盤の
	## 最初の技術目標に紐付けるより文脈が整う。配列上はCHAIN末尾に置くのは変更なし──
	## プレイヤー操作を必要としない「背景イベント」扱いで、手前の一本道から_active_idを
	## 奪わないようにする（ファイル冒頭コメント「後方に置くほど_active_idを譲る」参照）。
	## event_became_reachable経由で一度だけポップアップ通知され、_active_idにはならない。
	{
		"id": "mercury_00_heat_warning",
		"title": "水星への定着：高温に注意",
		"body": "水星も、航続距離拡張Lv1でトロヤ群・金星・火星と同格に到達可能です。ただし受光面は最高約700Kにも達する極端な高温のため、放射冷却技術を開発するまではジオデシックドーム・コスモシェルを建設できません。",
		"dialogue": [
			{"speaker": "navi", "text": "水星も、今の航続距離（Lv1）で届く天体の一つです。"},
			{"speaker": "master", "text": "近いなら真っ先に狙うべきじゃないのか？"},
			{"speaker": "navi", "text": "水星は受光面が最高約700Kにも達する灼熱の環境です。ドームは気温・気圧を遮断できますが、遮断した分の熱の逃し場が無いと内部の温度上昇を抑えられません。"},
			{"speaker": "navi", "text": "技術ツリーで「放射冷却技術」を開発すれば、この建設制限を常時無視できるようになります。テラフォーミングで気温そのものを下げるまで待つ、という選択肢もあります。"},
		],
		"requires": "mars_00_fungal_prep", "target_id": "mercury",
		"hint_tech": [{"tech_id": "radiative_cooling", "min_level": 1}],
		"check": func() -> bool:
			return not Habitation.construction_blocked_by_heat("mercury"),
	},
]

var _completed: Dictionary = {}
var _active_id: String = ""
var _finished: bool = false
var _rewarded: Dictionary = {}  # event id -> true（開始時報酬を既に付与済みか）
var _announced: Dictionary = {}  # event id -> true（event_became_reachableを発火済みか）

func _ready() -> void:
	_try_start_next()
	_announce_newly_reachable()

## 「ニューゲーム」用。
func reset() -> void:
	_completed = {}
	_active_id = ""
	_finished = false
	_rewarded = {}
	_announced = {}
	_try_start_next()
	_announce_newly_reachable()

func current_objective_text() -> String:
	if _active_id == "":
		return ""
	return _find(_active_id).get("title", "")

## overlay_panel.gd「未完了のイベント一覧」用。idを渡さず外部から参照できる公開版の_find()。
func get_event(id: String) -> Dictionary:
	return _find(id)

## event_panel.gd・overlay_panel.gd共通の報酬表示フォーマット。以前はevent_panel.gd
## 側に本文と結合した形（_event_body_with_reward()）で持っていたが、報酬を会話本文から
## 分離して別枠表示する（TODO.md「案b着手前の検討事項」③）にあたり、書式だけをここへ
## 切り出す。空のDictionaryを渡すと空文字を返すので、呼び出し側はそのまま
## 「空なら表示自体を省略する」判定に使える。
func format_reward(reward: Dictionary) -> String:
	if reward.is_empty():
		return ""
	var parts: Array = ["⚡+%d EU" % int(reward.get("eu", 0.0))]
	if float(reward.get("metal", 0.0)) > 0.0:
		parts.append("⛏️+%d" % int(reward.get("metal", 0.0)))
	if float(reward.get("rare_metal", 0.0)) > 0.0:
		parts.append("💎+%d" % int(reward.get("rare_metal", 0.0)))
	return "・".join(PackedStringArray(parts))

## event_panel.gd起動時の同期用。Eventsはオートロードなのでシーンより先に_ready()が走り、
## 最初のevent_startedは誰も聞いていない状態で発火済みになる。event_panel.gdは接続後に
## これを呼んで、聞き逃した分を追いつく。
func get_active_event() -> Dictionary:
	if _active_id == "":
		return {}
	return _find(_active_id)

## detail_panel.gd「イベントで触るメニューを光らせる」用：この天体を対象にした
## 「進行中」（_completed済みでなく、requiresを満たしている）イベントすべてから
## hint_actionを集める（重複除去）。get_active_event()だけを見ると、tutorial_03/
## tutorial_04のように同じrequiresを共有する並行分岐のうち_active_idに選ばれなかった
## 側（背景に回したmine等）のヒントを見逃してしまう（chain_status()の"進行中"判定と
## 同じ理由、ファイル冒頭コメント参照）。
func reachable_hint_actions(target_id: String) -> Array:
	var result: Array = []
	for event in CHAIN:
		if _completed.has(event.id):
			continue
		if event.requires != "" and not _completed.has(event.requires):
			continue
		if event.get("target_id", "") != target_id:
			continue
		var hint: String = event.get("hint_action", "")
		if hint != "" and not result.has(hint):
			result.append(hint)
	return result

## overlay_panel.gd「選ぶ菌も光らせる」用：reachable_hint_actions()と同じ判定で
## hint_speciesを集める（複数の並行分岐が同じ天体に別々の必要株を持つ場合も
## まとめて返す）。
func reachable_hint_species(target_id: String) -> Array:
	var result: Array = []
	for event in CHAIN:
		if _completed.has(event.id):
			continue
		if event.requires != "" and not _completed.has(event.requires):
			continue
		if event.get("target_id", "") != target_id:
			continue
		for key in event.get("hint_species", []):
			if not result.has(key):
				result.append(key)
	return result

## overlay_panel.gd「技術ツリーで対象ツリーを光らせる」用：研究は特定の天体に
## 紐付かない行動のため（moon_07_migration_tech等はtarget_idを月に流用しているが、
## snow_02等はtarget_id=""）、reachable_hint_actions()と違いtarget_id一致は見ず、
## 「進行中」の全イベントからhint_techをそのまま集める（{tech_id, min_level}の配列）。
func reachable_hint_tech() -> Array:
	var result: Array = []
	for event in CHAIN:
		if _completed.has(event.id):
			continue
		if event.requires != "" and not _completed.has(event.requires):
			continue
		for hint in event.get("hint_tech", []):
			result.append(hint)
	return result

## UI表示用：チェーン全体の状態を返す（[{title, state, requires_title}]）。
## stateは"完了"/"進行中"/"未開始"。requires_titleは未開始の場合に「何を終えれば
## 始まるか」を示すため（空なら前提無し＝順番待ちしているだけ）。
##
## "進行中"はevent.id == _active_idではなく、requiresが満たされているかどうかで判定する。
## 分岐（ファイル冒頭コメント参照）がある場合、_active_idはCHAIN内で先に出てくる方
## （プレイヤー操作が要る方）にしか付かないため、_active_id一致だけで判定すると
## 背景で並行進行中の方（mercury_00_heat_warning等）が実際には進行中なのに「未開始・要：（既に完了済の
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
			"id": event.id, "title": event.title, "body": event.body, "state": state,
			"requires_title": _find(event.requires).get("title", ""),
			"reward": event.get("reward", {}),
		})
	return result

## save_system.gd用。
func get_save_state() -> Dictionary:
	return {
		"completed": _completed, "active_id": _active_id, "finished": _finished,
		"rewarded": _rewarded, "announced": _announced,
	}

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
	## announced未保存の旧セーブ（この機能追加前）は空辞書から始まるため、既に進行中の
	## 背景イベントがロード直後に一括で通知され直す（「見逃していた分の追いつき通知」
	## として許容する、_rewardedと違って再付与のような実害は無いため）。
	_announced = data.get("announced", {})
	_active_id = ""
	_finished = false
	_try_start_next()
	_announce_newly_reachable()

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
## 検出できなかった（例：mars_10_farm_harvestが農場待ちの間、先に済んだvenus_07が拾われない）。
## continueでその項目だけ読み飛ばし、残り全項目を毎回スキャンすることで、分岐を
## 独立に進行させる。
##
## "allow_early_completion"（venus_07等）：ガイド上はrequiresで後ろに一本化しつつ、
## プレイヤーが自由操作で先回りして既に条件を満たしていた場合はrequires未達でも
## 完了扱いにする、という例外。_announce_newly_reachable()側はこのフラグを見ない
## （requires未達の間は「次はこれをやりましょう」という案内自体は出さない——出すと
## 一本化した意味が無くなる）ため、ガイド通りに進める人には単線のまま、自発的に
## 先へ進んだ人だけ黙って追いつく形になる。
func check_progress() -> void:
	var advanced := false
	var completed_one := true
	while completed_one:
		completed_one = false
		for event in CHAIN:
			if _completed.has(event.id):
				continue
			var requires_met: bool = event.requires == "" or _completed.has(event.requires)
			if not requires_met and not event.get("allow_early_completion", false):
				continue
			if not event.check.call():
				continue
			_completed[event.id] = true
			event_completed.emit(event.id)
			completed_one = true
			advanced = true
	if advanced:
		_try_start_next()
	_announce_newly_reachable()

## event_became_reachable用：CHAINを走査し、「未完了かつrequiresを満たしたが、まだ
## 通知していない」イベントを見つけて1回だけ発火する。_active_idは既にevent_startedで
## 別途通知されるためスキップする（同じイベントに2つポップアップが出る二重通知を防ぐ）。
func _announce_newly_reachable() -> void:
	for event in CHAIN:
		if _completed.has(event.id):
			continue
		if event.requires != "" and not _completed.has(event.requires):
			continue
		if event.id == _active_id or _announced.has(event.id):
			continue
		_announced[event.id] = true
		event_became_reachable.emit(event)

func _find(id: String) -> Dictionary:
	for event in CHAIN:
		if event.id == id:
			return event
	return {}

## 「今の目標」が前回から変わっていない限りevent_startedは発火しない（下記参照）。
## check_progress()はCHAIN内のどこか別の分岐で進捗があるたびに毎回これを呼び直すため、
## ガード無しだと無関係な進捗のたびに同じ目標イベントの通知ウィンドウが何度も
## 出てしまう不具合があった（実プレイでの指摘：「新しいイベントが発生するたびに、
## 前の同じ内容が何度も出て来る」）。
func _try_start_next() -> void:
	for event in CHAIN:
		if _completed.has(event.id):
			continue
		if event.requires != "" and not _completed.has(event.requires):
			continue
		if event.id != _active_id:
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
