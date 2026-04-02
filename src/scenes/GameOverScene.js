import { attachMenuBar } from '../ui/MenuBar.js';
import Phaser from 'phaser';
import { GameState, RESOURCE_LABELS } from '../core/GameState.js';
import { EVOLVED_SPECIES } from '../core/SpeciesData.js';

const SP_MAP   = Object.fromEntries(EVOLVED_SPECIES.map(s => [s.id, s]));
const SP_NAMES = Object.fromEntries(EVOLVED_SPECIES.map(s => [s.id, s.nameJa || s.id]));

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
    const evolved = c.evolvedSpecies.length > 0
      ? c.evolvedSpecies.map(id => SP_NAMES[id] ?? id).join('、')
      : 'なし';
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
    const logLines = GameState.log.slice(0, 6).map(e => `[${e.turn}] ${e.message}`);
    this.add.text(width / 2, logY + 18, logLines.join('\n'), {
      fontSize: '11px', color: '#889999', fontFamily: 'monospace',
      lineSpacing: 4, align: 'left', wordWrap: { width: width - 60 }
    }).setOrigin(0.5, 0);

    // 逆クロノスフィア — バンクへ保存
    const bankableIds = c.evolvedSpecies.filter(id => SP_MAP[id]);
    if (bankableIds.length > 0) {
      const bankY = logY + 18 + 6 * 16 + 10;
      this.add.text(20, bankY, '逆クロノスフィア保存:', {
        fontSize: '11px', color: '#446655', fontFamily: 'monospace'
      });
      bankableIds.slice(0, 5).forEach((id, i) => {
        const sp = SP_MAP[id];
        const alreadyBanked = GameState.strainBank.some(s => s.id === id);
        const bx = 20 + i * 148;
        const bankBtn = this.add.text(bx, bankY + 18,
          alreadyBanked ? `✓ ${sp.nameJa}` : `○ ${sp.nameJa} →バンク`, {
          fontSize: '11px',
          color: alreadyBanked ? '#556655' : '#88ffcc',
          fontFamily: 'monospace',
          backgroundColor: alreadyBanked ? '#081808' : '#0a2a1a',
          padding: { x: 5, y: 3 }
        });
        if (!alreadyBanked) {
          bankBtn.setInteractive({ useHandCursor: true }).on('pointerdown', () => {
            GameState.addToStrainBank({
              id: sp.id, key: sp.id,
              label: sp.nameJa || sp.id,
              desc: sp.desc || '',
              category: sp.category,
            });
            bankBtn.setText(`✓ ${sp.nameJa}`)
              .setColor('#556655').setBackgroundColor('#081808').disableInteractive();
          });
        }
      });
    }

    // ボタン群
    // 同じ設計で再投入
    this.add.text(width / 2 - 170, height - 55, '同じ設計で再投入', {
      fontSize: '13px', color: '#aaccaa', fontFamily: 'monospace',
      backgroundColor: '#0d2a1a', padding: { x: 12, y: 8 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        // 設計を保持したまま再コミット
        GameState.setup.locked = false;
        GameState.commitSetup();
        this.scene.start('SphereScene');
      });

    // 胞子を放出（現在の群状態を維持したまま天体へ）
    if (!isCollapse) {
      this.add.text(width / 2, height - 55, '胞子を放出する →', {
        fontSize: '13px', color: '#ffffff', fontFamily: 'monospace',
        backgroundColor: '#115533', padding: { x: 12, y: 8 }
      }).setOrigin(0.5).setInteractive({ useHandCursor: true })
        .on('pointerdown', () => this.scene.start('ReleaseScene'));
    }

    // 設計変更して再投入
    this.add.text(width / 2 + (isCollapse ? 80 : 170), height - 55, '設計を変更する', {
      fontSize: '13px', color: '#aaccff', fontFamily: 'monospace',
      backgroundColor: '#0d1a2a', padding: { x: 12, y: 8 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => this.scene.start('SetupScene'));

    attachMenuBar(this);
  }
}
