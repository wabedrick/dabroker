import 'package:flutter/material.dart';

/// Stands in for a part of a screen that could not be drawn. Released builds
/// otherwise show an empty grey box. It can appear anywhere, so it brings its
/// own text direction and does not rely on a theme.
class FailedSection extends StatelessWidget {
  const FailedSection({super.key});

  @override
  Widget build(BuildContext context) => const Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: Color(0xFFF4F6F5),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'This part could not be shown. Go back and try again.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFF33413C),
              fontSize: 14,
              fontWeight: FontWeight.w400,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    ),
  );
}
