import 'package:flutter/widgets.dart';

/// Clock digits that roll to a new value when it jumps (another task, a
/// break ending), and change in place for the every-second countdown.
///
/// Each changed character slides a little and cross-fades, one after the
/// other from the left. Plain text the rest of the time.
class RollingClock extends StatefulWidget {
  const RollingClock({
    super.key,
    required this.text,
    required this.style,
    this.roll = true,
  });

  final String text;
  final TextStyle style;

  /// Animate the next change of [text] (false for countdown ticks).
  final bool roll;

  @override
  State<RollingClock> createState() => _RollingClockState();
}

class _RollingClockState extends State<RollingClock>
    with SingleTickerProviderStateMixin {
  static const _stagger = 0.07;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  )..addStatusListener(_onStatus);

  String _from = '';

  /// The new value is larger: new characters come up from below.
  bool _up = true;

  void _onStatus(AnimationStatus status) {
    if (status.isCompleted && mounted) setState(() {});
  }

  @override
  void didUpdateWidget(RollingClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    final from = _controller.isAnimating ? _from : oldWidget.text;
    if (widget.text == oldWidget.text) return;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.roll && !reduceMotion && from.length == widget.text.length) {
      _from = from;
      _up = widget.text.compareTo(from) > 0;
      _controller.forward(from: 0);
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    if (!_controller.isAnimating) {
      return Text(text, style: widget.style, maxLines: 1, softWrap: false);
    }
    final travel = (widget.style.fontSize ?? 14) * 0.32 * (_up ? 1 : -1);
    final changed = [
      for (var i = 0; i < text.length; i++)
        if (i < _from.length && _from[i] != text[i]) i,
    ];
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < text.length; i++)
                if (!changed.contains(i))
                  Text(text[i], style: widget.style)
                else
                  _swap(i, changed.indexOf(i), travel),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swap(int i, int order, double travel) {
    final start = order * _stagger;
    final t = Curves.easeOutCubic.transform(
      ((_controller.value - start) / (1 - start)).clamp(0.0, 1.0),
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        Transform.translate(
          offset: Offset(0, -travel * t),
          child: Opacity(
            opacity: 1 - t,
            child: Text(_from[i], style: widget.style),
          ),
        ),
        Transform.translate(
          offset: Offset(0, travel * (1 - t)),
          child: Opacity(
            opacity: t,
            child: Text(widget.text[i], style: widget.style),
          ),
        ),
      ],
    );
  }
}
