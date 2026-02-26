import 'dart:math';
import 'package:flutter/material.dart';

class EqualizerWidget extends StatefulWidget {
  final bool isPlaying;
  final Color color;
  final double barWidth;
  final double height;
  final int barCount;

  const EqualizerWidget({
    super.key,
    required this.isPlaying,
    this.color = const Color(0xFF79F6FC),
    this.barWidth = 4,
    this.height = 28,
    this.barCount = 5,
  });

  @override
  State<EqualizerWidget> createState() => _EqualizerWidgetState();
}

class _EqualizerWidgetState extends State<EqualizerWidget>
    with TickerProviderStateMixin {
  late List<AnimationController> _controllers;
  late List<Animation<double>> _animations;
  final Random _random = Random();

  // Each bar gets a different speed and min/max height for organic feel
  final List<double> _speeds = [900, 700, 1100, 800, 950];
  final List<double> _minHeights = [0.15, 0.25, 0.10, 0.20, 0.15];
  final List<double> _maxHeights = [0.6, 1.0, 0.85, 0.75, 0.9];

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  void _initControllers() {
    _controllers = List.generate(widget.barCount, (i) {
      final speed = (i < _speeds.length ? _speeds[i] : 800) +
          _random.nextInt(200);
      return AnimationController(
        vsync: this,
        duration: Duration(milliseconds: speed.toInt()),
      );
    });

    _animations = List.generate(widget.barCount, (i) {
      final minH = i < _minHeights.length ? _minHeights[i] : 0.2;
      final maxH = i < _maxHeights.length ? _maxHeights[i] : 0.8;
      return Tween<double>(begin: minH, end: maxH).animate(
        CurvedAnimation(parent: _controllers[i], curve: Curves.easeInOut),
      );
    });

    if (widget.isPlaying) _startAll();
  }

  void _startAll() {
    for (int i = 0; i < _controllers.length; i++) {
      // Stagger start so bars don't all move together
      Future.delayed(Duration(milliseconds: i * 120), () {
        if (mounted) _controllers[i].repeat(reverse: true);
      });
    }
  }

  void _stopAll() {
    for (final c in _controllers) {
      c.animateTo(0.15, duration: const Duration(milliseconds: 300));
    }
  }

  @override
  void didUpdateWidget(EqualizerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      widget.isPlaying ? _startAll() : _stopAll();
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(widget.barCount, (i) {
          return AnimatedBuilder(
            animation: _animations[i],
            builder: (_, __) {
              final barH = widget.height * _animations[i].value;
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.barWidth * 0.4),
                child: Container(
                  width: widget.barWidth,
                  height: barH.clamp(3.0, widget.height),
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(widget.barWidth),
                    boxShadow: [],
                  ),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}