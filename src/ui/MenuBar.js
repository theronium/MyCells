import { CodexPanel } from './CodexPanel.js';
import { HintPanel }  from './HintPanel.js';

/**
 * 全Sceneに共通のメニューバーを追加するユーティリティ。
 * Scene の create() 末尾で `attachMenuBar(this)` を呼ぶだけで使える。
 */
export function attachMenuBar(scene) {
  const { width } = scene.scale;

  // 図鑑ボタン
  const codexBtn = scene.add.text(width - 12, 8, '📖 図鑑', {
    fontSize: '12px', color: '#88bbaa', fontFamily: 'monospace',
    backgroundColor: '#0d1f14', padding: { x: 8, y: 4 }
  }).setOrigin(1, 0).setDepth(99).setInteractive({ useHandCursor: true });

  const panel = new CodexPanel(scene);

  codexBtn.on('pointerover', () => codexBtn.setColor('#aaffcc'))
          .on('pointerout',  () => codexBtn.setColor('#88bbaa'))
          .on('pointerdown', () => { panel.toggle(); hint.panel.setVisible(false); });

  // ヒントパネル
  const hint = new HintPanel(scene);

  // 定期更新（ヒント進行を反映）
  scene.time.addEvent({
    delay: 1000,
    callback: () => { if (hint) hint.update(); },
    loop: true,
  });

  return { codexBtn, panel, hint };
}
