import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../theme/pomo_theme.dart';
import '../pile/tomato_art.dart';

/// The period's tomatoes in rows: happy ones first, then the sad ones.
/// They pop in one after another. Past [maxShown], a "+N" closes the grid.
class TomatoGrid extends StatefulWidget {
  const TomatoGrid({
    super.key,
    required this.happy,
    required this.sad,
    this.size = 34,
    this.maxShown = 36,
  });

  final int happy;
  final int sad;
  final double size;
  final int maxShown;

  @override
  State<TomatoGrid> createState() => _TomatoGridState();
}

class _TomatoGridState extends State<TomatoGrid>
    with SingleTickerProviderStateMixin {
  static final _happy = _record(sad: false);
  static final _sad = _record(sad: true);

  static ui.Picture _record({required bool sad}) {
    final recorder = ui.PictureRecorder();
    TomatoArt.paint(Canvas(recorder), sad: sad);
    return recorder.endRecording();
  }

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _pop.value = 1;
    } else if (_pop.isDismissed) {
      _pop.forward();
    }
  }

  @override
  void didUpdateWidget(TomatoGrid old) {
    super.didUpdateWidget(old);
    if (old.happy != widget.happy || old.sad != widget.sad) {
      final reduceMotion =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (!reduceMotion) _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.happy + widget.sad;
    final shown = math.min(total, widget.maxShown);
    final more = total - shown;
    const gap = 8.0;
    return LayoutBuilder(
      builder: (context, box) {
        final perRow = math.max(
          1,
          ((box.maxWidth + gap) / (widget.size + gap)).floor(),
        );
        final rows = (shown / perRow).ceil();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                height: rows * (widget.size + gap),
                width: double.infinity,
                child: AnimatedBuilder(
                  animation: _pop,
                  builder: (context, _) => CustomPaint(
                    painter: _GridPainter(
                      happy: math.min(widget.happy, shown),
                      shown: shown,
                      perRow: perRow,
                      size: widget.size,
                      gap: gap,
                      pop: _pop.value,
                    ),
                  ),
                ),
              ),
            ),
            if (more > 0)
              Text(
                '+$more quả nữa',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: context.pomo.textSecondary,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.happy,
    required this.shown,
    required this.perRow,
    required this.size,
    required this.gap,
    required this.pop,
  });

  final int happy;
  final int shown;
  final int perRow;
  final double size;
  final double gap;
  final double pop;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    for (var i = 0; i < shown; i++) {
      // Each tomato pops a little after the one before it.
      final start = shown <= 1 ? 0.0 : i / shown * 0.55;
      final t = ((pop - start) / 0.45).clamp(0.0, 1.0);
      if (t == 0) continue;
      final scale = Curves.easeOutBack.transform(t);
      final center = Offset(
        (i % perRow) * (size + gap) + size / 2,
        (i ~/ perRow) * (size + gap) + size / 2 + gap / 2,
      );
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        // The art is 100 units wide plus its leaves.
        ..scale(size / 118 * scale)
        ..translate(0, 6);
      canvas.drawPicture(
        i < happy ? _TomatoGridState._happy : _TomatoGridState._sad,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.pop != pop ||
      old.happy != happy ||
      old.shown != shown ||
      old.perRow != perRow;
}

/// A small tomato beside a count.
class TomatoIcon extends StatelessWidget {
  const TomatoIcon({super.key, this.sad = false, this.size = 22});

  final bool sad;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _IconPainter(
        sad ? _TomatoGridState._sad : _TomatoGridState._happy,
      ),
    ),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.picture);

  final ui.Picture picture;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2 + size.height * 0.05)
      ..scale(size.shortestSide / 118)
      ..drawPicture(picture)
      ..restore();
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.picture != picture;
}
