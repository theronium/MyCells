import { GameState, RESOURCE_LABELS } from '../core/GameState.js';
import { EVOLVED_SPECIES } from '../core/SpeciesData.js';

// 進化種ID → 日本語名ルックアップ
const SPECIES_NAME = Object.fromEntries(EVOLVED_SPECIES.map(s => [s.id, s.nameJa || s.id]));

const RESULT_ICON  = { collapse: '💀', end: '✓', abandoned: '↩' };
const RESULT_LABEL = { collapse: '群崩壊', end: '終了', abandoned: '中断' };
const RESULT_COLOR = { collapse: '#ff8888', end: '#88ffcc', abandoned: '#aaaaaa' };

export class HistoryPanel {
  constructor(scene) {
    this.scene = scene;
    this.visible = false;
    this.selectedIdx = null;
    this.container = scene.add.container(0, 0).setDepth(102);
    this.container.setVisible(false);
    this._build();
  }

  _build() {
    const { width, height } = this.scene.scale;
    const W = 680, H = 440;
    const x = (width - W) / 2, y = (height - H) / 2;
    this._x = x; this._y = y; this._W = W; this._H = H;

    // 背景
    const bg = this.scene.add.rectangle(x, y, W, H, 0x05050f, 0.97)
      .setOrigin(0).setStrokeStyle(1, 0x334466);
    this.container.add(bg);

    // タイトル
    const title = this.scene.add.text(x + W / 2, y + 16, '投入履歴', {
      fontSize: '16px', color: '#88ccff', fontFamily: 'monospace'
    }).setOrigin(0.5);
    this.container.add(title);

    // 閉じるボタン
    const closeBtn = this.scene.add.text(x + W - 16, y + 10, '✕', {
      fontSize: '14px', color: '#667788', fontFamily: 'monospace',
      backgroundColor: '#111122', padding: { x: 6, y: 3 }
    }).setOrigin(1, 0).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => this.hide());
    this.container.add(closeBtn);

    // 左リスト（履歴一覧）
    const listBg = this.scene.add.rectangle(x + 16, y + 42, 296, H - 58, 0x020408, 0.8).setOrigin(0);
    this.container.add(listBg);

    this.listItems = [];
    for (let i = 0; i < 10; i++) {
      const item = this.scene.add.text(x + 24, y + 52 + i * 37, '', {
        fontSize: '11px', color: '#aabbcc', fontFamily: 'monospace',
        backgroundColor: '#080d14', padding: { x: 8, y: 4 },
        wordWrap: { width: 272 }
      }).setInteractive({ useHandCursor: true });
      item._idx = null;
      this.listItems.push(item);
      this.container.add(item);
    }

    // 右ディテール
    const dx = x + 328, dy = y + 42;
    const detailBg = this.scene.add.rectangle(dx, dy, 336, H - 58, 0x020408, 0.8).setOrigin(0);
    this.container.add(detailBg);

    this.detailTitle = this.scene.add.text(dx + 12, dy + 10, '← エントリを選択', {
      fontSize: '13px', color: '#6688aa', fontFamily: 'monospace'
    });
    this.detailBody = this.scene.add.text(dx + 12, dy + 34, '', {
      fontSize: '10px', color: '#8899aa', fontFamily: 'monospace',
      lineSpacing: 4, wordWrap: { width: 312 }
    });
    this.container.add(this.detailTitle);
    this.container.add(this.detailBody);
  }

  _refresh() {
    const history = GameState.history;

    this.listItems.forEach((item, i) => {
      const entry = history[i];
      if (!entry) {
        item.setText('').removeInteractive();
        item._idx = null;
        return;
      }
      const icon  = RESULT_ICON[entry.result]  || '?';
      const label = RESULT_LABEL[entry.result] || entry.result;
      const evolved = entry.evolvedSpecies?.length || 0;
      const reasonLine = entry.collapseReason ? `  ⚠ ${entry.collapseReason}` : '';
      const envLabel = RESOURCE_LABELS[entry.setup?.resourceType] || '?';
      item.setText(
        `${icon} 第${entry.finalGeneration}世代  ${label}${reasonLine}\n` +
        `進化種 ${evolved}件  ${envLabel}環境  ×${entry.setup?.timeRate ?? '?'}`
      );
      item.setColor(RESULT_COLOR[entry.result] || '#aaaaaa');
      item.setBackgroundColor(this.selectedIdx === i ? '#1a2a3a' : '#080d14');
      item._idx = i;
      item.off('pointerdown').on('pointerdown', () => {
        this.selectedIdx = i;
        this._refresh();
        this._showDetail(entry);
      });
    });
  }

  _showDetail(entry) {
    const label = RESULT_LABEL[entry.result] || entry.result;
    this.detailTitle.setText(`${label}  第${entry.finalGeneration}世代`);
    this.detailTitle.setColor(RESULT_COLOR[entry.result] || '#aaaaaa');

    const lines = [];
    lines.push(`経過年数: ${(entry.finalYear || 0).toLocaleString()} 年`);
    if (entry.finalEnergy !== undefined) {
      lines.push(`最終エネルギー: ${Number(entry.finalEnergy).toFixed(1)}`);
    }
    if (entry.collapseReason) {
      lines.push(`崩壊原因: ${entry.collapseReason}`);
    }
    lines.push('');

    const s = entry.setup;
    if (s) {
      lines.push('◆ 投入設計');
      lines.push(`  環境: ${RESOURCE_LABELS[s.resourceType] || '?'}  倍率: ×${s.timeRate}`);
      if (s.strains?.length > 0) {
        lines.push(`  株: ${s.strains.map(st => `${st.label}×${st.population}`).join(' ')}`);
      }
      lines.push('');
    }

    if (entry.evolvedSpecies?.length > 0) {
      lines.push(`◆ 発現（${entry.evolvedSpecies.length}件）`);
      entry.evolvedSpecies.forEach(sp => {
        // 進化種IDは日本語名に変換、器官名等はそのまま
        const name = SPECIES_NAME[sp] ?? sp;
        lines.push(`  ${name}`);
      });
      lines.push('');
    } else {
      lines.push('◆ 発現なし');
      lines.push('');
    }

    if (entry.log?.length > 0) {
      lines.push('◆ ログ（末尾）');
      entry.log.slice(0, 10).forEach(e => {
        lines.push(`  [${e.turn}] ${e.message}`);
      });
    }

    this.detailBody.setText(lines.join('\n'));
  }

  show() {
    this.visible = true;
    this.container.setVisible(true);
    this.selectedIdx = null;
    this._refresh();
    this.detailTitle.setText('← エントリを選択').setColor('#6688aa');
    this.detailBody.setText('');
  }

  hide() {
    this.visible = false;
    this.container.setVisible(false);
  }

  toggle() {
    this.visible ? this.hide() : this.show();
  }
}
