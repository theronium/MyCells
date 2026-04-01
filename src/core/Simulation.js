import { GameState } from './GameState.js';
import { checkEvolution } from './EvolutionEngine.js';

const RESOURCE_BONUS = {
  rich:   { energy: 8,  mutation: 0.005 },
  famine: { energy: -3, mutation: 0.02  },
  rival:  { energy: 2,  mutation: 0.01  },
  unique: { energy: 4,  mutation: 0.015 },
  mixed:  { energy: 3,  mutation: 0.01  },
};

const THINKING_LABELS = ['反射', '神経', '思考', '創発'];
const YEARS_PER_GEN = 10; // 1世代 = 10年

export function stepGeneration() {
  const c = GameState.colony;
  const bonus = RESOURCE_BONUS[GameState.setup.resourceType] || RESOURCE_BONUS.rich;

  c.generation++;
  c.year = c.generation * YEARS_PER_GEN;

  // エネルギー変動
  const maintenanceCost = 1 + c.organCount * 0.5 + c.thinkingLevel * 0.8;
  c.energy = Math.min(200, Math.max(0, c.energy + bonus.energy - maintenanceCost));

  // 菌糸密度
  const diversity = GameState.diversity;
  c.networkDensity = Math.min(1.0, c.networkDensity + 0.004 * (c.energy / 100));

  // 各株の個体数を更新
  const growthRate = c.energy > 0 ? 1 + 0.05 * (c.energy / 100) : 0.85;
  c.strains = c.strains.map(s => ({
    ...s,
    population: Math.max(0, Math.floor(s.population * growthRate)),
  }));
  c.totalPopulation = c.strains.reduce((sum, s) => sum + s.population, 0);

  // 胞子耐久度
  const hasSpore = GameState.hasStrain('spore');
  c.sporeDurability = Math.min(1.0, c.sporeDurability + (hasSpore ? 0.003 : 0.001));

  // イベント判定
  checkEvents(bonus.mutation);
  checkOrganDifferentiation();
  checkThinkingEvolution();

  // 進化種チェック（環境フラグはGameState.environmentFlagsから取得）
  checkEvolution(GameState.environmentFlags || {});

  // 終了世代チェック
  const endGen = GameState.setup.endGeneration;
  if (endGen > 0 && c.generation >= endGen) {
    GameState.addLog(`⏹ 設定世代（${endGen}世代）に到達`);
    return 'end';
  }

  // 崩壊チェック
  if (c.totalPopulation <= 0) {
    GameState.addLog('💀 群崩壊：全個体消滅');
    return 'collapse';
  }

  return 'continue';
}

function checkEvents(mutationRate) {
  const c = GameState.colony;

  if (c.energy <= 10 && c.energy > 0) {
    GameState.addLog('⚠ 飢餓状態：選択圧が上昇');
    if (!c.experiencedEvents.includes('famine')) c.experiencedEvents.push('famine');
  }

  // 断続平衡
  const pressure = mutationRate * GameState.diversity * (c.energy < 20 ? 3 : 1);
  if (Math.random() < pressure) {
    GameState.addLog('⚡ 断続平衡発動：急激な形質変化');
    c.sporeDurability = Math.min(1.0, c.sporeDurability + 0.05);
    c.networkDensity  = Math.min(1.0, c.networkDensity  + 0.05);
  }

  // クオラム発火
  if (c.networkDensity > 0.7 && c.totalPopulation > 500 && Math.random() < 0.08) {
    GameState.addLog('🔥 クオラム発火：群スキルが解放');
  }

  // 恒星フレア（低確率）
  if (Math.random() < 0.005) {
    GameState.addLog('☀ 恒星フレア：変異率が一時上昇');
    c.sporeDurability = Math.max(0, c.sporeDurability - 0.05);
    if (!c.experiencedEvents.includes('flare')) c.experiencedEvents.push('flare');
    GameState.environmentFlags = { ...GameState.environmentFlags, flare: true };
  }
}

function checkOrganDifferentiation() {
  const c = GameState.colony;
  const maxOrgans = Math.floor(GameState.diversity * 6);
  if (c.organCount < maxOrgans && c.networkDensity > 0.4 && c.energy > 30) {
    if (Math.random() < 0.04) {
      c.organCount++;
      const organs = ['感覚器官', '処理器官', '推進器官', '貯蔵器官', '防護器官', '通信器官'];
      const name = organs[c.organCount - 1] || '複合器官';
      GameState.addLog(`🌿 器官分化：${name}が発現`);
      if (!c.evolvedSpecies.includes(name)) c.evolvedSpecies.push(name);
    }
  }
}

function checkThinkingEvolution() {
  const c = GameState.colony;
  if (c.thinkingLevel >= 3) return;

  const thresholds = [
    { level: 1, cond: () => c.organCount >= 1 && c.networkDensity > 0.3 },
    { level: 2, cond: () => c.organCount >= 2 && c.networkDensity > 0.5 && c.generation > 20 },
    { level: 3, cond: () => c.organCount >= 3 && c.networkDensity > 0.8 && c.totalPopulation > 1000 },
  ];

  const next = thresholds[c.thinkingLevel];
  if (next && next.cond() && Math.random() < 0.03) {
    c.thinkingLevel++;
    const label = THINKING_LABELS[c.thinkingLevel];
    GameState.addLog(`🧠 思考進化：${label}段階に到達`);
  }
}
