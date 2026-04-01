import Phaser from 'phaser';
import { GameState } from '../core/GameState.js';
import { stepGeneration } from '../core/Simulation.js';

const DEST_LABELS = {
  lagrange:  'ラグランジュポイント',
  trojan:    'トロヤ群',
  planet:    '岩石惑星',
  gas_giant: 'ガス惑星',
};

const ACTIONS = [
  { key: 'terraform',    label: 'テラフォーミング', req: (c) => c.organCount >= 2 },
  { key: 'gas_harvest',  label: 'ガス資源採取',     req: (c) => c.organCount >= 1 },
  { key: 'descend',      label: '降下',             req: (c) => c.sporeDurability > 0.5 },
  { key: 'spore_cannon', label: '胞子砲台化',       req: (c) => c.organCount >= 3 && c.totalPopulation > 500 },
];

export class SurfaceScene extends Phaser.Scene {
  constructor() { super('SurfaceScene'); }

  create() {
    const { width, height } = this.scale;
    const dest = DEST_LABELS[GameState.destination] || '天体';

    this.add.rectangle(0, 0, width, height, 0x010a04).setOrigin(0);

    this.add.text(width / 2, 28, `④ 天体表面 — ${dest}`, {
      fontSize: '20px', color: '#aaffaa', fontFamily: 'monospace'
    }).setOrigin(0.5);

    // ステータス
    this.statusText = this.add.text(20, 70, '', {
      fontSize: '13px', color: '#ccffee', fontFamily: 'monospace', lineSpacing: 6
    });

    // ログ
    this.add.text(width - 220, 60, 'イベントログ', {
      fontSize: '12px', color: '#667788', fontFamily: 'monospace'
    });
    this.logText = this.add.text(width - 220, 80, '', {
      fontSize: '11px', color: '#aabbcc', fontFamily: 'monospace',
      lineSpacing: 4, wordWrap: { width: 200 }
    });

    // アクションボタン
    this.add.text(20, 260, '操作', { fontSize: '13px', color: '#88aacc', fontFamily: 'monospace' });
    this.actionBtns = [];
    ACTIONS.forEach((action, i) => {
      const c = GameState.colony;
      const available = action.req(c);
      const btn = this.add.text(20, 285 + i * 44, action.label, {
        fontSize: '13px',
        color: available ? '#ffffff' : '#445544',
        fontFamily: 'monospace',
        backgroundColor: available ? '#113322' : '#0a1a0a',
        padding: { x: 10, y: 6 }
      });
      if (available) {
        btn.setInteractive({ useHandCursor: true }).on('pointerdown', () => {
          this.executeAction(action.key);
        });
      }
      this.actionBtns.push({ btn, action });
    });

    // 次の放出ボタン
    this.add.text(width / 2, height - 90, '↩ スフィアに再収容', {
      fontSize: '13px', color: '#aaaaaa', fontFamily: 'monospace',
      backgroundColor: '#222222', padding: { x: 12, y: 6 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        GameState.addLog('天体表面から一部をスフィアに再収容');
        this.scene.start('SphereScene');
      });

    this.add.text(width / 2, height - 50, '次の天体へ胞子を放出 →', {
      fontSize: '14px', color: '#ffffff', fontFamily: 'monospace',
      backgroundColor: '#223311', padding: { x: 16, y: 8 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        GameState.addLog('次の天体へ：胞子放出フェーズへ');
        this.scene.start('ReleaseScene');
      });

    // シミュレーションタイマー（表面では継続進化）
    this.simTimer = this.time.addEvent({
      delay: 800,
      callback: () => {
        stepGeneration();
        this.updateDisplay();
        this.refreshActionBtns();
      },
      loop: true,
    });

    this.updateDisplay();
  }

  executeAction(key) {
    const c = GameState.colony;
    switch (key) {
      case 'terraform':
        c.energy = Math.min(200, c.energy + 20);
        GameState.addLog('🌍 テラフォーミング開始：環境改変中');
        break;
      case 'gas_harvest':
        c.energy = Math.min(200, c.energy + 30);
        GameState.addLog('⛽ ガス資源採取：エネルギー収支改善');
        break;
      case 'descend':
        c.diversity = Math.min(1.0, c.diversity + 0.05);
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
      if (available && !btn.input) {
        btn.setInteractive({ useHandCursor: true }).on('pointerdown', () => {
          this.executeAction(action.key);
        });
      }
    });
  }

  updateDisplay() {
    const c = GameState.colony;
    const thinking = ['反射', '神経', '思考', '創発'][c.thinkingLevel];
    this.statusText.setText([
      `世代         : ${c.generation}`,
      `個体数       : ${c.totalPopulation.toLocaleString()}`,
      `エネルギー   : ${c.energy.toFixed(1)}`,
      `多様性       : ${(c.diversity * 100).toFixed(1)}%`,
      `菌糸密度     : ${(c.networkDensity * 100).toFixed(1)}%`,
      `胞子耐久度   : ${(c.sporeDurability * 100).toFixed(1)}%`,
      `器官数       : ${c.organCount}`,
      `思考レベル   : ${thinking}`,
    ].join('\n'));

    const logLines = GameState.log.slice(0, 14).map(e => `[${e.turn}] ${e.message}`);
    this.logText.setText(logLines.join('\n'));
  }
}
