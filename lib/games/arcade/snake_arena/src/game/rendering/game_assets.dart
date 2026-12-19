import 'sprite_atlas.dart';

/// Lazily-built, app-lifetime rendering assets.
abstract final class GameAssets {
  static Future<SpriteAtlas>? _atlas;
  static Future<SpriteAtlas> atlas() => _atlas ??= SpriteAtlas.create();
}
