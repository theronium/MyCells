import { GameState } from '../core/GameState.js';
import { EVOLVED_SPECIES } from '../core/SpeciesData.js';

const DEST_LABELS = {
  lagrange:  'ラグランジュポイント',
  trojan:    'トロヤ群',
  planet:    '岩石惑星',
  gas_giant: 'ガス惑星',
};

const SP_NAMES = Object.fromEntries(EVOLVED_SPECIES.map(s => [s.id, s.nameJa || s.id]));

export class LandedBodiesPanel {
  constructor(scene) {
    this.scene = scene;
    this.visible = false;
    this.container = scene.add.container(0, 0).setDepth(102);
    this.container.setVisible(false);
    this._build();
  }

  _build() {
    const { width, height } = this.scene.scale;
    const W = 460, H = 380;
    const x = (width - W) / 2, y = (height - H) / 2;
    this._x = x; this._y = y; this._W = W; this._H = H;

    // 背景
    const bg = this.scene.add.rectangle(x, y, W, H, 0x050a0f, 0.97)
      .setOrigin(0).setStrokeStyle(1, 0x335544);
    this.container.add(bg);

    // タイトル
    const title = this.scene.add.text(x + W / 2, y + 16, '🌍 定着天体一覧', {
      fontSize: '15px', color: '#aaffcc', fontFamily: 'monospace'
    }).setOrigin(0.5);
    this.container.add(title);

    // 閉じるボタン
    const closeBtn = this.scene.add.text(x + W - 16, y + 10, '✕', {
      fontSize: '14px', color: '#667788', fontFamily: 'monospace',
      backgroundColor: '#111122', padding: { x: 6, y: 3 }
    }).setOrigin(1, 0).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => this.hide());
    this.container.add(closeBtn);

    // エントリ表示エリア
    this._entryContainer = this.scene.add.container(0, 0);
    this.container.add(this._entryContainer);
  }

  _refresh() {
    // 既存エントリをクリア
    this._entryContainer.removeAll(true);

    const bodies = GameState.landedBodies;
    const x = this._x, y = this._y;
    const W = this._W;

    if (bodies.length === 0) {
      const t = this.scene.add.text(x + W / 2, y + 80, 'まだ定着天体はありません\n\n胞子を放出して天体に着陸すると\nここに記録が残ります', {
        fontSize: '12px', color: '#445566', fontFamily: 'monospace',
        lineSpacing: 6, align: 'center'
      }).setOrigin(0.5, 0);
      this._entryContainer.add(t);
      return;
    }

    bodies.forEach((body, i) => {
      const iy = y + 46 + i * 76;
      if (iy + 70 > y + this._H - 10) return; // 画面外はスキップ

      const destName = DEST_LABELS[body.destination] || body.destination;
      const evolved = body.evolvedSpecies.length > 0
        ? body.evolvedSpecies.slice(0, 3).map(id => SP_NAMES[id] ?? id).join('、')
        : 'なし';

      const rowBg = this.scene.add.rectangle(x + 12, iy, W - 24, 68, 0x080f18).setOrigin(0);
      this._entryContainer.add(rowBg);

      const info = this.scene.add.text(x + 18, iy + 6, [
        `[${i + 1}] ${destName}`,
        `  第${body.generation}世代  個体数: ${body.population.toLocaleString()}`,
        `  進化種: ${evolved}`,
      ].join('\n'), {
        fontSize: '11px', color: '#aabbcc', fontFamily: 'monospace', lineSpacing: 3
      });
      this._entryContainer.add(info);

      const btn = this.scene.add.text(x + W - 20, iy + 22, 'この天体へ →', {
        fontSize: '11px', color: '#88ffcc', fontFamily: 'monospace',
        backgroundColor: '#0a2a1a', padding: { x: 8, y: 5 }
      }).setOrigin(1, 0).setInteractive({ useHandCursor: true });

      btn.on('pointerover', () => btn.setBackgroundColor('#0d3a22'));
      btn.on('pointerout',  () => btn.setBackgroundColor('#0a2a1a'));
      btn.on('pointerdown', () => {
        GameState.destination = body.destination;
        GameState.phase = 'approach';
        GameState.addLog(`📍 再訪：${destName}`);
        this.hide();
        this.scene.scene.start('ApproachScene');
      });
      this._entryContainer.add(btn);
    });
  }

  show() {
    this.visible = true;
    this._refresh();
    this.container.setVisible(true);
  }

  hide() {
    this.visible = false;
    this.container.setVisible(false);
  }

  toggle() {
    this.visible ? this.hide() : this.show();
  }
}
