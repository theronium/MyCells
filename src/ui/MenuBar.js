import { CodexPanel }        from './CodexPanel.js';
import { HintPanel }         from './HintPanel.js';
import { HistoryPanel }      from './HistoryPanel.js';
import { LandedBodiesPanel } from './LandedBodiesPanel.js';

/**
 * 全Sceneに共通のメニューバーを追加するユーティリティ。
 * Scene の create() 末尾で `attachMenuBar(this)` を呼ぶだけで使える。
 */
export function attachMenuBar(scene) {
  const { width } = scene.scale;

  // 履歴ボタン
  const historyBtn = scene.add.text(width - 12, 8, '📋 履歴', {
    fontSize: '12px', color: '#88aacc', fontFamily: 'monospace',
    backgroundColor: '#0d1422', padding: { x: 8, y: 4 }
  }).setOrigin(1, 0).setDepth(99).setInteractive({ useHandCursor: true });

  const historyPanel = new HistoryPanel(scene);

  historyBtn.on('pointerover', () => historyBtn.setColor('#aaccff'))
            .on('pointerout',  () => historyBtn.setColor('#88aacc'))
            .on('pointerdown', () => {
              historyPanel.toggle();
              panel.hide();
              landedPanel.hide();
              hint.panel.setVisible(false);
            });

  // 図鑑ボタン
  const codexBtn = scene.add.text(width - 82, 8, '📖 図鑑', {
    fontSize: '12px', color: '#88bbaa', fontFamily: 'monospace',
    backgroundColor: '#0d1f14', padding: { x: 8, y: 4 }
  }).setOrigin(1, 0).setDepth(99).setInteractive({ useHandCursor: true });

  const panel = new CodexPanel(scene);

  codexBtn.on('pointerover', () => codexBtn.setColor('#aaffcc'))
          .on('pointerout',  () => codexBtn.setColor('#88bbaa'))
          .on('pointerdown', () => {
            panel.toggle();
            historyPanel.hide();
            landedPanel.hide();
            hint.panel.setVisible(false);
          });

  // 定着天体ボタン
  const landedBtn = scene.add.text(width - 152, 8, '🌍 天体', {
    fontSize: '12px', color: '#88ccaa', fontFamily: 'monospace',
    backgroundColor: '#0d1f14', padding: { x: 8, y: 4 }
  }).setOrigin(1, 0).setDepth(99).setInteractive({ useHandCursor: true });

  const landedPanel = new LandedBodiesPanel(scene);

  landedBtn.on('pointerover', () => landedBtn.setColor('#aaffcc'))
           .on('pointerout',  () => landedBtn.setColor('#88ccaa'))
           .on('pointerdown', () => {
             landedPanel.toggle();
             historyPanel.hide();
             panel.hide();
             hint.panel.setVisible(false);
           });

  // ヒントパネル
  const hint = new HintPanel(scene);

  // 定期更新（ヒント進行を反映）
  scene.time.addEvent({
    delay: 1000,
    callback: () => { if (hint) hint.update(); },
    loop: true,
  });

  return { codexBtn, panel, hint, historyBtn, historyPanel, landedBtn, landedPanel };
}
