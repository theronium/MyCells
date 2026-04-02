import Phaser from 'phaser';
import { SetupScene }    from './scenes/SetupScene.js';
import { SphereScene }   from './scenes/SphereScene.js';
import { ReleaseScene }  from './scenes/ReleaseScene.js';
import { ApproachScene } from './scenes/ApproachScene.js';
import { SurfaceScene }  from './scenes/SurfaceScene.js';
import { GameOverScene } from './scenes/GameOverScene.js';
import { GameState }     from './core/GameState.js';

// 永続データのロード
GameState.loadDiscovered();
GameState.loadStrainBank();

new Phaser.Game({
  type: Phaser.AUTO,
  width: 800,
  height: 520,
  backgroundColor: '#000000',
  parent: 'game',
  scene: [SetupScene, SphereScene, ReleaseScene, ApproachScene, SurfaceScene, GameOverScene],
});
