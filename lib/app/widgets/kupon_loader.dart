import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Loader animado KupON baseado no spritesheet exportado do ficheiro
/// dotLottie original. A imagem é descodificada uma única vez e partilhada
/// entre todos os loaders para evitar criar uma WebView por instância.
class KuponLoader extends StatefulWidget {
  final double size;

  const KuponLoader({super.key, this.size = 64});

  @override
  State<KuponLoader> createState() => _KuponLoaderState();
}

class _KuponLoaderState extends State<KuponLoader>
    with SingleTickerProviderStateMixin {
  static const int _columns = 10;
  static const int _rows = 9;
  static const int _frameCount = _columns * _rows;
  static const double _frameSize = 160;
  static const Duration _animationDuration = Duration(seconds: 3);

  static Future<ui.Image>? _sharedSpriteSheet;

  late final AnimationController _controller;
  late final Future<ui.Image> _spriteSheet;

  static Future<ui.Image> _loadSpriteSheet() {
    return _sharedSpriteSheet ??= _decodeSpriteSheet();
  }

  static Future<ui.Image> _decodeSpriteSheet() async {
    final data = await rootBundle.load('assets/loader_kupon_spritesheet.png');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final codec = await ui.instantiateImageCodec(bytes);

    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      if (image.width != _columns * _frameSize ||
          image.height != _rows * _frameSize) {
        image.dispose();
        throw StateError('Dimensões inválidas do spritesheet KupON.');
      }
      return image;
    } finally {
      codec.dispose();
    }
  }

  @override
  void initState() {
    super.initState();
    _spriteSheet = _loadSpriteSheet();
    _controller = AnimationController(vsync: this, duration: _animationDuration)
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dimension = widget.size.isFinite && widget.size > 0
        ? widget.size
        : 24.0;

    return SizedBox.square(
      dimension: dimension,
      child: FutureBuilder<ui.Image>(
        future: _spriteSheet,
        builder: (context, snapshot) {
          final image = snapshot.data;
          if (image == null) {
            if (snapshot.hasError) {
              debugPrint(
                'Falha ao carregar spritesheet KupON: ${snapshot.error}',
              );
            }
            return Center(
              child: SizedBox.square(
                dimension: dimension * 0.72,
                child: CircularProgressIndicator(
                  strokeWidth: dimension >= 32 ? 2.2 : 1.5,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            );
          }

          return RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final frame = (_controller.value * _frameCount).floor().clamp(
                  0,
                  _frameCount - 1,
                );
                return CustomPaint(
                  size: Size.square(dimension),
                  painter: _KuponSpriteSheetPainter(image: image, frame: frame),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _KuponSpriteSheetPainter extends CustomPainter {
  const _KuponSpriteSheetPainter({required this.image, required this.frame});

  final ui.Image image;
  final int frame;

  @override
  void paint(Canvas canvas, Size size) {
    final column = frame % 10;
    final row = frame ~/ 10;
    final source = Rect.fromLTWH(column * 160.0, row * 160.0, 160, 160);

    canvas.drawImageRect(
      image,
      source,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _KuponSpriteSheetPainter oldDelegate) {
    return oldDelegate.image != image || oldDelegate.frame != frame;
  }
}
