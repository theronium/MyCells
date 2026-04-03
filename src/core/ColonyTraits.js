/**
 * 群特性（Colony Traits）
 *
 * 進化種とは別に、群の状態が一定条件を満たしたとき発動する「特性」。
 * 図鑑の「群特性」タブに表示される。
 *
 * condition:  (colony, diversity, environmentFlags) => boolean
 * effectType: 'perTurn' — 条件を満たしている間、毎世代 effect を適用する
 *             'onGain'  — 条件を初めて満たした世代に1回だけ effect を適用する（将来拡張用）
 * effect:     適用する数値変化（effectType に基づいて Simulation.js が処理）
 * category:   'network' | 'defense' | 'expand' | 'intel' | 'resource'
 */

export const COLONY_TRAITS = [

  // ─────────────────────────────
  // ネットワーク系
  // ─────────────────────────────
  {
    id: 'ct_mycelial_resonance',
    nameJa: '菌糸共鳴',
    category: 'network',
    desc: '菌糸密度が高まり、信号伝達が乗算的に加速する。処理器官の効率が上がる。',
    condition: (c, div) => c.networkDensity >= 0.8 && c.organCount >= 2,
    effectType: 'perTurn',
    effect: { networkDensity: 0.005 },
    hint: '菌糸密度80%以上・器官数2以上で発動',
  },
  {
    id: 'ct_quorum_lock',
    nameJa: 'クオラム固定',
    category: 'network',
    desc: 'クオラムが安定的に維持され、集団行動が常時発動状態になる。',
    condition: (c, div) => c.totalPopulation >= 1000 && c.networkDensity >= 0.7,
    effectType: 'perTurn',
    effect: { networkDensity: 0.003, energyBonus: 1 },
    hint: '個体数1000以上・菌糸密度70%以上で発動',
  },
  {
    id: 'ct_distributed_mind',
    nameJa: '分散思考',
    category: 'network',
    desc: '物理的に分断されても知性を維持できる分散型アーキテクチャ。',
    condition: (c, div) => c.thinkingLevel >= 2 && c.networkDensity >= 0.6 && div >= 0.57,
    effectType: 'perTurn',
    effect: { networkDensity: 0.004 },
    hint: '思考段階・菌糸密度60%・多様性4種以上で発動',
  },

  // ─────────────────────────────
  // 防護系
  // ─────────────────────────────
  {
    id: 'ct_spore_storm',
    nameJa: '胞子嵐',
    category: 'defense',
    desc: '胞子耐久度が極めて高く、大量の胞子を絶え間なく放出する状態。',
    condition: (c) => c.sporeDurability >= 0.8 && c.strains.some(s => s.key === 'spore' && s.population > 200),
    effectType: 'perTurn',
    effect: { sporeDurability: 0.003 },
    hint: '胞子耐久度80%以上・胞子株200個体以上で発動',
  },
  {
    id: 'ct_collective_immunity',
    nameJa: '集合免疫',
    category: 'defense',
    desc: '群全体の多様性が高く、環境変化への耐性が群全体に波及する。',
    condition: (c, div) => div >= 0.71 && c.totalPopulation >= 500,
    effectType: 'perTurn',
    effect: { sporeDurability: 0.002, energyBonus: 1 },
    hint: '多様性5種以上・個体数500以上で発動',
  },
  {
    id: 'ct_void_shell',
    nameJa: '虚空外殻',
    category: 'defense',
    desc: '真空・放射線に対して完全な防護構造を持つ。宇宙空間での生存率が大幅に上がる。',
    condition: (c, div, env) => c.sporeDurability >= 0.9 && env.vacuum,
    effectType: 'perTurn',
    effect: { sporeDurability: 0.004 },
    hint: '胞子耐久度90%以上・真空環境で発動',
  },

  // ─────────────────────────────
  // 拡散系
  // ─────────────────────────────
  {
    id: 'ct_orbital_launch',
    nameJa: '軌道射出',
    category: 'expand',
    desc: '天体の重力と自転を利用した高効率な胞子射出が可能になる。',
    condition: (c, div, env) => c.organCount >= 3 && c.totalPopulation >= 500 && (env.planet || env.lagrange),
    effectType: 'perTurn',
    effect: { sporeDurability: 0.003 },
    hint: '器官数3・個体数500以上・惑星またはL点で発動',
  },
  {
    id: 'ct_interstellar_drift',
    nameJa: '星間漂流',
    category: 'expand',
    desc: '恒星間を漂流できる胞子構造が完成。到達先での発芽率が上がる。',
    condition: (c) => c.sporeDurability >= 0.85 && c.evolvedSpecies.includes('sp_long_spore') && c.evolvedSpecies.includes('sp_dormancy'),
    effectType: 'perTurn',
    effect: { sporeDurability: 0.005 },
    hint: '長距離胞子種と休眠特化種を両方発現・耐久85%以上',
  },

  // ─────────────────────────────
  // 知性系
  // ─────────────────────────────
  {
    id: 'ct_emergence_threshold',
    nameJa: '創発臨界',
    category: 'intel',
    desc: '創発の直前状態。わずかな刺激で知性が跳躍する準備ができている。',
    condition: (c, div) => c.thinkingLevel >= 2 && c.organCount >= 3 && div >= 0.71,
    effectType: 'perTurn',
    effect: { networkDensity: 0.006 },
    hint: '思考段階・器官数3・多様性5種以上で発動',
  },
  {
    id: 'ct_memory_web',
    nameJa: '記憶網',
    category: 'intel',
    desc: '群全体が過去の経験を共有し、同じ失敗を繰り返さなくなる。',
    condition: (c) => c.evolvedSpecies.includes('sp_memory') && c.generation >= 100,
    effectType: 'perTurn',
    effect: { networkDensity: 0.003 },
    hint: '記憶種を発現・100世代以上で発動',
  },

  // ─────────────────────────────
  // 資源系
  // ─────────────────────────────
  {
    id: 'ct_metabolic_mastery',
    nameJa: '代謝支配',
    category: 'resource',
    desc: '複数の資源経路を同時に活用し、エネルギー収支が大幅に安定する。',
    condition: (c) => c.evolvedSpecies.filter(id => ['sp_geothermal','sp_gas_harvester','sp_metal_extractor'].includes(id)).length >= 2,
    effectType: 'perTurn',
    effect: { energyBonus: 3 },
    hint: '地熱採取・ガス採取・金属溶出のうち2種以上を発現',
  },
  {
    id: 'ct_terraforming_cascade',
    nameJa: 'テラフォーミング連鎖',
    category: 'resource',
    desc: '複数のテラフォーミング種が連携し、惑星環境を急速に改変する。',
    condition: (c, div, env) => env.planet &&
      c.evolvedSpecies.filter(id => ['sp_atmo_producer','sp_temp_regulator','sp_soil_former'].includes(id)).length >= 2,
    effectType: 'perTurn',
    effect: { energyBonus: 4, networkDensity: 0.003 },
    hint: '大気産生・温度調節・土壌形成のうち2種以上を発現（惑星上）',
  },
];

export const TRAIT_MAP = Object.fromEntries(COLONY_TRAITS.map(t => [t.id, t]));

export const TRAIT_CATEGORY_LABELS = {
  network:  'ネットワーク',
  defense:  '防護',
  expand:   '拡散',
  intel:    '知性',
  resource: '資源',
};
