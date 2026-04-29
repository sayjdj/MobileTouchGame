import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flame/game.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
// import 'package:flame_audio/flame_audio.dart';

void main() {
  runApp(
    GameWidget(
      game: RhythmGame(),
    ),
  );
}

enum GameState { play, pause, gameOver }

class RhythmGame extends FlameGame with TapCallbacks {
  final int laneCount = 4;
  late double laneWidth;

  // Custom Object Pooling for memory reuse
  final List<Tile> tilePool = [];

  double currentSpeed = 500.0;
  double spawnTimer = 0.0;
  double spawnInterval = 0.5;

  int score = 0;

  final Random random = Random();
  late TextComponent scoreText;
  late TextComponent gameOverText;

  GameState state = GameState.play;

  @override
  Color backgroundColor() => const Color(0xFF1E1E1E);

  @override
  Future<void> onLoad() async {
    super.onLoad();
    laneWidth = size.x / laneCount;

    // Pre-allocate up to 40 tiles in memory to prevent GC
    for (int i = 0; i < 40; i++) {
       tilePool.add(Tile()..isLongNote = random.nextDouble() > 0.8);
    }

    scoreText = TextComponent(
      text: 'SCORE: 0',
      position: Vector2(20, 40),
      textRenderer: TextPaint(
        style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
      ),
    );
    add(scoreText);

    gameOverText = TextComponent(
      text: 'GAME OVER\nTap to Restart',
      position: Vector2(size.x / 2, size.y / 2),
      anchor: Anchor.center,
      textRenderer: TextPaint(
        style: const TextStyle(color: Colors.red, fontSize: 48, fontWeight: FontWeight.bold),
      ),
    );

    add(LaneDividers(laneCount: laneCount, laneWidth: laneWidth));
  }

  @override
  void update(double dt) {
    if (state != GameState.play) return;
    super.update(dt);

    spawnTimer += dt;
    if (spawnTimer >= spawnInterval) {
      spawnTimer -= spawnInterval;
      spawnTile();

      currentSpeed += 2.0;
      spawnInterval = max(0.18, spawnInterval - 0.002);
    }
  }

  void spawnTile() {
    int lane = random.nextInt(laneCount);
    double tileHeight = 150.0;

    // Acquire a tile from the custom pool, or create a new one if empty
    Tile tile;
    if (tilePool.isNotEmpty) {
      tile = tilePool.removeLast();
    } else {
      tile = Tile();
    }

    // Randomize whether it's a long note
    tile.isLongNote = random.nextDouble() > 0.8;
    tile.isPressed = false;

    if (tile.isLongNote) {
      tileHeight = 400.0;
    }

    tile.size.setValues(laneWidth, tileHeight);
    tile.position.setValues(lane * laneWidth, -tileHeight);
    tile.speed = currentSpeed;

    add(tile);
  }

  void releaseTile(Tile tile) {
    tilePool.add(tile);
  }

  void addScore(int points) {
    if (state != GameState.play) return;
    score += points;
    scoreText.text = 'SCORE: $score';
    // FlameAudio.play('hit.wav');
  }

  void triggerGameOver() {
    if (state == GameState.gameOver) return;
    state = GameState.gameOver;
    add(gameOverText);
  }

  void restartGame() {
    score = 0;
    currentSpeed = 500.0;
    spawnInterval = 0.5;
    spawnTimer = 0.0;
    scoreText.text = 'SCORE: $score';

    // Remove all existing tiles and return them to pool
    children.whereType<Tile>().toList().forEach((tile) {
      tile.removeFromParent();
      releaseTile(tile);
    });

    gameOverText.removeFromParent();
    state = GameState.play;
  }

  // Handle global taps (for missing and touching empty space)
  @override
  void onTapDown(TapDownEvent event) {
    if (state == GameState.gameOver) {
      restartGame();
      return;
    }

    // If the tap event reached the game level (and wasn't handled by a tile),
    // it means an empty space was touched.
    bool tileTapped = false;
    for (final child in children) {
      if (child is Tile && child.containsLocalPoint(event.localPosition)) {
        tileTapped = true;
        break;
      }
    }

    if (!tileTapped) {
      triggerGameOver();
    }
  }
}

class LaneDividers extends PositionComponent with HasGameReference<RhythmGame> {
  final int laneCount;
  final double laneWidth;
  final Paint linePaint = Paint()
    ..color = Colors.white24
    ..strokeWidth = 2;

  LaneDividers({required this.laneCount, required this.laneWidth});

  @override
  void render(Canvas canvas) {
    for (int i = 1; i < laneCount; i++) {
      double x = i * laneWidth;
      canvas.drawLine(Offset(x, 0), Offset(x, game.size.y), linePaint);
    }
  }
}

class Tile extends PositionComponent with TapCallbacks, HasGameReference<RhythmGame> {
  double speed = 0.0;
  bool isLongNote = false;
  bool isPressed = false;

  final Paint normalPaint = Paint()..color = Colors.cyanAccent;
  final Paint longNotePaint = Paint()..color = Colors.orangeAccent;
  final Paint pressedPaint = Paint()..color = Colors.grey;

  @override
  void update(double dt) {
    if (game.state != GameState.play) return;
    super.update(dt);

    position.y += speed * dt;

    if (position.y > game.size.y) {
      if (!isPressed) {
        game.triggerGameOver();
      }
      removeFromParent();
      game.releaseTile(this);
    }
  }

  @override
  void render(Canvas canvas) {
    Rect rect = Rect.fromLTWH(2, 2, size.x - 4, size.y - 4);
    Paint currentPaint = isPressed ? pressedPaint : (isLongNote ? longNotePaint : normalPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(8)), currentPaint);
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (game.state != GameState.play) return;
    isPressed = true;

    if (!isLongNote) {
      game.addScore(10);
      removeFromParent();
      game.releaseTile(this);
    }
  }

  @override
  void onTapUp(TapUpEvent event) {
    if (game.state != GameState.play || !isLongNote || !isPressed) return;
    isPressed = false;
    game.addScore(20);
    removeFromParent();
    game.releaseTile(this);
  }

  @override
  void onTapCancel(TapCancelEvent event) {
    isPressed = false;
  }
}
