import { attachMenuBar } from '../ui/MenuBar.js';
import Phaser from 'phaser';
import { GameState } from '../core/GameState.js';

const DEST_CONFIG = {
  lagrange:  { label: 'ラグランジュポイント', travelTime: 3000, successBase: 0.85 },
  trojan:    { label: 'トロヤ群',             travelTime: 5000, successBase: 0.70 },
  planet:    { label: '岩石惑星',             travelTime: 6000, successBase: 0.65 },
  gas_giant: { label: 'ガス惑星',             travelTime: 7000, successBase: 0.50 },
};

export class ApproachScene extends Phaser.Scene {
  constructor() { super('ApproachScene'); }

  create() {
    const { width, height } = this.scale;
    const config = DEST_CONFIG[GameState.destination] || DEST_CONFIG.lagrange;

    this.add.rectangle(0, 0, width, height, 0x000105).setOrigin(0);

    this.add.text(width / 2, 28, '③ 天体近傍', {
      fontSize: '22px', color: '#ccaaff', fontFamily: 'monospace'
    }).setOrigin(0.5);

    this.add.text(width / 2, 70, `目標：${config.label}`, {
      fontSize: '14px', color: '#aaaacc', fontFamily: 'monospace'
    }).setOrigin(0.5);

    // 胞子アニメーション（簡易）
    this.spores = [];
    for (let i = 0; i < 30; i++) {
      const x = Phaser.Math.Between(50, width - 50);
      const y = Phaser.Math.Between(100, height - 100);
      const dot = this.add.circle(x, y, 2, 0x88ffaa, 0.6);
      this.spores.push(dot);
      this.tweens.add({
        targets: dot,
        x: x + Phaser.Math.Between(-20, 20),
        y: y + Phaser.Math.Between(30, 80),
        alpha: { from: 0.8, to: 0.2 },
        duration: Phaser.Math.Between(1500, config.travelTime),
        ease: 'Sine.easeIn',
      });
    }

    // 進行バー
    this.add.text(width / 2, height - 120, '飛行中...', {
      fontSize: '13px', color: '#888899', fontFamily: 'monospace'
    }).setOrigin(0.5);

    const barBg = this.add.rectangle(width / 2, height - 90, 300, 14, 0x222233).setOrigin(0.5);
    this.progressBar = this.add.rectangle(width / 2 - 150, height - 90, 0, 14, 0x5544aa).setOrigin(0, 0.5);

    this.statusText = this.add.text(width / 2, height - 60, '', {
      fontSize: '12px', color: '#aaaacc', fontFamily: 'monospace'
    }).setOrigin(0.5);

    // 飛行進行
    this.tweens.add({
      targets: this.progressBar,
      width: 300,
      duration: config.travelTime,
      ease: 'Linear',
      onComplete: () => this.resolveArrival(config),
    });

    // スキルによる介入の余地表示
    const c = GameState.colony;
    const hasGravitySense = c.organCount >= 1;
    const hint = hasGravitySense
      ? '重力感知あり：誘導可能'
      : '重力感知なし：流れのまま';
    this.add.text(width / 2, height - 160, hint, {
      fontSize: '12px', color: hasGravitySense ? '#88ffaa' : '#ff8866', fontFamily: 'monospace'
    }).setOrigin(0.5);

    attachMenuBar(this);
  }

  resolveArrival(config) {
    const c = GameState.colony;
    const hasGravitySense = c.organCount >= 1;
    const successRate = Math.min(0.98,
      config.successBase
      + c.sporeDurability * 0.2
      + (hasGravitySense ? 0.1 : 0)
    );
    const roll = Math.random();

    if (roll < successRate * 0.3) {
      // 完全定着
      GameState.addLog(`✅ 完全定着成功：${config.label}`);
      this.statusText.setText('定着成功！').setColor('#88ffaa');
      GameState.phase = 'surface';
      this.time.delayedCall(1500, () => this.scene.start('SurfaceScene'));
    } else if (roll < successRate) {
      // 部分定着（株の一部のみ生き残り）
      const survived = c.strains
        .filter(s => s.population > 0)
        .sort(() => Math.random() - 0.5)
        .slice(0, Math.max(1, Math.floor(c.strains.length * 0.5)));
      c.strains = survived.map(s => ({ ...s, population: Math.floor(s.population * 0.3) }));
      c.totalPopulation = c.strains.reduce((sum, s) => sum + s.population, 0);
      GameState.addLog(`⚠ 部分定着：${c.strains.length}種が生き残り`);
      this.statusText.setText(`部分定着（${c.strains.length}種）`).setColor('#ffcc44');
      GameState.phase = 'surface';
      this.time.delayedCall(1500, () => this.scene.start('SurfaceScene'));
    } else {
      // 全滅
      GameState.addLog('💀 全滅：宇宙線・環境に耐えられなかった');
      this.statusText.setText('全滅...').setColor('#ff4444');
      GameState.saveHistory('collapse');
      this.time.delayedCall(2000, () => this.scene.start('GameOverScene'));
    }
  }
}
