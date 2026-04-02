/**
 * シナリオデータ
 *
 * hints: 段階的に開示されるヒント配列
 *   cleared: このヒントを表示するために満たすべき条件
 *     null   = 最初から表示
 *     fn(state) = 条件関数（trueになったら次のヒントへ）
 *
 * targetSpecies: クリアに関わる進化種ID（図鑑でハイライト）
 * targetTraits:  クリアに関わる群特性ID
 * clearCondition: (GameState) => boolean
 */

export const SCENARIOS = [

  // ──────────────────────────────────
  // SC-00 チュートリアル「第二の地球」
  // ──────────────────────────────────
  {
    id: 'sc_00',
    label: 'チュートリアル：はじまりの菌',
    difficulty: 1,
    desc: 'クロノスフィア内で菌類を育て、器官化の基礎を学ぼう。',
    initialSetup: {
      strains:      [{ key: 'spore', label: '胞子株', population: 200 },
                     { key: 'photo', label: '光合成株', population: 200 }],
      resourceType: 'rich',
      timeRate:     100,
      endGeneration: 0,
    },
    targetSpecies: ['sp_short_spore', 'sp_sensor', 'sp_processor'],
    targetTraits:  ['ct_quorum_lock'],
    clearCondition: (gs) => gs.colony.organCount >= 2,
    hints: [
      {
        cleared: null,
        text: 'まずは胞子株と光合成株を育てよう。光合成株がエネルギーを供給する。',
      },
      {
        cleared: (gs) => gs.colony.generation >= 10,
        text: '菌糸密度が上がると器官が発現しやすくなる。個体数を増やそう。',
      },
      {
        cleared: (gs) => gs.colony.organCount >= 1,
        text: '最初の器官が発現した！胞子株と神経株を組み合わせると感知種が生まれやすい。',
      },
      {
        cleared: (gs) => gs.colony.organCount >= 2,
        text: 'チュートリアルクリア！次は胞子を放出して天体に到達しよう。',
      },
    ],
  },

  // ──────────────────────────────────
  // SC-01 ラグランジュの足場
  // ──────────────────────────────────
  {
    id: 'sc_01',
    label: 'ラグランジュの足場',
    difficulty: 2,
    desc: 'ラグランジュポイントへの定着に成功した状態から、トロヤ群3天体に菌糸を広げよ。',
    initialSetup: {
      strains:      [{ key: 'spore', label: '胞子株', population: 300 },
                     { key: 'armor', label: '耐久株', population: 200 }],
      resourceType: 'mixed',
      timeRate:     100,
      endGeneration: 0,
    },
    targetSpecies: ['sp_vacuum', 'sp_guided_spore', 'sp_short_spore'],
    targetTraits:  ['ct_spore_storm', 'ct_orbital_launch'],
    clearCondition: (gs) => (gs.history.filter(h => h.result === 'surface_trojan').length >= 3),
    hints: [
      {
        cleared: null,
        text: '真空環境に曝されると真空適応種が生まれやすくなる。まず耐久株を育てよう。',
      },
      {
        cleared: (gs) => gs.colony.sporeDurability >= 0.5,
        text: 'どうやら胞子株と運動株を組み合わせると誘導胞子種が生まれるようだ。到達率が上がる。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_guided_spore'),
        text: '誘導胞子種を発現！胞子砲台化で一気に広域放出できる。器官数3・個体数500が条件だ。',
      },
      {
        cleared: (gs) => gs.activeTraits?.includes('ct_orbital_launch'),
        text: '軌道射出が発動中。このままトロヤ群3天体を目指そう。',
      },
    ],
  },

  // ──────────────────────────────────
  // SC-02 金星を緑に
  // ──────────────────────────────────
  {
    id: 'sc_02',
    label: '金星を緑に',
    difficulty: 3,
    desc: '金星（高温・高酸性）をテラフォーミングし、平均気温を下げよ。',
    initialSetup: {
      strains:      [{ key: 'spore',  label: '胞子株',  population: 150 },
                     { key: 'armor',  label: '耐久株',  population: 150 },
                     { key: 'photo',  label: '光合成株', population: 100 }],
      resourceType: 'rival',
      timeRate:     100,
      endGeneration: 0,
    },
    targetSpecies: ['sp_high_temp', 'sp_acid', 'sp_atmo_producer', 'sp_temp_regulator'],
    targetTraits:  ['ct_terraforming_cascade', 'ct_collective_immunity'],
    clearCondition: (gs) =>
      gs.colony.evolvedSpecies.includes('sp_atmo_producer') &&
      gs.colony.evolvedSpecies.includes('sp_temp_regulator'),
    hints: [
      {
        cleared: null,
        text: 'まず高温適応種を作ろう。胞子株＋耐久株で高温環境に曝すことで発現しやすくなる。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_high_temp'),
        text: '高温適応種を発現！次は大気産生種だ。光合成株が惑星上で長く生き残ると発現する。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_atmo_producer'),
        text: 'どうやら光合成株と運動株を組み合わせると温度調節種が生まれるようだ。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_temp_regulator'),
        text: 'テラフォーミング連鎖が発動可能になった。金星の温度を下げていこう。',
      },
    ],
  },

  // ──────────────────────────────────
  // SC-03 木星を食え
  // ──────────────────────────────────
  {
    id: 'sc_03',
    label: '木星を食え',
    difficulty: 4,
    desc: '木星のガスを代謝し、大気内に浮遊コロニーを確立せよ。',
    initialSetup: {
      strains:      [{ key: 'motor',      label: '運動株',  population: 150 },
                     { key: 'symbiont',   label: '共生株',  population: 150 },
                     { key: 'metabolism', label: '代謝株',  population: 150 }],
      resourceType: 'unique',
      timeRate:     100,
      endGeneration: 0,
    },
    targetSpecies: ['sp_gas_harvester', 'sp_high_pressure', 'sp_mag_field'],
    targetTraits:  ['ct_metabolic_mastery', 'ct_collective_immunity'],
    clearCondition: (gs) =>
      gs.colony.evolvedSpecies.includes('sp_gas_harvester') && gs.colony.energy >= 150,
    hints: [
      {
        cleared: null,
        text: '木星の強烈な磁場が放射線を集中させる。まず磁場生成種を育てよう。耐久株＋共生株が鍵だ。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_mag_field'),
        text: 'ガス採取種は運動株＋共生株＋代謝株の3種が必要だ。ガス惑星環境で発現しやすい。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_gas_harvester'),
        text: 'ガス採取種発現！エネルギーが急増するはずだ。代謝支配の発動条件も近い。',
      },
      {
        cleared: (gs) => gs.activeTraits?.includes('ct_metabolic_mastery'),
        text: '代謝支配が発動。あとはエネルギー150以上を維持すればクリアだ。',
      },
    ],
  },

  // ──────────────────────────────────
  // SC-04 海王星まで
  // ──────────────────────────────────
  {
    id: 'sc_04',
    label: '海王星まで',
    difficulty: 4,
    desc: '海王星圏の天体に定着し、地球圏との通信を維持せよ。',
    initialSetup: {
      strains:      [{ key: 'spore',  label: '胞子株',  population: 200 },
                     { key: 'neural', label: '神経株',  population: 200 },
                     { key: 'armor',  label: '耐久株',  population: 100 }],
      resourceType: 'mixed',
      timeRate:     100,
      endGeneration: 0,
    },
    targetSpecies: ['sp_long_spore', 'sp_dormancy', 'sp_em_comm', 'sp_relay'],
    targetTraits:  ['ct_interstellar_drift', 'ct_distributed_mind'],
    clearCondition: (gs) =>
      gs.colony.evolvedSpecies.includes('sp_long_spore') &&
      gs.colony.evolvedSpecies.includes('sp_em_comm'),
    hints: [
      {
        cleared: null,
        text: 'まず休眠特化種を作ろう。胞子株が飢餓を経験すると発現しやすい。あえて飢餓設計を使うのも手だ。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_dormancy'),
        text: '長距離胞子種は胞子株＋50世代以上＋飢餓経験が条件。休眠特化種との組み合わせで星間漂流が発動する。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_long_spore'),
        text: '通信なしに遠くへ行っても孤立するだけだ。神経株を育てて電磁波通信種を発現させよう。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_em_comm'),
        text: '中継種があれば通信網が安定する。神経株＋共生株で発現できる。',
      },
    ],
  },

  // ──────────────────────────────────
  // SC-05 太陽系通信網
  // ──────────────────────────────────
  {
    id: 'sc_05',
    label: '太陽系通信網',
    difficulty: 5,
    desc: '全拠点を結ぶ通信網を確立し、思考創発を達成せよ。',
    initialSetup: {
      strains: [
        { key: 'spore',      label: '胞子株',   population: 80 },
        { key: 'photo',      label: '光合成株',  population: 80 },
        { key: 'motor',      label: '運動株',   population: 80 },
        { key: 'armor',      label: '耐久株',   population: 80 },
        { key: 'symbiont',   label: '共生株',   population: 80 },
        { key: 'metabolism', label: '代謝株',   population: 80 },
        { key: 'neural',     label: '神経株',   population: 80 },
      ],
      resourceType: 'mixed',
      timeRate:     10,
      endGeneration: 0,
    },
    targetSpecies: ['sp_relay', 'sp_resync', 'sp_emergence', 'sp_quantum_comm'],
    targetTraits:  ['ct_distributed_mind', 'ct_emergence_threshold', 'ct_memory_web'],
    clearCondition: (gs) => gs.colony.thinkingLevel >= 3,
    hints: [
      {
        cleared: null,
        text: '7種の均衡配合が維持できれば創発種の条件に近づく。まず多様性を保ちながら育てよう。',
      },
      {
        cleared: (gs) => GameState.diversity >= 0.71,
        text: '多様性が高い。中継種は神経株＋共生株で生まれる。通信網の骨格になる。',
      },
      {
        cleared: (gs) => gs.colony.evolvedSpecies.includes('sp_relay'),
        text: '創発臨界に近い。思考段階・器官数3・多様性5種以上の3条件を同時に満たすと発動する。',
      },
      {
        cleared: (gs) => gs.activeTraits?.includes('ct_emergence_threshold'),
        text: '創発臨界が発動中！あとは個体数1000以上・菌糸密度80%以上を保てば創発が訪れる。',
      },
    ],
  },
];

export const SCENARIO_MAP = Object.fromEntries(SCENARIOS.map(s => [s.id, s]));
