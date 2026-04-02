/**
 * 進化種データ
 *
 * trigger:
 *   strains      必要な株キーの配列（全て存在すること）
 *   minRatio     特定株が総個体数に占める最低比率 { key, ratio }[]
 *   balancedAll  全株が20〜40%内（均衡配合）
 *   minDiversity 最低多様性（0.0〜1.0）
 *   minOrgans    最低器官数
 *   minGen       最低世代数
 *   minPop       最低総個体数
 *   thinkingLevel 最低思考レベル（0=反射〜3=創発）
 *   environment  環境タイプ 'any' | 'planet' | 'gas_giant' | 'vacuum' | 'high_temp' | 'low_temp'
 *   events       過去に経験したイベント ['famine', 'flare', 'collision', 'split']
 *
 * effect:
 *   パラメータ加算値（シミュレーション1世代ごとのボーナス）
 *   または onEvolve で発現時一回だけ適用
 */

export const EVOLVED_SPECIES = [

  // ─────────────────────────────
  // 1. 適合系
  // ─────────────────────────────

  {
    id: 'sp_high_temp',
    nameJa: '炎熱菌',
    category: 'adapt',
    trigger: {
      strains: ['spore', 'armor'],
      environment: 'high_temp',
    },
    baseRate: 0.40,
    effect: { energyBonus: 2, sporeDurability: 0.002 },
    onEvolve: { energyBonus: 5 },
  },
  {
    id: 'sp_low_temp',
    nameJa: '氷晶菌',
    category: 'adapt',
    trigger: {
      strains: ['spore', 'armor'],
      environment: 'low_temp',
    },
    baseRate: 0.40,
    effect: { energyBonus: 2, sporeDurability: 0.003 },
    onEvolve: { sporeDurability: 0.1 },
  },
  {
    id: 'sp_high_pressure',
    nameJa: '深圧菌',
    category: 'adapt',
    trigger: {
      strains: ['armor', 'metabolism'],
      environment: 'gas_giant',
    },
    baseRate: 0.35,
    effect: { energyBonus: 3 },
    onEvolve: { networkDensity: 0.05 },
  },
  {
    id: 'sp_low_gravity',
    nameJa: '微重力菌',
    category: 'adapt',
    trigger: {
      strains: ['motor', 'spore'],
      environment: 'low_gravity',
    },
    baseRate: 0.45,
    effect: { sporeDurability: 0.003, networkDensity: 0.002 },
    onEvolve: {},
  },
  {
    id: 'sp_radiation',
    nameJa: '耐線菌',
    category: 'adapt',
    trigger: {
      strains: ['armor'],
      events: ['flare'],
    },
    baseRate: 0.45,
    effect: { energyBonus: 1 },
    onEvolve: { sporeDurability: 0.08 },
  },
  {
    id: 'sp_vacuum',
    nameJa: '真空外殻菌',
    category: 'adapt',
    trigger: {
      strains: ['armor'],
      environment: 'vacuum',
    },
    baseRate: 0.55,
    effect: { sporeDurability: 0.004 },
    onEvolve: { sporeDurability: 0.1 },
  },
  {
    id: 'sp_acid',
    nameJa: '酸耐菌',
    category: 'adapt',
    trigger: {
      strains: ['armor', 'metabolism'],
      environment: 'high_temp',
    },
    baseRate: 0.35,
    effect: { energyBonus: 2 },
    onEvolve: {},
  },

  // ─────────────────────────────
  // 2. 改変系
  // ─────────────────────────────

  {
    id: 'sp_atmo_producer',
    nameJa: '大気紡菌',
    category: 'terraform',
    trigger: {
      strains: ['photo'],
      environment: 'planet',
      minGen: 10,
    },
    baseRate: 0.40,
    effect: { energyBonus: 3 },
    onEvolve: { networkDensity: 0.05 },
  },
  {
    id: 'sp_temp_regulator',
    nameJa: '熱調菌',
    category: 'terraform',
    trigger: {
      strains: ['photo', 'motor'],
      environment: 'planet',
      minOrgans: 2,
    },
    baseRate: 0.30,
    effect: { energyBonus: 2 },
    onEvolve: {},
  },
  {
    id: 'sp_soil_former',
    nameJa: '土壌造菌',
    category: 'terraform',
    trigger: {
      strains: ['photo', 'metabolism', 'symbiont'],
      environment: 'planet',
      minGen: 30,
    },
    baseRate: 0.35,
    effect: { energyBonus: 4 },
    onEvolve: { networkDensity: 0.08 },
  },
  {
    id: 'sp_gas_harvester',
    nameJa: '気採菌',
    category: 'resource',
    trigger: {
      strains: ['motor', 'symbiont', 'metabolism'],
      environment: 'gas_giant',
    },
    baseRate: 0.40,
    effect: { energyBonus: 6 },
    onEvolve: { energyBonus: 10 },
  },
  {
    id: 'sp_metal_extractor',
    nameJa: '金属溶出菌',
    category: 'resource',
    trigger: {
      strains: ['neural', 'metabolism'],
      environment: 'planet',
    },
    baseRate: 0.30,
    effect: { energyBonus: 4 },
    onEvolve: {},
  },
  {
    id: 'sp_shell_mycelium',
    nameJa: '殻菌糸体',
    category: 'terraform',
    trigger: {
      strains: ['symbiont', 'metabolism'],
      environment: 'planet',
      minDiversity: 0.4,
    },
    baseRate: 0.40,
    effect: { networkDensity: 0.005 },
    onEvolve: { networkDensity: 0.15 },
  },
  {
    id: 'sp_geothermal',
    nameJa: '地熱菌',
    category: 'resource',
    trigger: {
      strains: ['photo', 'metabolism'],
      environment: 'planet',
    },
    baseRate: 0.35,
    effect: { energyBonus: 5 },
    onEvolve: {},
  },

  // ─────────────────────────────
  // 3. 拡散系
  // ─────────────────────────────

  {
    id: 'sp_propulsion',
    nameJa: '推進菌',
    category: 'disperse',
    trigger: {
      strains: ['motor', 'neural'],
      minOrgans: 1,
    },
    baseRate: 0.50,
    effect: { networkDensity: 0.003 },
    onEvolve: {},
  },
  {
    id: 'sp_short_spore',
    nameJa: '近距胞子菌',
    category: 'disperse',
    trigger: {
      strains: ['spore'],
      minGen: 0,
    },
    baseRate: 0.60,
    effect: { sporeDurability: 0.001 },
    onEvolve: {},
  },
  {
    id: 'sp_long_spore',
    nameJa: '星間胞子菌',
    category: 'disperse',
    trigger: {
      strains: ['spore'],
      minGen: 50,
      events: ['famine'],
    },
    baseRate: 0.50,
    effect: { sporeDurability: 0.005 },
    onEvolve: { sporeDurability: 0.15 },
  },
  {
    id: 'sp_guided_spore',
    nameJa: '誘導胞子菌',
    category: 'disperse',
    trigger: {
      strains: ['spore', 'motor'],
      minOrgans: 1,
    },
    baseRate: 0.45,
    effect: { sporeDurability: 0.003 },
    onEvolve: {},
  },
  {
    id: 'sp_spore_cannon',
    nameJa: '胞子砲菌',
    category: 'disperse',
    trigger: {
      strains: ['spore', 'motor', 'symbiont'],
      minOrgans: 3,
      minPop: 500,
    },
    baseRate: 0.35,
    effect: { sporeDurability: 0.004 },
    onEvolve: { sporeDurability: 0.1 },
  },

  // ─────────────────────────────
  // 4. 防護系
  // ─────────────────────────────

  {
    id: 'sp_mag_field',
    nameJa: '磁場生成菌',
    category: 'defense',
    trigger: {
      strains: ['armor', 'symbiont'],
      minPop: 500,
    },
    baseRate: 0.30,
    effect: { sporeDurability: 0.002 },
    onEvolve: { sporeDurability: 0.08 },
  },
  {
    id: 'sp_repair',
    nameJa: '自己修復菌',
    category: 'defense',
    trigger: {
      strains: ['armor'],
      events: ['famine'],
    },
    baseRate: 0.40,
    effect: { energyBonus: 1, networkDensity: 0.002 },
    onEvolve: {},
  },
  {
    id: 'sp_cooling',
    nameJa: '冷却菌',
    category: 'defense',
    trigger: {
      strains: ['armor', 'metabolism'],
      environment: 'high_temp',
    },
    baseRate: 0.35,
    effect: { energyBonus: 2 },
    onEvolve: {},
  },
  {
    id: 'sp_plating',
    nameJa: '装甲菌',
    category: 'defense',
    trigger: {
      strains: ['armor'],
      events: ['collision'],
    },
    baseRate: 0.45,
    effect: { sporeDurability: 0.004 },
    onEvolve: { sporeDurability: 0.12 },
  },
  {
    id: 'sp_dormancy',
    nameJa: '超休眠菌',
    category: 'defense',
    trigger: {
      strains: ['spore'],
      events: ['famine'],
      minGen: 30,
    },
    baseRate: 0.50,
    effect: { sporeDurability: 0.006 },
    onEvolve: { sporeDurability: 0.2 },
  },

  // ─────────────────────────────
  // 5. 通信系
  // ─────────────────────────────

  {
    id: 'sp_em_comm',
    nameJa: '電波菌',
    category: 'comm',
    trigger: {
      strains: ['neural'],
      minOrgans: 2,
    },
    baseRate: 0.40,
    effect: { networkDensity: 0.004 },
    onEvolve: { networkDensity: 0.1 },
  },
  {
    id: 'sp_gravity_sense',
    nameJa: '重力感知菌',
    category: 'comm',
    trigger: {
      strains: ['neural', 'motor'],
      minGen: 40,
    },
    baseRate: 0.25,
    effect: { networkDensity: 0.002 },
    onEvolve: {},
  },
  {
    id: 'sp_relay',
    nameJa: '中継菌',
    category: 'comm',
    trigger: {
      strains: ['neural', 'symbiont'],
    },
    baseRate: 0.35,
    effect: { networkDensity: 0.005 },
    onEvolve: { networkDensity: 0.08 },
  },
  {
    id: 'sp_resync',
    nameJa: '再同期菌',
    category: 'comm',
    trigger: {
      strains: ['symbiont', 'neural'],
      events: ['split'],
    },
    baseRate: 0.35,
    effect: { networkDensity: 0.005 },
    onEvolve: { networkDensity: 0.12 },
  },
  {
    id: 'sp_quantum_comm',
    nameJa: '量子通信菌',
    category: 'comm',
    trigger: {
      strains: ['neural'],
      thinkingLevel: 2,
      minGen: 80,
    },
    baseRate: 0.10,
    effect: { networkDensity: 0.008 },
    onEvolve: { networkDensity: 0.2 },
  },

  // ─────────────────────────────
  // 6. 知性系
  // ─────────────────────────────

  {
    id: 'sp_sensor',
    nameJa: '感知菌',
    category: 'intel',
    trigger: {
      strains: ['photo', 'motor', 'neural'],
    },
    baseRate: 0.50,
    effect: { networkDensity: 0.003 },
    onEvolve: { organCount: 1 },
  },
  {
    id: 'sp_processor',
    nameJa: '処理菌',
    category: 'intel',
    trigger: {
      strains: ['photo', 'neural'],
      minOrgans: 1,
    },
    baseRate: 0.40,
    effect: { networkDensity: 0.004 },
    onEvolve: { organCount: 1 },
  },
  {
    id: 'sp_memory',
    nameJa: '記憶菌',
    category: 'intel',
    trigger: {
      strains: ['neural', 'symbiont', 'armor'],
      minGen: 100,
    },
    baseRate: 0.30,
    effect: { networkDensity: 0.003 },
    onEvolve: {},
  },
  {
    id: 'sp_judgment',
    nameJa: '判断菌',
    category: 'intel',
    trigger: {
      strains: ['neural', 'symbiont', 'photo'],
      thinkingLevel: 2,
    },
    baseRate: 0.25,
    effect: { networkDensity: 0.005 },
    onEvolve: {},
  },
  {
    id: 'sp_emergence',
    nameJa: '創発菌',
    category: 'intel',
    trigger: {
      balancedAll: true,
      thinkingLevel: 2,
      minPop: 1000,
      minDiversity: 0.85,
    },
    baseRate: 0.15,
    effect: { networkDensity: 0.01 },
    onEvolve: { networkDensity: 0.3 },
  },
];

// IDで引くためのMap
export const SPECIES_MAP = Object.fromEntries(EVOLVED_SPECIES.map(s => [s.id, s]));
