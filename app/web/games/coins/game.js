'use strict';

// «Лови монеты»: мини-игра на Phaser, которую слот встраивает через iframe.
// О Flutter она ничего не знает: всё общение — сообщения из DESIGN.md,
// раздел «Мини-игра». Открытая сама по себе, начинается сразу.

const PROTOCOL_VERSION = 1;
const WIDTH = 480;
const HEIGHT = 640;
const BASKET_Y = HEIGHT - 56;
const DEFAULT_DURATION_MS = 30000;

const embedded = window.parent !== window;

function send(type, payload = {}) {
  if (!embedded) return;
  // '*': в sandbox у страницы нет origin, и адрес родителя ей неизвестен.
  // Секретов в сообщениях нет.
  window.parent.postMessage(JSON.stringify({ v: PROTOCOL_VERSION, type, ...payload }), '*');
}

window.addEventListener('error', (e) => send('error', { message: String(e.message).slice(0, 200) }));

class CoinsScene extends Phaser.Scene {
  constructor() {
    super('coins');
    this.running = false;
  }

  create() {
    this.makeTextures();
    this.items = [];
    this.basket = this.add.image(WIDTH / 2, BASKET_Y, 'basket');
    this.timeText = this.add
      .text(WIDTH / 2, 16, '', { fontFamily: 'sans-serif', fontSize: '28px', fontStyle: 'bold', color: '#F5F1E8' })
      .setOrigin(0.5, 0);
    this.keys = this.input.keyboard.createCursorKeys();
    this.input.on('pointermove', (p) => this.moveBasket(p.x));
    this.input.on('pointerdown', (p) => this.moveBasket(p.x));

    window.addEventListener('message', (e) => this.onHostMessage(e));
    send('ready');
    if (!embedded) this.start(DEFAULT_DURATION_MS);
  }

  onHostMessage(event) {
    // Команды — только от страницы, которая нас встроила.
    if (event.source !== window.parent || typeof event.data !== 'string') return;
    let msg;
    try {
      msg = JSON.parse(event.data);
    } catch {
      return;
    }
    if (!msg || msg.v !== PROTOCOL_VERSION) return;
    switch (msg.type) {
      case 'init':
        this.start(Number.isFinite(msg.durationMs) ? msg.durationMs : DEFAULT_DURATION_MS);
        break;
      case 'pause':
        this.scene.pause();
        break;
      case 'resume':
        this.scene.resume();
        break;
    }
  }

  start(durationMs) {
    for (const item of this.items) item.sprite.destroy();
    this.items = [];
    this.durationMs = durationMs;
    this.leftMs = durationMs;
    this.spawnInMs = 0;
    this.score = 0;
    this.running = true;
    this.scene.resume();
    send('score', { score: 0 });
  }

  update(_, delta) {
    if (!this.running) return;
    const dt = delta / 1000;

    if (this.keys.left.isDown) this.moveBasket(this.basket.x - 520 * dt);
    if (this.keys.right.isDown) this.moveBasket(this.basket.x + 520 * dt);

    const progress = 1 - this.leftMs / this.durationMs; // 0 → 1: игра ускоряется
    this.spawnInMs -= delta;
    if (this.spawnInMs <= 0) {
      this.spawn(progress);
      this.spawnInMs = 620 - 330 * progress;
    }

    this.items = this.items.filter((item) => {
      item.sprite.y += item.speed * dt;
      item.sprite.rotation += item.spin * dt;
      const caught =
        Math.abs(item.sprite.y - BASKET_Y) < 26 && Math.abs(item.sprite.x - this.basket.x) < 58;
      if (caught) this.catchItem(item);
      if (caught || item.sprite.y > HEIGHT + 40) {
        item.sprite.destroy();
        return false;
      }
      return true;
    });

    this.leftMs -= delta;
    this.timeText.setText(String(Math.max(0, Math.ceil(this.leftMs / 1000))));
    if (this.leftMs <= 0) {
      this.running = false;
      send('gameOver', { score: this.score });
    }
  }

  spawn(progress) {
    const bomb = Math.random() < 0.18;
    this.items.push({
      bomb,
      speed: 190 + 210 * progress + Math.random() * 70,
      spin: (Math.random() - 0.5) * 4,
      sprite: this.add.image(32 + Math.random() * (WIDTH - 64), -32, bomb ? 'bomb' : 'coin'),
    });
  }

  catchItem(item) {
    this.score = Math.max(0, this.score + (item.bomb ? -3 : 1));
    send('score', { score: this.score });
    this.basket.setTint(item.bomb ? 0xff6666 : 0xfff3b0);
    this.time.delayedCall(120, () => this.basket.clearTint());
    if (item.bomb) this.cameras.main.shake(150, 0.01);
  }

  moveBasket(x) {
    this.basket.x = Phaser.Math.Clamp(x, 56, WIDTH - 56);
  }

  // Картинки рисуются кодом, как символы слота: ни лицензий, ни загрузки.
  makeTextures() {
    const draw = (key, w, h, paint) => {
      const g = this.make.graphics({ x: 0, y: 0 }, false);
      paint(g);
      g.generateTexture(key, w, h);
      g.destroy();
    };
    draw('coin', 48, 48, (g) => {
      g.fillStyle(0x8a6418).fillCircle(24, 24, 23);
      g.fillStyle(0xd4a843).fillCircle(24, 24, 20);
      g.fillStyle(0xf7e08a).fillCircle(24, 24, 14);
      g.fillStyle(0xd4a843).fillRect(21, 15, 6, 18);
    });
    draw('bomb', 48, 48, (g) => {
      g.lineStyle(4, 0xd4a843).lineBetween(30, 14, 38, 4);
      g.fillStyle(0xff7a3c).fillCircle(39, 5, 5);
      g.fillStyle(0x5a5f8a).fillCircle(24, 28, 19);
      g.fillStyle(0x2a2e52).fillCircle(24, 28, 16);
      g.fillStyle(0x8a90c0).fillCircle(17, 21, 4);
    });
    draw('basket', 112, 56, (g) => {
      g.fillStyle(0x8a6418).fillRoundedRect(0, 0, 112, 16, 8);
      g.fillStyle(0xd4a843).fillPoints(
        [{ x: 6, y: 12 }, { x: 106, y: 12 }, { x: 90, y: 56 }, { x: 22, y: 56 }],
        true,
      );
      g.lineStyle(3, 0x8a6418);
      for (let x = 30; x <= 82; x += 13) g.lineBetween(x, 16, 56 + (x - 56) * 0.72, 54);
    });
  }
}

new Phaser.Game({
  type: Phaser.AUTO,
  backgroundColor: '#1B1F3B',
  scale: { mode: Phaser.Scale.FIT, autoCenter: Phaser.Scale.CENTER_BOTH, width: WIDTH, height: HEIGHT },
  audio: { noAudio: true },
  banner: false,
  scene: CoinsScene,
});
