import { attachMenuBar } from '../ui/MenuBar.js';
import Phaser from 'phaser';
import { GameState } from '../core/GameState.js';
import { stepGeneration } from '../core/Simulation.js';

const DEST_LABELS = {
  lagrange:  'ラグランジュポイント',
  trojan:    'トロヤ群',
  planet:    '岩石惑星',
  gas_giant: 'ガス惑星',
};

// 移動先の基本環境フラグ
const DEST_BASE_FLAGS = {
  lagrange:  { lagrange: true, vacuum: true },
  trojan:    { vacuum: true, low_gravity: true },
  planet:    { planet: true },
  gas_giant: { gas_giant: true, high_pressure: true },
};

// 惑星の温度帯プリセット（岩石惑星・トロヤ群のみ追加選択）
const TEMP_PRESETS = [
  { key: 'temperate', label: '温帯',   flags: {},                        color: '#114422' },
  { key: 'hot',       label: '高温',   flags: { high_temp: true },       color: '#442211' },
  { key: 'cold',      label: '低温',   flags: { low_temp: true },        color: '#112244' },
  { key: 'volcanic',  label: '火山',   flags: { high_temp: true },       color: '#331100' },
  { key: 'icy',       label: '氷天体', flags: { low_temp: true, low_gravity: true }, color: '#113344' },
];

const ACTIONS = [
  { key: 'terraform',    label: 'テラフォーミング', req: (c) => c.organCount >= 2 },
  { key: 'gas_harvest',  label: 'ガス資源採取',     req: (c) => c.organCount >= 1 },
  { key: 'descend',      label: '降下',             req: (c) => c.sporeDurability > 0.5 },
  { key: 'spore_cannon', label: '胞子砲台化',       req: (c) => c.organCount >= 3 && c.totalPopulation > 500 },
];

const FLAG_LABELS = {
  planet:        '岩石天体',
  gas_giant:     'ガス惑星',
  vacuum:        '真空',
  high_temp:     '高温',
  low_temp:      '低温',
  low_gravity:   '低重力',
  lagrange:      'L点',
  high_pressure: '高圧',
  flare:         'フレア',
  famine:        '飢餓',
};

export class SurfaceScene extends Phaser.Scene {
  constructor() { super('SurfaceScene'); }

  create() {
    const { width, height } = this.scale;
    const dest = GameState.destination || 'planet';
    const destLabel = DEST_LABELS[dest] || '天体';

    // 基本フラグをセット（前の天体のフラグは引き継がない）
    GameState.environmentFlags = { ...DEST_BASE_FLAGS[dest] || {} };
    GameState.addLog(`📍 定着：${destLabel}（環境フラグ更新）`);

    this.add.rectangle(0, 0, width, height, 0x010a04).setOrigin(0);

    this.add.text(width / 2, 22, `④ 天体表面 — ${destLabel}`, {
      fontSize: '18px', color: '#aaffaa', fontFamily: 'monospace'
    }).setOrigin(0.5);

    // ステータス
    this.statusText = this.add.text(20, 55, '', {
      fontSize: '12px', color: '#ccffee', fontFamily: 'monospace', lineSpacing: 5
    });

    // 環境フラグ表示
    this.add.text(20, 230, '環境', { fontSize: '12px', color: '#667788', fontFamily: 'monospace' });
    this.flagText = this.add.text(20, 248, '', {
      fontSize: '11px', color: '#88bbaa', fontFamily: 'monospace', lineSpacing: 3
    });

    // 温度帯選択（惑星・トロヤ群のみ）
    if (dest === 'planet' || dest === 'trojan') {
      this.add.text(20, 308, '温度帯', { fontSize: '12px', color: '#667788', fontFamily: 'monospace' });
      this.tempBtns = {};
      TEMP_PRESETS.forEach((tp, i) => {
        const btn = this.add.text(20 + i * 74, 326, tp.label, {
          fontSize: '11px', color: '#cccccc', fontFamily: 'monospace',
          backgroundColor: tp.key === 'temperate' ? '#225544' : tp.color,
          padding: { x: 6, y: 4 }
        }).setInteractive({ useHandCursor: true })
          .on('pointerdown', () => this.setTempPreset(tp));
        this.tempBtns[tp.key] = btn;
      });
      this.currentTempKey = 'temperate';
    }

    // アクションボタン
    const actionY = (dest === 'planet' || dest === 'trojan') ? 372 : 328;
    this.add.text(20, actionY, '操作', { fontSize: '12px', color: '#88aacc', fontFamily: 'monospace' });
    this.actionBtns = [];
    ACTIONS.forEach((action, i) => {
      const c = GameState.colony;
      const available = action.req(c);
      const btn = this.add.text(20, actionY + 20 + i * 36, action.label, {
        fontSize: '12px',
        color: available ? '#ffffff' : '#445544',
        fontFamily: 'monospace',
        backgroundColor: available ? '#113322' : '#0a1a0a',
        padding: { x: 8, y: 5 }
      });
      if (available) {
        btn.setInteractive({ useHandCursor: true }).on('pointerdown', () => this.executeAction(action.key));
      }
      this.actionBtns.push({ btn, action });
    });

    // ログ
    this.add.text(width - 230, 50, 'イベントログ', {
      fontSize: '12px', color: '#667788', fontFamily: 'monospace'
    });
    this.logText = this.add.text(width - 230, 68, '', {
      fontSize: '11px', color: '#aabbcc', fontFamily: 'monospace',
      lineSpacing: 4, wordWrap: { width: 215 }
    });

    // 時間倍率（天体表面）
    this.surfTimeRate = GameState.setup.timeRate;
    this.add.text(width - 230, 320, '時間倍率', { fontSize: '11px', color: '#667788', fontFamily: 'monospace' });
    this.surfTimeBtns = {};
    [1, 10, 100].forEach((rate, i) => {
      const btn = this.add.text(width - 230 + i * 68, 336, `×${rate}`, {
        fontSize: '12px', color: '#ffffff', fontFamily: 'monospace',
        backgroundColor: rate === this.surfTimeRate ? '#225544' : '#112233',
        padding: { x: 8, y: 4 }
      }).setInteractive({ useHandCursor: true }).on('pointerdown', () => {
        this.surfTimeRate = rate;
        this.simTimer.delay = Math.max(100, 800 / Math.sqrt(rate));
        Object.entries(this.surfTimeBtns).forEach(([r, b]) =>
          b.setBackgroundColor(Number(r) === rate ? '#225544' : '#112233'));
      });
      this.surfTimeBtns[rate] = btn;
    });

    // ボタン
    this.add.text(width / 2, height - 55, '↩ スフィアに再収容', {
      fontSize: '12px', color: '#aaaaaa', fontFamily: 'monospace',
      backgroundColor: '#222222', padding: { x: 12, y: 6 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        GameState.recordLanding();
        GameState.addLog('天体表面から一部をスフィアに再収容');
        this.simTimer.remove();
        this.scene.start('SphereScene');
      });

    this.add.text(width / 2, height - 22, '次の天体へ胞子を放出 →', {
      fontSize: '13px', color: '#ffffff', fontFamily: 'monospace',
      backgroundColor: '#223311', padding: { x: 14, y: 7 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        GameState.recordLanding();
        GameState.addLog('次の天体へ：胞子放出フェーズへ');
        this.simTimer.remove();
        this.scene.start('ReleaseScene');
      });

    // シミュレーションタイマー
    const initDelay = Math.max(100, 800 / Math.sqrt(this.surfTimeRate));
    this.simTimer = this.time.addEvent({
      delay: initDelay,
      callback: () => {
        const result = stepGeneration();
        this.updateDisplay();
        this.refreshActionBtns();
        if (result === 'collapse' || result === 'end') {
          this.simTimer.remove();
          GameState.saveHistory(result);
          this.time.delayedCall(1500, () => this.scene.start('GameOverScene'));
        }
      },
      loop: true,
    });

    this.updateDisplay();
    attachMenuBar(this);
  }

  setTempPreset(tp) {
    // 以前の温度フラグを除去してから新しいフラグを適用
    const base = { ...DEST_BASE_FLAGS[GameState.destination] || {} };
    GameState.environmentFlags = { ...base, ...tp.flags };
    this.currentTempKey = tp.key;
    Object.entries(this.tempBtns).forEach(([key, btn]) => {
      const preset = TEMP_PRESETS.find(p => p.key === key);
      btn.setBackgroundColor(key === tp.key ? '#225544' : preset.color);
    });
    GameState.addLog(`🌡 温度帯変更：${tp.label}`);
    this.updateDisplay();
  }

  executeAction(key) {
    const c = GameState.colony;
    switch (key) {
      case 'terraform':
        c.energy = Math.min(200, c.energy + 20);
        // テラフォーミング開始でhigh_tempがあれば徐々に緩和
        if (GameState.environmentFlags.high_temp) {
          GameState.addLog('🌍 テラフォーミング：高温環境の改変を開始');
        } else {
          GameState.addLog('🌍 テラフォーミング開始：環境改変中');
        }
        break;
      case 'gas_harvest':
        c.energy = Math.min(200, c.energy + 30);
        GameState.addLog('⛽ ガス資源採取：エネルギー収支改善');
        break;
      case 'descend':
        c.sporeDurability = Math.min(1.0, c.sporeDurability + 0.05);
        GameState.addLog('⬇ 降下：地下資源にアクセス');
        break;
      case 'spore_cannon':
        c.sporeDurability = Math.min(1.0, c.sporeDurability + 0.1);
        GameState.addLog('🚀 胞子砲台化：次の放出到達率↑');
        break;
    }
    this.updateDisplay();
  }

  refreshActionBtns() {
    const c = GameState.colony;
    this.actionBtns.forEach(({ btn, action }) => {
      const available = action.req(c);
      btn.setColor(available ? '#ffffff' : '#445544');
      btn.setBackgroundColor(available ? '#113322' : '#0a1a0a');
      if (available && !btn.input?.enabled) {
        btn.setInteractive({ useHandCursor: true }).on('pointerdown', () => this.executeAction(action.key));
      }
    });
  }

  updateDisplay() {
    const c = GameState.colony;
    const thinking = ['反射', '神経', '思考', '創発'][c.thinkingLevel];
    const endLabel = GameState.setup.endGeneration > 0 ? ` / ${GameState.setup.endGeneration}` : '';

    this.statusText.setText([
      `世代         : ${c.generation}${endLabel}`,
      `経過年数     : ${c.year.toLocaleString()} 年`,
      `個体数       : ${c.totalPopulation.toLocaleString()}`,
      `エネルギー   : ${c.energy.toFixed(1)}`,
      `菌糸密度     : ${(c.networkDensity * 100).toFixed(1)}%`,
      `多様性       : ${(GameState.diversity * 100).toFixed(1)}%`,
      `胞子耐久度   : ${(c.sporeDurability * 100).toFixed(1)}%`,
      `器官数       : ${c.organCount}`,
      `思考レベル   : ${thinking}`,
    ].join('\n'));

    // アクティブな環境フラグを表示
    const activeFlags = Object.keys(GameState.environmentFlags)
      .filter(k => GameState.environmentFlags[k])
      .map(k => FLAG_LABELS[k] || k);
    this.flagText.setText(activeFlags.length > 0 ? activeFlags.join('  ') : '—');

    const logLines = GameState.log.slice(0, 16).map(e => `[${e.turn}] ${e.message}`);
    this.logText.setText(logLines.join('\n'));
  }
}
