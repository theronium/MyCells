import { EVOLVED_SPECIES } from '../core/SpeciesData.js';
import { COLONY_TRAITS, TRAIT_CATEGORY_LABELS } from '../core/ColonyTraits.js';
import { GameState } from '../core/GameState.js';

const CATEGORY_LABELS = {
  adapt:     '適合',
  terraform: '改変',
  resource:  '採取',
  disperse:  '拡散',
  defense:   '防護',
  comm:      '通信',
  intel:     '知性',
};

const CATEGORY_COLORS = {
  adapt:     '#336644',
  terraform: '#334466',
  resource:  '#443322',
  disperse:  '#225544',
  defense:   '#442233',
  comm:      '#334455',
  intel:     '#443355',
};

const EFFECT_LABELS = {
  energyBonus:     'エネルギー',
  sporeDurability: '胞子耐久度',
  networkDensity:  '菌糸密度',
  organCount:      '器官数',
};

const ENV_LABELS = {
  planet:        '岩石惑星',
  gas_giant:     'ガス惑星',
  vacuum:        '真空',
  high_temp:     '高温',
  low_temp:      '低温',
  low_gravity:   '低重力',
  lagrange:      'L点',
  high_pressure: '高圧',
  flare:         'フレア経験',
  famine:        '飢餓経験',
  any:           '制限なし',
};

const STRAIN_LABELS = {
  spore:      '胞子株',
  photo:      '光合成株',
  motor:      '運動株',
  armor:      '耐久株',
  symbiont:   '共生株',
  metabolism: '代謝株',
  neural:     '神経株',
};

export class CodexPanel {
  constructor(scene) {
    this.scene = scene;
    this.visible = false;
    this.currentCategory = 'adapt';
    this.selectedSpecies = null;
    this.container = scene.add.container(0, 0).setDepth(100);
    this.detailContainer = scene.add.container(0, 0).setDepth(101);
    this.container.setVisible(false);
    this.detailContainer.setVisible(false);
    this._build();
  }

  _build() {
    const { width, height } = this.scene.scale;
    const W = 720, H = 460;
    const x = (width - W) / 2, y = (height - H) / 2;

    // 背景
    const bg = this.scene.add.rectangle(x, y, W, H, 0x050f0a, 0.97)
      .setOrigin(0).setStrokeStyle(1, 0x336644);
    this.container.add(bg);

    // タイトル
    const title = this.scene.add.text(x + W / 2, y + 16, '図鑑 — 進化種コーデックス', {
      fontSize: '16px', color: '#88ffcc', fontFamily: 'monospace'
    }).setOrigin(0.5);
    this.container.add(title);

    // 閉じるボタン
    const closeBtn = this.scene.add.text(x + W - 16, y + 10, '✕', {
      fontSize: '14px', color: '#667766', fontFamily: 'monospace',
      backgroundColor: '#112211', padding: { x: 6, y: 3 }
    }).setOrigin(1, 0).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => this.hide());
    this.container.add(closeBtn);

    // 発見数サマリ
    this.summaryText = this.scene.add.text(x + 16, y + 36, '', {
      fontSize: '11px', color: '#557755', fontFamily: 'monospace'
    });
    this.container.add(this.summaryText);

    // モード切替（右上に配置 — カテゴリタブと重ならないよう y+36 右側）
    this.mode = 'species'; // 'species' | 'traits'
    this.listOffset = 0;
    const modeSpecies = this.scene.add.text(x + W - 170, y + 36, '進化種', {
      fontSize: '11px', color: '#aaffcc', fontFamily: 'monospace',
      backgroundColor: '#115533', padding: { x: 8, y: 4 }
    }).setInteractive({ useHandCursor: true }).on('pointerdown', () => {
      this.mode = 'species';
      modeSpecies.setBackgroundColor('#115533').setColor('#aaffcc');
      modeTraits.setBackgroundColor('#111a11').setColor('#aaccff');
      this.currentCategory = 'adapt';
      this.listOffset = 0;
      this._setTabsVisible(true);
      this._refreshTabs();
      this._refreshList();
      this.detailContainer.setVisible(false);
    });
    this.container.add(modeSpecies);

    const modeTraits = this.scene.add.text(x + W - 80, y + 36, '群特性', {
      fontSize: '11px', color: '#aaccff', fontFamily: 'monospace',
      backgroundColor: '#111a11', padding: { x: 8, y: 4 }
    }).setInteractive({ useHandCursor: true }).on('pointerdown', () => {
      this.mode = 'traits';
      modeTraits.setBackgroundColor('#112244').setColor('#aaccff');
      modeSpecies.setBackgroundColor('#111a11').setColor('#aaccaa');
      this.listOffset = 0;
      this._setTabsVisible(false);
      this._refreshList();
      this.detailContainer.setVisible(false);
    });
    this.container.add(modeTraits);

    // カテゴリタブ（進化種モード、y+56）
    this.tabBtns = {};
    const cats = Object.keys(CATEGORY_LABELS);
    cats.forEach((cat, i) => {
      const tx = x + 16 + i * 98;
      const btn = this.scene.add.text(tx, y + 56, CATEGORY_LABELS[cat], {
        fontSize: '12px', color: '#aaccaa', fontFamily: 'monospace',
        backgroundColor: cat === this.currentCategory
          ? CATEGORY_COLORS[cat] : '#111a11',
        padding: { x: 10, y: 5 }
      }).setInteractive({ useHandCursor: true })
        .on('pointerdown', () => {
          this.currentCategory = cat;
          this.selectedSpecies = null;
          this.listOffset = 0;
          this._refreshList();
          this._refreshTabs();
          this.detailContainer.setVisible(false);
        });
      this.tabBtns[cat] = btn;
      this.container.add(btn);
    });

    // リストエリア（背景）
    const listBg = this.scene.add.rectangle(x + 16, y + 82, 330, H - 106, 0x020a04, 0.8).setOrigin(0);
    this.container.add(listBg);

    // リストアイテム（最大8行）
    this.listItems = [];
    for (let i = 0; i < 8; i++) {
      const item = this.scene.add.text(x + 24, y + 92 + i * 42, '', {
        fontSize: '12px', color: '#ccddcc', fontFamily: 'monospace',
        backgroundColor: '#0a140a', padding: { x: 8, y: 6 },
        wordWrap: { width: 310 }
      }).setInteractive({ useHandCursor: true });
      item._spId = null;
      this.listItems.push(item);
      this.container.add(item);
    }

    // 詳細エリア（右側・別コンテナ）
    const dx = x + 362, dy = y + 82;
    const detailBg = this.scene.add.rectangle(dx, dy, 342, H - 106, 0x020a06, 0.9).setOrigin(0);
    this.detailContainer.add(detailBg);

    this.detailTitle = this.scene.add.text(dx + 12, dy + 12, '', {
      fontSize: '14px', color: '#aaffcc', fontFamily: 'monospace'
    });
    this.detailBody = this.scene.add.text(dx + 12, dy + 38, '', {
      fontSize: '11px', color: '#889988', fontFamily: 'monospace',
      lineSpacing: 5, wordWrap: { width: 318 }
    });
    this.detailContainer.add(this.detailTitle);
    this.detailContainer.add(this.detailBody);

    // スクロールボタン（群特性モード用）
    this._prevBtn = this.scene.add.text(x + 24, y + 440, '▲ 前', {
      fontSize: '10px', color: '#446644', fontFamily: 'monospace',
      backgroundColor: '#0a1a0a', padding: { x: 6, y: 3 }
    }).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        this.listOffset = Math.max(0, this.listOffset - 8);
        this._refreshList();
      }).setVisible(false);
    this.container.add(this._prevBtn);

    this._nextBtn = this.scene.add.text(x + 90, y + 440, '▼ 次', {
      fontSize: '10px', color: '#446644', fontFamily: 'monospace',
      backgroundColor: '#0a1a0a', padding: { x: 6, y: 3 }
    }).setInteractive({ useHandCursor: true })
      .on('pointerdown', () => {
        this.listOffset += 8;
        this._refreshList();
      }).setVisible(false);
    this.container.add(this._nextBtn);

    // オーバーレイのx座標保存
    this._x = x; this._y = y; this._W = W; this._H = H;
  }

  _setTabsVisible(visible) {
    Object.values(this.tabBtns).forEach(btn => btn.setVisible(visible));
    if (this._prevBtn) this._prevBtn.setVisible(!visible && this.listOffset > 0);
    if (this._nextBtn) this._nextBtn.setVisible(!visible && this.listOffset + 8 < COLONY_TRAITS.length);
  }

  _refreshTabs() {
    Object.entries(this.tabBtns).forEach(([cat, btn]) => {
      btn.setBackgroundColor(cat === this.currentCategory
        ? CATEGORY_COLORS[cat] : '#111a11');
    });
  }

  _refreshList() {
    if (this.mode === 'traits') {
      this._refreshTraitList();
      return;
    }
    const cat = this.currentCategory;
    const species = EVOLVED_SPECIES.filter(s => s.category === cat);
    const discovered = GameState.discovered || {};
    const total = EVOLVED_SPECIES.length;
    const found = Object.keys(discovered).length;
    this.summaryText.setText(`発見済み: ${found} / ${total} 種`);

    this.listItems.forEach((item, i) => {
      const sp = species[i];
      if (!sp) {
        item.setText('').removeInteractive();
        item._spId = null;
        return;
      }
      const disc = discovered[sp.id];
      const isKnown = !!disc;
      const label = isKnown
        ? `${sp.nameJa || sp.id}\n第${disc.generation}世代 発現`
        : `??? （${CATEGORY_LABELS[cat]}系）\n——';未発見`;
      item.setText(isKnown
        ? `${sp.nameJa || sp.id}  [${sp.id}]\n第${disc.generation}世代・${disc.year}年 に発現`
        : `???  [${CATEGORY_LABELS[cat]}系]\n未発見`
      );
      item.setColor(isKnown ? '#ccffcc' : '#445544');
      item.setBackgroundColor(
        this.selectedSpecies === sp.id ? '#1a3a1a' :
        isKnown ? '#0a1a0a' : '#070f07'
      );
      item._spId = sp.id;
      item._known = isKnown;
      item.setInteractive({ useHandCursor: true });
      item.off('pointerdown').on('pointerdown', () => {
        this.selectedSpecies = sp.id;
        this._refreshList();
        this._showDetail(sp, disc);
      });
    });
  }

  _refreshTraitList() {
    const active = new Set(GameState.activeTraits);
    const total = COLONY_TRAITS.length;
    const activeCount = COLONY_TRAITS.filter(t => active.has(t.id)).length;
    const offset = this.listOffset || 0;
    this.summaryText.setText(`発動中: ${activeCount} / ${total} 特性  [${offset + 1}〜${Math.min(offset + 8, total)}]`);

    this.listItems.forEach((item, i) => {
      const trait = COLONY_TRAITS[i + offset];
      if (!trait) { item.setText('').removeInteractive(); item._spId = null; return; }

      const isActive = active.has(trait.id);
      const catLabel = TRAIT_CATEGORY_LABELS[trait.category] || trait.category;
      item.setText(
        isActive
          ? `▶ ${trait.nameJa}  [${catLabel}]\n  ✦ 発動中`
          : `○ ${trait.nameJa}  [${catLabel}]\n  条件: ${trait.hint}`
      );
      item.setColor(isActive ? '#ccffcc' : '#445555');
      item.setBackgroundColor(
        this.selectedSpecies === trait.id ? (isActive ? '#1a4a2a' : '#1a2a3a') :
        isActive ? '#0a2a14' : '#050d0d'
      );
      item._spId = trait.id;
      item.setInteractive({ useHandCursor: true });
      item.off('pointerdown').on('pointerdown', () => {
        this.selectedSpecies = trait.id;
        this._refreshTraitList();
        this._showTraitDetail(trait, isActive);
      });
    });

    // スクロールボタン表示更新
    if (this._prevBtn) this._prevBtn.setVisible(offset > 0);
    if (this._nextBtn) this._nextBtn.setVisible(offset + 8 < total);
  }

  _showTraitDetail(trait, isActive) {
    this.detailContainer.setVisible(true);
    this.detailTitle.setText(`${trait.nameJa}  ${isActive ? '▶発動中' : '未発動'}`);
    const lines = [
      trait.desc, '',
      '◆ 発動条件',
      `  ${trait.hint}`, '',
      '◆ 効果（毎世代）',
    ];
    Object.entries(trait.effect).forEach(([k, v]) => {
      lines.push(`  ${EFFECT_LABELS[k] || k} +${typeof v === 'number' && v < 1 ? (v * 100).toFixed(2) + '%' : v}`);
    });
    this.detailBody.setText(lines.join('\n'));
  }

  _showDetail(sp, disc) {
    const isKnown = !!disc;
    this.detailContainer.setVisible(true);

    if (!isKnown) {
      this.detailTitle.setText('???');
      this.detailBody.setText('未発見の進化種。\n条件を満たすと発現する。');
      return;
    }

    this.detailTitle.setText(sp.nameJa || sp.id);

    const lines = [];

    // 発現記録
    lines.push(`◆ 発現記録`);
    lines.push(`  第${disc.generation}世代（${disc.year}年）`);
    if (disc.environment && Object.keys(disc.environment).length > 0) {
      const envNames = Object.keys(disc.environment)
        .filter(k => disc.environment[k])
        .map(k => ENV_LABELS[k] || k);
      lines.push(`  環境：${envNames.join('、') || '—'}`);
    }
    lines.push('');

    // 発現条件
    lines.push(`◆ 発現条件（解析済み）`);
    const t = sp.trigger;
    if (t.strains)       lines.push(`  必要株：${t.strains.map(k => STRAIN_LABELS[k] || k).join('＋')}`);
    if (t.balancedAll)   lines.push(`  配合：全株均衡（10〜50%）`);
    if (t.environment && t.environment !== 'any')
                         lines.push(`  環境：${ENV_LABELS[t.environment] || t.environment}`);
    if (t.events)        lines.push(`  経験：${t.events.map(e => ENV_LABELS[e] || e).join('＋')}`);
    if (t.minOrgans)     lines.push(`  器官数 ${t.minOrgans} 以上`);
    if (t.minGen)        lines.push(`  世代数 ${t.minGen} 以上`);
    if (t.minPop)        lines.push(`  個体数 ${t.minPop.toLocaleString()} 以上`);
    if (t.thinkingLevel) lines.push(`  思考レベル ${'反射/神経/思考/創発'.split('/')[t.thinkingLevel]} 以上`);
    lines.push(`  基本発現率：${(sp.baseRate * 100).toFixed(0)}%`);
    lines.push('');

    // 効果
    lines.push(`◆ 効果`);
    if (sp.onEvolve && Object.keys(sp.onEvolve).length > 0) {
      lines.push('  発現時：');
      Object.entries(sp.onEvolve).forEach(([k, v]) => {
        lines.push(`    ${EFFECT_LABELS[k] || k} +${typeof v === 'number' && v < 1 ? (v * 100).toFixed(0) + '%' : v}`);
      });
    }
    if (sp.effect && Object.keys(sp.effect).length > 0) {
      lines.push('  毎世代：');
      Object.entries(sp.effect).forEach(([k, v]) => {
        if (v) lines.push(`    ${EFFECT_LABELS[k] || k} +${typeof v === 'number' && v < 1 ? (v * 100).toFixed(2) + '%' : v}`);
      });
    }

    this.detailBody.setText(lines.join('\n'));
  }

  show() {
    this.visible = true;
    this.container.setVisible(true);
    this.selectedSpecies = null;
    this.listOffset = 0;
    // 種モードで開く
    if (this.mode === 'traits') {
      this._setTabsVisible(false);
    } else {
      this._setTabsVisible(true);
      this._refreshTabs();
    }
    this._refreshList();
    this.detailContainer.setVisible(false);
  }

  hide() {
    this.visible = false;
    this.container.setVisible(false);
    this.detailContainer.setVisible(false);
  }

  toggle() {
    this.visible ? this.hide() : this.show();
  }
}
