// 群の状態を保持するシングルトン
export const GameState = {
  // フェーズ
  phase: 'setup',  // setup | sphere | release | approach | surface

  // 投入設計（SetupSceneで確定、以降変更不可）
  setup: {
    strains: [],        // [{ key, label, population }, ...]
    resourceType: null, // 確定前はnull
    timeRate: 100,
    endGeneration: 0,   // 0=無制限
    locked: false,      // 確定後true
  },

  // 群パラメータ（setupから導出 or シミュレーションで変化）
  colony: {
    generation: 0,
    year: 0,            // 経過年数（世代 × 基準年）
    strains: [],        // 現在の菌種構成 [{ key, label, population }]
    totalPopulation: 0,
    energy: 100,
    energyIn: 0,        // 直前世代の産出量（表示用）
    energyOut: 0,       // 直前世代の消費量（表示用）
    networkDensity: 0.2,
    sporeDurability: 0.3,
    thinkingLevel: 0,   // 0=反射 1=神経 2=思考 3=創発
    organCount: 0,
    evolvedSpecies: [],      // 発現済み進化種ID[]
    organs: [],              // 発現済み器官名[]（evolvedSpecies とは別管理）
    experiencedEvents: [],   // 経験済みイベント ['famine','flare','collision','split']
  },

  // 天体時間倍率（スフィア倍率とは別）
  surfaceTimeRate: 10,

  // 移動先
  destination: null,

  // 環境フラグ（EvolutionEngineが参照）
  environmentFlags: {},

  // イベントログ
  log: [],

  // 投入履歴
  history: [],

  // 逆クロノスフィア — 時間経過なし保存槽
  strainBank: [],

  // 定着天体記録
  landedBodies: [],

  // 図鑑：発見済み進化種 { [id]: { generation, year, environment } }
  discovered: {},

  // 現在発動中の群特性ID[]
  activeTraits: [],

  // 警告レベル（毎世代更新）0=正常 1=注意 2=危機
  warningLevel: 0,

  // 群崩壊の原因（saveHistoryで保存）
  collapseReason: null,

  // シナリオ状態
  scenario: null,       // 選択中のシナリオID
  hintIndex: 0,         // 現在表示中のヒントインデックス

  // 派生値：多様性（種数から計算）
  get diversity() {
    const active = this.colony.strains.filter(s => s.population > 0);
    return Math.min(1.0, active.length / 7);
  },

  addLog(message) {
    const entry = { turn: this.colony.generation, year: this.colony.year, message };
    this.log.unshift(entry);
    if (this.log.length > 100) this.log.pop();
  },

  // 投入設計を確定してシミュレーション開始
  commitSetup() {
    const s = this.setup;
    s.locked = true;
    this.colony.strains = s.strains.map(st => ({ ...st }));
    this.colony.totalPopulation = s.strains.reduce((sum, st) => sum + st.population, 0);
    this.colony.energy = 100;
    this.colony.generation = 0;
    this.colony.year = 0;
    this.colony.organCount = 0;
    this.colony.thinkingLevel = 0;
    this.colony.evolvedSpecies = [];
    this.colony.organs = [];
    this.colony.experiencedEvents = [];
    this.colony.networkDensity = Math.min(0.5, this.diversity * 0.8);
    this.colony.sporeDurability = this.hasStrain('spore') ? 0.5 : 0.2;
    this.activeTraits = [];
    this.environmentFlags = {};
    this.hintIndex = 0;
    this.warningLevel = 0;
    this.collapseReason = null;
    this.log = [];
    this.addLog(`投入確定：${s.strains.map(st => `${st.label}×${st.population}`).join('、')}`);
    this.addLog(`環境：${RESOURCE_LABELS[s.resourceType]}　時間倍率：×${s.timeRate}`);
  },

  hasStrain(key) {
    return this.colony.strains.some(s => s.key === key && s.population > 0);
  },

  // 進化種の発見記録
  recordDiscovery(id) {
    if (this.discovered[id]) return; // 既記録
    this.discovered[id] = {
      generation: this.colony.generation,
      year: this.colony.year,
      environment: { ...this.environmentFlags },
    };
    this.saveDiscovered();
  },

  saveDiscovered() {
    try {
      localStorage.setItem('mycells_discovered', JSON.stringify(this.discovered));
    } catch (e) {}
  },

  loadDiscovered() {
    try {
      const raw = localStorage.getItem('mycells_discovered');
      if (raw) this.discovered = JSON.parse(raw);
    } catch (e) {}
  },

  saveHistory(result) {
    this.history.unshift({
      setup: { ...this.setup, strains: [...this.setup.strains] },
      result,
      collapseReason: this.collapseReason,
      finalGeneration: this.colony.generation,
      finalYear: this.colony.year,
      finalEnergy: this.colony.energy,
      evolvedSpecies: [...this.colony.evolvedSpecies],
      organs: [...this.colony.organs],
      log: this.log.slice(0, 20),
    });
    if (this.history.length > 10) this.history.pop();
  },

  // ── 起動時永続化復元 ──────────────────────────────
  bootstrapPersistentState() {
    this.loadDiscovered();
    this.loadStrainBank();
  },

  // ── ストレインバンク ──────────────────────────────
  addToStrainBank(entry) {
    if (this.strainBank.some(s => s.id === entry.id)) return false;
    this.strainBank.push(entry);
    this.saveStrainBank();
    return true;
  },

  removeFromStrainBank(id) {
    this.strainBank = this.strainBank.filter(s => s.id !== id);
    this.saveStrainBank();
  },

  saveStrainBank() {
    try { localStorage.setItem('mycells_strain_bank', JSON.stringify(this.strainBank)); } catch(e) {}
  },

  loadStrainBank() {
    try {
      const raw = localStorage.getItem('mycells_strain_bank');
      if (raw) this.strainBank = JSON.parse(raw);
    } catch(e) {}
  },

  // ── 定着天体記録 ──────────────────────────────────
  recordLanding() {
    if (!this.destination) return;
    this.landedBodies.push({
      destination: this.destination,
      generation: this.colony.generation,
      year: this.colony.year,
      population: this.colony.totalPopulation,
      energy: this.colony.energy,
      evolvedSpecies: [...this.colony.evolvedSpecies],
      organs: [...this.colony.organs],
    });
  },

  resetSetup() {
    this.setup = {
      strains: [],
      resourceType: null,
      timeRate: 100,
      endGeneration: 0,
      locked: false,
    };
    this.destination = null;
    this.phase = 'setup';
  },

  // ── ラン開始 API ───────────────────────────────────────
  // SetupScene の commit() から呼ぶ。setup への直書きをここに集約。
  prepareAndCommit(strains, resourceType, timeRate, endGeneration) {
    this.setup.strains = strains;
    this.setup.resourceType = resourceType;
    this.setup.timeRate = timeRate;
    this.setup.endGeneration = endGeneration;
    this.commitSetup();
  },

  // ── ナビゲーション API ─────────────────────────────────
  // 移動先を確定してApproachフェーズへ遷移する正規ルート。
  navigate(destination) {
    this.destination = destination;
    this.phase = 'approach';
  },

  // ApproachScene の完全定着成功時に呼ぶ。
  land() {
    this.phase = 'surface';
  },

  // ApproachScene の部分定着時に呼ぶ。colony の直書きをここに集約。
  applyPartialLanding(survivedStrains) {
    this.colony.strains = survivedStrains.map(s => ({ ...s, population: Math.floor(s.population * 0.3) }));
    this.colony.totalPopulation = this.colony.strains.reduce((sum, s) => sum + s.population, 0);
    this.addLog(`⚠ 部分定着：${this.colony.strains.length}種が生き残り`);
    this.phase = 'surface';
  },

  // ── 環境 API ──────────────────────────────────────────
  // environmentFlags の直書きをここに集約。
  setEnvironment(flags) {
    this.environmentFlags = { ...flags };
  },

  // ── 天体アクション API ─────────────────────────────────
  // SurfaceScene の executeAction() から呼ぶ。colony 直書きをここに集約。
  applyColonyAction(key) {
    const c = this.colony;
    switch (key) {
      case 'terraform':
        c.energy = Math.min(200, c.energy + 20);
        this.addLog(this.environmentFlags.high_temp
          ? '🌍 テラフォーミング：高温環境の改変を開始'
          : '🌍 テラフォーミング開始：環境改変中');
        break;
      case 'gas_harvest':
        c.energy = Math.min(200, c.energy + 30);
        this.addLog('⛽ ガス資源採取：エネルギー収支改善');
        break;
      case 'descend':
        c.sporeDurability = Math.min(1.0, c.sporeDurability + 0.05);
        this.addLog('⬇ 降下：地下資源にアクセス');
        break;
      case 'spore_cannon':
        c.sporeDurability = Math.min(1.0, c.sporeDurability + 0.1);
        this.addLog('🚀 胞子砲台化：次の放出到達率↑');
        break;
    }
  },

  // ── 時間倍率 API ───────────────────────────────────────
  setTimeRate(rate) {
    this.setup.timeRate = rate;
  },
};

export const RESOURCE_LABELS = {
  rich:   '潤沢',
  famine: '飢餓',
  rival:  '競合',
  unique: '特異',
  mixed:  '混合',
};

export const RESOURCE_HELP = {
  rich:   '資源が豊富。個体数が安定して増える。進化は緩やか。',
  famine: '資源が乏しい。飢餓が断続平衡を誘発しやすい。崩壊リスクあり。',
  rival:  '競合種が存在。防護・多様性が発達しやすい。',
  unique: '特定の資源のみ存在。特殊代謝経路が開拓されやすい。',
  mixed:  '資源が不均一・変動する。広い適応性と環境変動耐性が育つ。',
};

export const BASE_STRAINS = [
  { key: 'spore',      label: '胞子株',   desc: '胞子外殻・休眠に優れる。拡散・耐久系の進化に有利。' },
  { key: 'photo',      label: '光合成株', desc: 'エネルギー変換が高い。大気産生・感知系の進化に有利。' },
  { key: 'motor',      label: '運動株',   desc: '菌糸伸長が速い。推進・探索系の進化に有利。' },
  { key: 'armor',      label: '耐久株',   desc: '外殻硬度・修復が高い。防護・適合系の進化に有利。' },
  { key: 'symbiont',   label: '共生株',   desc: '他系統との親和性が高い。シェルマイセリウム・統合系に有利。' },
  { key: 'metabolism', label: '代謝株',   desc: '多様な資源変換が得意。採取・改変系の進化に有利。' },
  { key: 'neural',     label: '神経株',   desc: '信号伝達速度が高い。通信・知性系の進化に有利。' },
];

export const PRESETS = [
  {
    label:        '標準',
    desc:         '胞子株と光合成株の均衡。初心者向け。',
    resourceType: 'rich',
    timeRate:     100,
    endGeneration: 0,
    strains: [
      { key: 'spore', label: '胞子株', population: 200 },
      { key: 'photo', label: '光合成株', population: 200 },
    ],
  },
  {
    label:        '飢餓実験',
    desc:         '厳しい資源下で断続平衡を誘発する。崩壊リスク高。',
    resourceType: 'famine',
    timeRate:     100,
    endGeneration: 100,
    strains: [
      { key: 'spore', label: '胞子株', population: 150 },
      { key: 'armor', label: '耐久株', population: 150 },
    ],
  },
  {
    label:        '多様性重視',
    desc:         '全株を少数ずつ。器官化・創発を狙う上級者向け。',
    resourceType: 'mixed',
    timeRate:     10,
    endGeneration: 0,
    strains: BASE_STRAINS.map(s => ({ key: s.key, label: s.label, population: 50 })),
  },
];
