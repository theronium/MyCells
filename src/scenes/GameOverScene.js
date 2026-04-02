import { attachMenuBar } from '../ui/MenuBar.js';
import Phaser from 'phaser';
import { GameState, RESOURCE_LABELS } from '../core/GameState.js';

export class GameOverScene extends Phaser.Scene {
  constructor() { super('GameOverScene'); }

  create() {
    const { width, height } = this.scale;
    const c = GameState.colony;
    const last = GameState.history[0];
    const isCollapse = last?.result === 'collapse';
    const isEnd      = last?.result === 'end';

    this.add.rectangle(0, 0, width, height, 0x050005).setOrigin(0);

    const title = isCollapse ? '群崩壊' : isEnd ? 'シミュレーション終了' : '中断';
    const color = isCollapse ? '#ff6666' : '#aaffcc';
    this.add.text(width / 2, 32, title, {
      fontSize: '26px', color, fontFamily: 'monospace'
    }).setOrigin(0.5);

    // 崩壊原因
    if (isCollapse && last?.collapseReason) {
      this.add.text(width / 2, 62, `崩壊原因：${last.collapseReason}`, {
        fontSize: '13px', color: '#ff9966', fontFamily: 'monospace',
        backgroundColor: '#1a0800', padding: { x: 12, y: 5 }
      }).setOrigin(0.5);
    }

    // 結果サマリ
    const evolved = c.evolvedSpecies.length > 0 ? c.evolvedSpecies.join('、') : 'なし';
    const thinking = ['反射', '神経', '思考', '創発'][c.thinkingLevel];
    const topY = isCollapse ? 100 : 90;
    this.add.text(width / 2, topY, [
      `到達世代     : ${c.generation} 世代`,
      `経過年数     : ${c.year.toLocaleString()} 年`,
      `最終個体数   : ${c.totalPopulation.toLocaleString()}`,
      `最終エネルギー: ${c.energy.toFixed(1)}`,
      `思考レベル   : ${thinking}`,
      `器官数       : ${c.organCount}`,
      `発現進化種   : ${evolved}`,
      `環境         : ${RESOURCE_LABELS[GameState.setup.resourceType]}`,
    ].join('\n'), {
      fontSize: '13px', color: '#ccddcc', fontFamily: 'monospace', lineSpacing: 7
    }).setOrigin(0.5, 0);

    // ログ（最終10件）
    const logY = isCollapse ? 295 : 285;
    this.add.text(width / 2, logY, '最終ログ', {
      fontSize: '12px', color: '#667788', fontFamily: 'monospace'
    }).setOrigin(0.5);
    const logLines = GameState.log.slice(0, 10).map(e => `[${e.turn}] ${e.message}`);
    this.add.text(width / 2, logY + 18, logLines.join('\n'), {
      fontSize: '11px', color: '#889999', fontFamily: 'monospace',
      lineSpacing: 4, align: 'left', wordWrap: { width: width - 60 }
    }).setOrigin(0.5, 0);

    // ボタン群
    // 同じ設計で再投入
    this.add.text(width / 2 - 130, height - 55, '同じ設計で再投入', {
      fontSize: '13px', color: '#aaccaa', fontFamily: 'monospace',
      backgroundColor: '#0d2a1a', padding: { x: 12, y: 8 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        // 設計を保持したまま再コミット
        GameState.setup.locked = false;
        GameState.commitSetup();
        this.scene.start('SphereScene');
      });

    // 設計変更して再投入
    this.add.text(width / 2 + 80, height - 55, '設計を変更する', {
      fontSize: '13px', color: '#aaccff', fontFamily: 'monospace',
      backgroundColor: '#0d1a2a', padding: { x: 12, y: 8 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => this.scene.start('SetupScene'));

    attachMenuBar(this);
  }
}
