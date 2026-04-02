import { attachMenuBar } from '../ui/MenuBar.js';
import Phaser from 'phaser';
import { GameState, RESOURCE_LABELS } from '../core/GameState.js';
import { stepGeneration } from '../core/Simulation.js';

export class SphereScene extends Phaser.Scene {
  constructor() { super('SphereScene'); }

  create() {
    const { width, height } = this.scale;

    this.add.rectangle(0, 0, width, height, 0x000511).setOrigin(0);

    this.add.text(width / 2, 22, '① クロノスフィア — シミュレーション中', {
      fontSize: '18px', color: '#88ffcc', fontFamily: 'monospace'
    }).setOrigin(0.5);

    // ロック表示
    this.add.text(width / 2, 46, '投入設計は確定済み（変更不可）', {
      fontSize: '11px', color: '#556655', fontFamily: 'monospace'
    }).setOrigin(0.5);

    // パラメータ
    this.statusText = this.add.text(20, 65, '', {
      fontSize: '12px', color: '#ccffee', fontFamily: 'monospace', lineSpacing: 5
    });

    // 菌種内訳
    this.add.text(20, 255, '菌種内訳', { fontSize: '12px', color: '#667788', fontFamily: 'monospace' });
    this.strainText = this.add.text(20, 272, '', {
      fontSize: '11px', color: '#aabbaa', fontFamily: 'monospace', lineSpacing: 4
    });

    // 環境フラグ
    this.add.text(20, 360, '環境', { fontSize: '12px', color: '#667788', fontFamily: 'monospace' });
    this.flagText = this.add.text(20, 376, '', {
      fontSize: '11px', color: '#88bbaa', fontFamily: 'monospace'
    });

    // 警告表示
    this.warningText = this.add.text(width / 2, 58, '', {
      fontSize: '12px', color: '#ff4444', fontFamily: 'monospace',
      backgroundColor: '#2a0000', padding: { x: 10, y: 4 }
    }).setOrigin(0.5).setVisible(false);

    // ログ
    this.add.text(width - 230, 55, 'イベントログ', {
      fontSize: '12px', color: '#667788', fontFamily: 'monospace'
    });
    this.logText = this.add.text(width - 230, 72, '', {
      fontSize: '11px', color: '#aabbcc', fontFamily: 'monospace',
      lineSpacing: 4, wordWrap: { width: 215 }
    });

    // 時間倍率（変更可）
    this.add.text(20, 390, '時間倍率（変更可）', { fontSize: '11px', color: '#667788', fontFamily: 'monospace' });
    this.timeRateBtns = {};
    [1, 10, 100, 1000].forEach((rate, i) => {
      const btn = this.add.text(20 + i * 75, 408, `×${rate}`, {
        fontSize: '12px', color: '#ffffff', fontFamily: 'monospace',
        backgroundColor: rate === GameState.setup.timeRate ? '#225544' : '#112233',
        padding: { x: 8, y: 4 }
      }).setInteractive({ useHandCursor: true }).on('pointerdown', () => {
        GameState.setup.timeRate = rate;
        const delay = Math.max(80, 800 / Math.sqrt(rate));
        this.simTimer.delay = delay;
        this.refreshTimeRateBtns();
      });
      this.timeRateBtns[rate] = btn;
    });

    // ボタン群
    this.add.text(width / 2, height - 70, '↩ 設計をやり直す', {
      fontSize: '12px', color: '#556655', fontFamily: 'monospace',
      backgroundColor: '#0a1a0a', padding: { x: 10, y: 5 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        GameState.saveHistory('abandoned');
        this.simTimer.remove();
        this.scene.start('SetupScene');
      });

    this.add.text(width / 2, height - 38, '② 胞子を放出する →', {
      fontSize: '14px', color: '#ffffff', fontFamily: 'monospace',
      backgroundColor: '#115533', padding: { x: 16, y: 8 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        this.simTimer.remove();
        this.scene.start('ReleaseScene');
      });

    // シミュレーションタイマー
    const initDelay = Math.max(80, 800 / Math.sqrt(GameState.setup.timeRate));
    this.simTimer = this.time.addEvent({
      delay: initDelay,
      callback: () => {
        const result = stepGeneration();
        this.updateDisplay();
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

  refreshTimeRateBtns() {
    Object.entries(this.timeRateBtns).forEach(([rate, btn]) => {
      btn.setBackgroundColor(Number(rate) === GameState.setup.timeRate ? '#225544' : '#112233');
    });
  }

  updateDisplay() {
    const c = GameState.colony;
    const thinking = ['反射', '神経', '思考', '創発'][c.thinkingLevel];
    const endGenLabel = GameState.setup.endGeneration > 0
      ? ` / ${GameState.setup.endGeneration}世代`
      : '';

    const balance = c.energyIn - c.energyOut;
    const balanceSign = balance >= 0 ? '+' : '';
    const balanceStr = `${balanceSign}${balance.toFixed(1)}/世代`;
    const balanceColor = balance > 0.5 ? '✚' : balance < -0.5 ? '▼' : '─';

    this.statusText.setText([
      `世代         : ${c.generation}${endGenLabel}`,
      `経過年数     : ${c.year.toLocaleString()} 年`,
      `総個体数     : ${c.totalPopulation.toLocaleString()}`,
      `エネルギー   : ${c.energy.toFixed(1)}  収支 ${balanceColor}${balanceStr}`,
      `  産出: ${c.energyIn.toFixed(2)}  消費: ${c.energyOut.toFixed(2)}`,
      `菌糸密度     : ${(c.networkDensity * 100).toFixed(1)}%`,
      `多様性       : ${(GameState.diversity * 100).toFixed(1)}%`,
      `胞子耐久度   : ${(c.sporeDurability * 100).toFixed(1)}%`,
      `器官数       : ${c.organCount}`,
      `思考レベル   : ${thinking}`,
      `環境         : ${RESOURCE_LABELS[GameState.setup.resourceType]}`,
    ].join('\n'));

    this.strainText.setText(
      c.strains.map(s => `${s.label}: ${s.population.toLocaleString()}`).join('\n')
    );

    const FLAG_LABELS = { famine: '飢餓', flare: 'フレア', vacuum: '真空' };
    const activeFlags = Object.keys(GameState.environmentFlags)
      .filter(k => GameState.environmentFlags[k])
      .map(k => FLAG_LABELS[k] || k);
    this.flagText.setText(activeFlags.length > 0 ? activeFlags.join('  ') : '—');

    const logLines = GameState.log.slice(0, 16).map(e => `[${e.turn}] ${e.message}`);
    this.logText.setText(logLines.join('\n'));

    const warn = GameState.warningLevel;
    if (warn === 2) {
      this.warningText.setText('⚠ 絶滅危機：エネルギー枯渇・個体数減少中')
        .setColor('#ff4444').setBackgroundColor('#2a0000').setVisible(true);
    } else if (warn === 1) {
      this.warningText.setText('⚠ エネルギー不足（危険域）')
        .setColor('#ffaa44').setBackgroundColor('#1a1000').setVisible(true);
    } else {
      this.warningText.setVisible(false);
    }
  }
}
