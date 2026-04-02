import { EVOLVED_SPECIES } from './SpeciesData.js';
import { GameState } from './GameState.js';

/**
 * 毎世代呼ばれる進化種チェック
 * 条件を満たした進化種を確率判定し、発現したIDを返す
 */
export function checkEvolution(environmentFlags = {}) {
  const c = GameState.colony;
  const diversity = GameState.diversity;
  const strainKeys = new Set(c.strains.filter(s => s.population > 0).map(s => s.key));
  const evolved = new Set(c.evolvedSpecies);
  const newlyEvolved = [];

  for (const sp of EVOLVED_SPECIES) {
    if (evolved.has(sp.id)) continue; // 既に発現済み
    if (!meetsTrigger(sp.trigger, strainKeys, c, diversity, environmentFlags)) continue;

    // 進化率に環境ボーナスを加算
    const envBonus = getEnvBonus(sp.id, environmentFlags);
    const rate = Math.min(0.98, sp.baseRate + envBonus);

    if (Math.random() < rate * 0.02) { // 1世代あたりの発現確率はbaseRateの1/50
      applyEvolvedEffect(sp, c);
      c.evolvedSpecies.push(sp.id);
      evolved.add(sp.id);
      newlyEvolved.push(sp.id);
      GameState.recordDiscovery(sp.id);
      const name = sp.nameJa || sp.id;
      GameState.addLog(`🧬 進化種発現：${name}（${sp.category}）`);
    }
  }

  return newlyEvolved;
}

function meetsTrigger(trigger, strainKeys, c, diversity, envFlags) {
  // 必要株
  if (trigger.strains) {
    if (!trigger.strains.every(k => strainKeys.has(k))) return false;
  }

  // 均衡配合チェック
  if (trigger.balancedAll) {
    const total = c.totalPopulation;
    if (total === 0) return false;
    const ratios = c.strains.filter(s => s.population > 0).map(s => s.population / total);
    if (ratios.some(r => r < 0.10 || r > 0.50)) return false;
  }

  // 最低比率
  if (trigger.minRatio) {
    const total = c.totalPopulation || 1;
    for (const { key, ratio } of trigger.minRatio) {
      const strain = c.strains.find(s => s.key === key);
      if (!strain || strain.population / total < ratio) return false;
    }
  }

  // 多様性
  if (trigger.minDiversity !== undefined && diversity < trigger.minDiversity) return false;

  // 器官数
  if (trigger.minOrgans !== undefined && c.organCount < trigger.minOrgans) return false;

  // 世代数
  if (trigger.minGen !== undefined && c.generation < trigger.minGen) return false;

  // 個体数
  if (trigger.minPop !== undefined && c.totalPopulation < trigger.minPop) return false;

  // 思考レベル
  if (trigger.thinkingLevel !== undefined && c.thinkingLevel < trigger.thinkingLevel) return false;

  // 環境
  if (trigger.environment && trigger.environment !== 'any') {
    if (!envFlags[trigger.environment]) return false;
  }

  // 経験イベント
  if (trigger.events) {
    const expEvents = new Set(c.experiencedEvents || []);
    if (!trigger.events.every(e => expEvents.has(e))) return false;
  }

  return true;
}

function getEnvBonus(speciesId, envFlags) {
  const ENV_BONUS_TABLE = {
    high_temp: { sp_high_temp: 0.30, sp_acid: 0.20, sp_cooling: 0.25 },
    low_temp:  { sp_low_temp: 0.30, sp_dormancy: 0.15 },
    gas_giant: { sp_gas_harvester: 0.30, sp_high_pressure: 0.25 },
    vacuum:    { sp_vacuum: 0.20, sp_long_spore: 0.15 },
    flare:     { sp_radiation: 0.35, sp_mag_field: 0.25 },
    famine:    { sp_long_spore: 0.20, sp_dormancy: 0.25, sp_repair: 0.15 },
    planet:    { sp_atmo_producer: 0.15, sp_shell_mycelium: 0.10, sp_soil_former: 0.10 },
    lagrange:  { sp_em_comm: 0.20, sp_relay: 0.15 },
  };

  let bonus = 0;
  for (const [flag, table] of Object.entries(ENV_BONUS_TABLE)) {
    if (envFlags[flag] && table[speciesId]) {
      bonus += table[speciesId];
    }
  }
  return bonus;
}

function applyEvolvedEffect(sp, c) {
  if (!sp.onEvolve) return;
  const e = sp.onEvolve;
  if (e.energyBonus)      c.energy          = Math.min(200, c.energy + e.energyBonus);
  if (e.sporeDurability)  c.sporeDurability  = Math.min(1.0, c.sporeDurability + e.sporeDurability);
  if (e.networkDensity)   c.networkDensity   = Math.min(1.0, c.networkDensity  + e.networkDensity);
  if (e.organCount)       c.organCount       = Math.min(6,   c.organCount      + e.organCount);
}
