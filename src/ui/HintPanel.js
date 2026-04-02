import { GameState } from '../core/GameState.js';
import { SCENARIO_MAP } from '../core/ScenarioData.js';

/**
 * シナリオヒントパネル
 * シナリオ選択中のみ表示。右下に小さく常駐し、クリックで展開。
 */
export class HintPanel {
  constructor(scene) {
    this.scene = scene;
    this.expanded = false;
    this.container = scene.add.container(0, 0).setDepth(98);
    this._build();
    this.update();
  }

  _build() {
    const { width, height } = this.scene.scale;
    this.bx = width - 230;
    this.by = height - 44;

    // 折りたたみタブ
    this.tab = this.scene.add.text(this.bx, this.by, '💡 ヒント', {
      fontSize: '11px', color: '#aacc88', fontFamily: 'monospace',
      backgroundColor: '#0d1f0a', padding: { x: 8, y: 4 }
    }).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => this.toggle());
    this.container.add(this.tab);

    // 展開パネル
    const pw = 220, ph = 140;
    this.panel = this.scene.add.container(this.bx, height - 48 - ph);

    const bg = this.scene.add.rectangle(0, 0, pw, ph, 0x050f02, 0.95)
      .setOrigin(0).setStrokeStyle(1, 0x336622);
    this.panel.add(bg);

    this.titleText = this.scene.add.text(10, 8, '', {
      fontSize: '11px', color: '#88cc66', fontFamily: 'monospace'
    });
    this.panel.add(this.titleText);

    this.hintText = this.scene.add.text(10, 26, '', {
      fontSize: '11px', color: '#aabbaa', fontFamily: 'monospace',
      lineSpacing: 4, wordWrap: { width: pw - 20 }
    });
    this.panel.add(this.hintText);

    this.progressText = this.scene.add.text(10, ph - 16, '', {
      fontSize: '10px', color: '#556644', fontFamily: 'monospace'
    });
    this.panel.add(this.progressText);

    this.panel.setVisible(false);
    this.scene.add.existing(this.panel);
    this.container.add(this.panel);
  }

  hide() {
    this.expanded = false;
    this.panel.setVisible(false);
  }

  toggle() {
    this.expanded = !this.expanded;
    this.panel.setVisible(this.expanded);
    this.update();
  }

  update() {
    if (!GameState.scenario) {
      this.tab.setVisible(false);
      this.panel.setVisible(false);
      return;
    }
    this.tab.setVisible(true);

    const scenario = SCENARIO_MAP[GameState.scenario];
    if (!scenario) return;

    const idx = GameState.hintIndex;
    const hint = scenario.hints[idx];
    if (!hint) return;

    this.titleText.setText(`[${scenario.label}]`);
    this.hintText.setText(hint.text);
    this.progressText.setText(`ヒント ${idx + 1} / ${scenario.hints.length}`);
  }
}
