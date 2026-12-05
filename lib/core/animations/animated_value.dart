import 'package:flutter/material.dart';

class AnimatedValue extends StatelessWidget {
  const AnimatedValue(
      {super.key,
      required this.value,
      this.style,
      this.duration = const Duration(milliseconds: 450)});

  final double value;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration:
          MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration,
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) =>
          Text('₹${animated.toStringAsFixed(2)}', style: style),
    );
  }
}
