import { GameState } from './GameState.js';
import { stepGeneration } from './Simulation.js';

/**
 * シミュレーションタイマーを開始する共通ヘルパー。
 * SphereScene / SurfaceScene の両方で使う。
 *
 * @param {Phaser.Scene} scene       - Phaser シーン
 * @param {number}       initialDelay - 初回の世代間隔 (ms)
 * @param {Function}     onTick       - 毎世代呼ばれるコールバック（表示更新など）
 * @returns {Phaser.Time.TimerEvent} タイマー参照（delay の変更に使う）
 */
export function startSimLoop(scene, initialDelay, onTick) {
  const timer = scene.time.addEvent({
    delay: initialDelay,
    callback: () => {
      const result = stepGeneration();
      onTick();
      if (result === 'collapse' || result === 'end') {
        timer.remove();
        GameState.saveHistory(result);
        scene.time.delayedCall(1500, () => scene.scene.start('GameOverScene'));
      }
    },
    loop: true,
  });
  return timer;
}
