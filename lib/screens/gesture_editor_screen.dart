import 'package:flutter/material.dart';
import 'package:pandorax_auto_touch/models/saved_gesture.dart';

class GestureEditorScreen extends StatefulWidget {
  const GestureEditorScreen({
    super.key,
    required this.profileId,
    this.existing,
  });

  final int profileId;
  final SavedGesture? existing;

  @override
  State<GestureEditorScreen> createState() => _GestureEditorScreenState();
}

class _GestureEditorScreenState extends State<GestureEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(
    text: widget.existing?.name ?? 'Saved gesture',
  );
  late final _durationController = TextEditingController(
    text: '${widget.existing?.durationMs ?? 400}',
  );
  late List<GesturePoint> _points = List.of(
    widget.existing?.effectivePathPoints ?? const [],
  );

  @override
  void dispose() {
    _nameController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  GesturePoint _normalize(Offset position, Size size) => GesturePoint(
    x: (position.dx / size.width).clamp(0.0, 1.0),
    y: (position.dy / size.height).clamp(0.0, 1.0),
  );

  void _addPoint(Offset position, Size size) {
    final point = _normalize(position, size);
    if (_points.isNotEmpty) {
      final previous = _points.last;
      final dx = point.x - previous.x;
      final dy = point.y - previous.y;
      if (dx * dx + dy * dy < 0.00004) return;
    }
    setState(() {
      if (_points.length >= 100) {
        _points = [
          for (var index = 0; index < _points.length; index += 2)
            _points[index],
          point,
        ];
      } else {
        _points.add(point);
      }
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_points.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Draw a gesture path before saving.')),
      );
      return;
    }
    final first = _points.first;
    final last = _points.last;
    Navigator.pop(
      context,
      SavedGesture(
        id: widget.existing?.id,
        profileId: widget.profileId,
        name: _nameController.text.trim(),
        startX: first.x,
        startY: first.y,
        endX: last.x,
        endY: last.y,
        durationMs: int.parse(_durationController.text.trim()),
        pathPoints: List.unmodifiable(_points),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Draw gesture' : 'Edit gesture'),
        actions: [
          IconButton(
            tooltip: 'Clear path',
            onPressed: () => setState(_points.clear),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: Text(
                  'Draw the swipe path on the screen preview, then name it and set its duration.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 0.48,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final size = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (details) {
                            setState(() {
                              _points = [
                                _normalize(details.localPosition, size),
                              ];
                            });
                          },
                          onPanUpdate: (details) =>
                              _addPoint(details.localPosition, size),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xFF111410),
                              border: Border.all(
                                color: const Color(0xFF59614F),
                                width: 2,
                              ),
                              borderRadius: BorderRadius.circular(26),
                            ),
                            child: CustomPaint(
                              painter: _GestureCanvasPainter(_points),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: TextFormField(
                  controller: _nameController,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Gesture name',
                    counterText: '',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Enter a gesture name.';
                    }
                    if (value.trim().length > 80) {
                      return 'Use 80 characters or fewer.';
                    }
                    return null;
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: TextFormField(
                  controller: _durationController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Gesture duration (ms)',
                  ),
                  validator: (value) {
                    final duration = int.tryParse(value ?? '');
                    if (duration == null || duration < 1 || duration > 10000) {
                      return 'Enter a duration from 1 to 10000 ms.';
                    }
                    return null;
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save),
                    label: const Text('Save gesture'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GestureCanvasPainter extends CustomPainter {
  const _GestureCanvasPainter(this.points);

  final List<GesturePoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final path = Path()
      ..moveTo(points.first.x * size.width, points.first.y * size.height);
    for (final point in points.skip(1)) {
      path.lineTo(point.x * size.width, point.y * size.height);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFB8F34A)
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    for (final point in [points.first, points.last]) {
      canvas.drawCircle(
        Offset(point.x * size.width, point.y * size.height),
        8,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GestureCanvasPainter oldDelegate) =>
      oldDelegate.points != points;
}
