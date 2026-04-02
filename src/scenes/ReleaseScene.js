import { attachMenuBar } from '../ui/MenuBar.js';
import Phaser from 'phaser';
import { GameState } from '../core/GameState.js';

const DESTINATIONS = [
  { key: 'lagrange',  label: 'ラグランジュポイント', diff: '易',  color: 0x114422 },
  { key: 'trojan',    label: 'トロヤ群',             diff: '中',  color: 0x113322 },
  { key: 'planet',    label: '岩石惑星',             diff: '中',  color: 0x112244 },
  { key: 'gas_giant', label: 'ガス惑星',             diff: '難',  color: 0x221133 },
];

export class ReleaseScene extends Phaser.Scene {
  constructor() { super('ReleaseScene'); }

  create() {
    const { width, height } = this.scale;
    this.selected = null;

    this.add.rectangle(0, 0, width, height, 0x000208).setOrigin(0);

    this.add.text(width / 2, 28, '② スフィア放出', {
      fontSize: '22px', color: '#ffcc88', fontFamily: 'monospace'
    }).setOrigin(0.5);

    // 現在の群状態サマリ
    const c = GameState.colony;
    const enc = Math.floor(GameState.diversity * 6);
    this.add.text(20, 65, [
      `封入種数（推定）: ${Math.max(1, enc)} 種`,
      `胞子耐久度      : ${(c.sporeDurability * 100).toFixed(1)}%`,
      `移動先を選択してください`,
    ].join('\n'), {
      fontSize: '13px', color: '#ccddaa', fontFamily: 'monospace', lineSpacing: 6
    });

    // 移動先ボタン
    this.destBtns = {};
    DESTINATIONS.forEach((dest, i) => {
      const y = 170 + i * 70;
      const btn = this.add.text(width / 2, y, `${dest.label}  [難易度: ${dest.diff}]`, {
        fontSize: '14px', color: '#ffffff', fontFamily: 'monospace',
        backgroundColor: `#${dest.color.toString(16).padStart(6, '0')}`,
        padding: { x: 20, y: 10 }
      }).setOrigin(0.5).setInteractive({ useHandCursor: true })
        .on('pointerdown', () => {
          this.selected = dest.key;
          this.refreshDestBtns();
          GameState.addLog(`移動先選択：${dest.label}`);
        });
      this.destBtns[dest.key] = btn;
    });

    // 再収容ボタン
    this.add.text(width / 2, height - 110, '↩ スフィアに再収容', {
      fontSize: '13px', color: '#aaaaaa', fontFamily: 'monospace',
      backgroundColor: '#222222', padding: { x: 12, y: 6 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        GameState.addLog('スフィアに再収容：設計を見直す');
        this.scene.start('SphereScene');
      });

    // 放出確定ボタン
    this.confirmBtn = this.add.text(width / 2, height - 60, '胞子を放出 →', {
      fontSize: '15px', color: '#cccccc', fontFamily: 'monospace',
      backgroundColor: '#333322', padding: { x: 20, y: 10 }
    }).setOrigin(0.5).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        if (!this.selected) return;
        GameState.destination = this.selected;
        GameState.phase = 'approach';
        GameState.addLog(`胞子放出：${DESTINATIONS.find(d => d.key === this.selected).label} へ`);
        this.scene.start('ApproachScene');
      });

    attachMenuBar(this);
  }

  refreshDestBtns() {
    DESTINATIONS.forEach(dest => {
      const btn = this.destBtns[dest.key];
      const base = `#${dest.color.toString(16).padStart(6, '0')}`;
      btn.setBackgroundColor(dest.key === this.selected ? '#445522' : base);
    });
    this.confirmBtn.setColor(this.selected ? '#aaffcc' : '#cccccc');
  }
}
