import 'package:pandorax_auto_touch/utils/validators.dart';

class PixelCoordinate {
  const PixelCoordinate(this.x, this.y);

  final int x;
  final int y;

  @override
  bool operator ==(Object other) =>
      other is PixelCoordinate && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);
}

class CoordinateUtils {
  static PixelCoordinate toPixels({
    required double normalizedX,
    required double normalizedY,
    required int width,
    required int height,
  }) {
    Validators.validateNormalizedCoordinate(normalizedX, 'normalizedX');
    Validators.validateNormalizedCoordinate(normalizedY, 'normalizedY');
    if (width <= 0 || height <= 0) {
      throw ArgumentError('Display width and height must be positive.');
    }
    return PixelCoordinate(
      (normalizedX * (width - 1)).round(),
      (normalizedY * (height - 1)).round(),
    );
  }
}
