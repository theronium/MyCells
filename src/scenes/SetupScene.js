import { attachMenuBar } from '../ui/MenuBar.js';
import Phaser from 'phaser';
import { GameState, BASE_STRAINS, PRESETS, RESOURCE_LABELS, RESOURCE_HELP } from '../core/GameState.js';

export class SetupScene extends Phaser.Scene {
  constructor() { super('SetupScene'); }

  create() {
    const { width, height } = this.scale;
    GameState.resetSetup();

    // 投入中の株: { key, label, population }[]
    this.selectedStrains = {};  // key → population

    this.add.rectangle(0, 0, width, height, 0x000a14).setOrigin(0);

    this.add.text(width / 2, 22, 'クロノスフィア投入設計', {
      fontSize: '20px', color: '#88ffcc', fontFamily: 'monospace'
    }).setOrigin(0.5);

    this.createPresets(width);
    this.createStrainPanel();
    this.createEnvironmentPanel(width);
    this.createBankRow(width);
    this.createBottomPanel(width, height);

    this.helpText = this.add.text(20, height - 68, '', {
      fontSize: '11px', color: '#889988', fontFamily: 'monospace',
      wordWrap: { width: width - 40 }
    });

    this.updateConfirmBtn();
    attachMenuBar(this);
  }

  createPresets(width) {
    this.add.text(20, 52, 'プリセット', { fontSize: '12px', color: '#667788', fontFamily: 'monospace' });
    this.presetBtns = {};
    this.activePreset = null;

    PRESETS.forEach((preset, i) => {
      const btn = this.add.text(20 + i * 130, 68, preset.label, {
        fontSize: '12px', color: '#aaccaa', fontFamily: 'monospace',
        backgroundColor: '#0d2a1a', padding: { x: 8, y: 4 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerover', () => this.helpText.setText(`[${preset.label}] ${preset.desc}`))
        .on('pointerout',  () => {
          if (this.activePreset !== preset.label) {
            this.helpText.setText('');
          }
        })
        .on('pointerdown', () => this.applyPreset(preset, btn));
      this.presetBtns[preset.label] = btn;
    });
  }

  createStrainPanel() {
    this.strainHeader = this.add.text(20, 105, '株を選択（複数可・個体数を指定）', {
      fontSize: '12px', color: '#88aacc', fontFamily: 'monospace'
    });

    this.strainRows = {};
    BASE_STRAINS.forEach((strain, i) => {
      const y = 124 + i * 42;
      const row = {};

      // 株名
      row.label = this.add.text(20, y + 4, strain.label, {
        fontSize: '13px', color: '#ccddcc', fontFamily: 'monospace',
        backgroundColor: '#0a1a0a', padding: { x: 8, y: 4 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerover', () => this.helpText.setText(strain.desc))
        .on('pointerout',  () => this.helpText.setText(''));

      // -ボタン
      row.minus = this.add.text(120, y + 4, ' - ', {
        fontSize: '13px', color: '#ff8888', fontFamily: 'monospace',
        backgroundColor: '#1a0a0a', padding: { x: 4, y: 4 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerdown', () => this.adjustStrain(strain, -50));

      // 個体数表示
      row.count = this.add.text(160, y + 4, '   0', {
        fontSize: '13px', color: '#ffffff', fontFamily: 'monospace',
        backgroundColor: '#111111', padding: { x: 8, y: 4 }
      });

      // +ボタン
      row.plus = this.add.text(215, y + 4, ' + ', {
        fontSize: '13px', color: '#88ff88', fontFamily: 'monospace',
        backgroundColor: '#0a1a0a', padding: { x: 4, y: 4 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerdown', () => this.adjustStrain(strain, +50));

      this.strainRows[strain.key] = row;
    });

    // 合計個体数
    this.totalText = this.add.text(20, 420, '合計個体数: 0', {
      fontSize: '12px', color: '#aabbaa', fontFamily: 'monospace'
    });
  }

  createEnvironmentPanel(width) {
    const x = 310;
    this.envHeader = this.add.text(x, 105, '環境設計', { fontSize: '12px', color: '#88aacc', fontFamily: 'monospace' });

    const types = Object.keys(RESOURCE_LABELS);
    this.resourceBtns = {};
    this.selectedResource = null;

    types.forEach((type, i) => {
      const y = 124 + i * 38;
      const btn = this.add.text(x, y, `${RESOURCE_LABELS[type]}`, {
        fontSize: '13px', color: '#cccccc', fontFamily: 'monospace',
        backgroundColor: '#112233', padding: { x: 10, y: 6 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerover', () => this.helpText.setText(RESOURCE_HELP[type]))
        .on('pointerout',  () => this.helpText.setText(''))
        .on('pointerdown', () => {
          this.selectedResource = type;
          this.refreshResourceBtns();
          this.updateConfirmBtn();
        });
      this.resourceBtns[type] = btn;
    });

    // 時間倍率
    this.add.text(x, 320, '時間倍率（スフィア内）', { fontSize: '12px', color: '#88aacc', fontFamily: 'monospace' });
    this.selectedTimeRate = 100;
    this.timeRateBtns = {};
    [1, 10, 100, 1000].forEach((rate, i) => {
      const btn = this.add.text(x + i * 70, 338, `×${rate}`, {
        fontSize: '12px', color: '#ffffff', fontFamily: 'monospace',
        backgroundColor: rate === 100 ? '#225544' : '#112233', padding: { x: 8, y: 4 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerdown', () => {
          this.selectedTimeRate = rate;
          this.refreshTimeRateBtns();
        });
      this.timeRateBtns[rate] = btn;
    });

    // 終了世代
    this.add.text(x, 380, '終了世代（0=無制限）', { fontSize: '12px', color: '#88aacc', fontFamily: 'monospace' });
    this.endGenOptions = [0, 50, 100, 200];
    this.selectedEndGen = 0;
    this.endGenBtns = {};
    this.endGenOptions.forEach((n, i) => {
      const lbl = n === 0 ? '無制限' : `${n}世代`;
      const btn = this.add.text(x + i * 85, 398, lbl, {
        fontSize: '12px', color: '#ffffff', fontFamily: 'monospace',
        backgroundColor: n === 0 ? '#225544' : '#112233', padding: { x: 6, y: 4 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerdown', () => {
          this.selectedEndGen = n;
          this.refreshEndGenBtns();
        });
      this.endGenBtns[n] = btn;
    });
  }

  createBankRow(width) {
    const bank = GameState.strainBank;
    this.bankBtns = {};
    if (bank.length === 0) return;

    this.add.text(20, 430, '逆クロノスフィア:', {
      fontSize: '10px', color: '#446644', fontFamily: 'monospace'
    });
    bank.forEach((strain, i) => {
      const x = 118 + i * 140;
      if (x > width - 80) return;
      const btn = this.add.text(x, 428, `○ ${strain.label}`, {
        fontSize: '11px', color: '#668866', fontFamily: 'monospace',
        backgroundColor: '#081808', padding: { x: 5, y: 3 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerover', () => this.helpText.setText(strain.desc))
        .on('pointerout',  () => this.helpText.setText(''))
        .on('pointerdown', () => this.toggleBankStrain(strain, btn));
      this.bankBtns[strain.key] = btn;
    });
  }

  toggleBankStrain(strain, btn) {
    const cur = this.selectedStrains[strain.key] || 0;
    if (cur > 0) {
      this.selectedStrains[strain.key] = 0;
      btn.setText(`○ ${strain.label}`).setColor('#668866').setBackgroundColor('#081808');
    } else {
      this.selectedStrains[strain.key] = 100;
      btn.setText(`✓ ${strain.label} ×100`).setColor('#88ffcc').setBackgroundColor('#0a2a1a');
    }
    const total = Object.values(this.selectedStrains).reduce((s, v) => s + v, 0);
    this.totalText.setText(`合計個体数: ${total}`);
    this.updateConfirmBtn();
  }

  createBottomPanel(width, height) {
    this.confirmBtn = this.add.text(width / 2, height - 40, '▶ 投入確定', {
      fontSize: '16px', color: '#888888', fontFamily: 'monospace',
      backgroundColor: '#1a1a1a', padding: { x: 24, y: 10 }
    }).setOrigin(0.5);
  }

  adjustStrain(strain, delta) {
    const cur = this.selectedStrains[strain.key] || 0;
    const next = Math.max(0, cur + delta);
    this.selectedStrains[strain.key] = next;
    this.strainRows[strain.key].count.setText(String(next).padStart(4, ' '));
    const total = Object.values(this.selectedStrains).reduce((s, v) => s + v, 0);
    this.totalText.setText(`合計個体数: ${total}`);
    this.updateConfirmBtn();
  }

  applyPreset(preset) {
    // 株をリセット（バンク株も含む）
    BASE_STRAINS.forEach(s => { this.selectedStrains[s.key] = 0; });
    GameState.strainBank.forEach(bs => {
      this.selectedStrains[bs.key] = 0;
      if (this.bankBtns?.[bs.key]) {
        this.bankBtns[bs.key].setText(`○ ${bs.label}`).setColor('#668866').setBackgroundColor('#081808');
      }
    });
    preset.strains.forEach(ps => { this.selectedStrains[ps.key] = ps.population; });
    BASE_STRAINS.forEach(s => {
      this.strainRows[s.key].count.setText(String(this.selectedStrains[s.key] || 0).padStart(4, ' '));
    });
    const total = Object.values(this.selectedStrains).reduce((s, v) => s + v, 0);
    this.totalText.setText(`合計個体数: ${total}`);

    // 環境
    this.selectedResource = preset.resourceType;
    this.refreshResourceBtns();

    // 時間倍率
    this.selectedTimeRate = preset.timeRate;
    this.refreshTimeRateBtns();

    // 終了世代
    this.selectedEndGen = preset.endGeneration;
    this.refreshEndGenBtns();

    // プリセットボタンのハイライト切替
    this.activePreset = preset.label;
    Object.entries(this.presetBtns).forEach(([label, btn]) => {
      btn.setBackgroundColor(label === preset.label ? '#225544' : '#0d2a1a');
      btn.setColor(label === preset.label ? '#ccffdd' : '#aaccaa');
    });

    // 押したボタンを一瞬フラッシュ
    const activeBtn = this.presetBtns[preset.label];
    activeBtn.setBackgroundColor('#55ffaa');
    activeBtn.setColor('#001a0a');
    this.time.delayedCall(120, () => {
      activeBtn.setBackgroundColor('#225544');
      activeBtn.setColor('#ccffdd');
    });

    // 株パネルと環境パネルのヘッダをフラッシュ
    this.strainHeader.setColor('#ccffcc');
    this.envHeader.setColor('#ccffcc');
    this.time.delayedCall(300, () => {
      this.strainHeader.setColor('#88aacc');
      this.envHeader.setColor('#88aacc');
    });

    const strainSummary = preset.strains.map(ps => `${ps.key}×${ps.population}`).join(' ');
    this.helpText.setText(`▶ 「${preset.label}」適用 — ${strainSummary} / ×${preset.timeRate}`);
    this.updateConfirmBtn();
  }

  refreshResourceBtns() {
    Object.entries(this.resourceBtns).forEach(([type, btn]) => {
      btn.setBackgroundColor(type === this.selectedResource ? '#225544' : '#112233');
    });
  }

  refreshTimeRateBtns() {
    Object.entries(this.timeRateBtns).forEach(([rate, btn]) => {
      btn.setBackgroundColor(Number(rate) === this.selectedTimeRate ? '#225544' : '#112233');
    });
  }

  refreshEndGenBtns() {
    Object.entries(this.endGenBtns).forEach(([n, btn]) => {
      btn.setBackgroundColor(Number(n) === this.selectedEndGen ? '#225544' : '#112233');
    });
  }

  updateConfirmBtn() {
    const total = Object.values(this.selectedStrains).reduce((s, v) => s + v, 0);
    const ready = total > 0 && this.selectedResource !== null;
    this.confirmBtn
      .setColor(ready ? '#aaffcc' : '#888888')
      .setBackgroundColor(ready ? '#114422' : '#1a1a1a');
    if (ready && !this.confirmBtn.input?.enabled) {
      this.confirmBtn.setInteractive({ useHandCursor: true })
        .on('pointerdown', () => this.commit());
    }
  }

  commit() {
    const strains = BASE_STRAINS
      .filter(s => (this.selectedStrains[s.key] || 0) > 0)
      .map(s => ({ key: s.key, label: s.label, population: this.selectedStrains[s.key] }));

    // バンク済み株を追加
    GameState.strainBank.forEach(bs => {
      const pop = this.selectedStrains[bs.key] || 0;
      if (pop > 0) strains.push({ key: bs.key, label: bs.label, population: pop });
    });

    GameState.setup.strains = strains;
    GameState.setup.resourceType = this.selectedResource;
    GameState.setup.timeRate = this.selectedTimeRate;
    GameState.setup.endGeneration = this.selectedEndGen;
    GameState.commitSetup();

    this.scene.start('SphereScene');
  }
}
