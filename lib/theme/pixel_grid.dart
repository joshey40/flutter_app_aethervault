import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The pixel grid the whole screen is drawn on.
///
/// One grid pixel is about 1.5 dp, rounded once per device to whole physical
/// pixels so that every grid pixel has exactly the same size.
class PixelGrid {
  PixelGrid(double devicePixelRatio)
    : pixel =
          math.max(1, (targetPixel * devicePixelRatio).round()) /
          devicePixelRatio;

  factory PixelGrid.of(BuildContext context) =>
      PixelGrid(MediaQuery.devicePixelRatioOf(context));

  /// Desired size of one grid pixel in dp.
  static const double targetPixel = 1.5;

  /// Actual size of one grid pixel in dp on this device.
  final double pixel;

  /// Converts [count] grid pixels to dp.
  double px(int count) => count * pixel;

  // Every font is only sharp at its native height, so text gets bigger by
  // using another font and never by changing the font size.

  /// Small labels and navigation, capitals are 5 pixels high.
  TextStyle get label => _style('Tiny5', 8, 10);

  /// Lists, inputs and buttons.
  TextStyle get body => _style('Departure Mono', 11, 14);

  /// Titles, capitals are 15 pixels high.
  TextStyle get title => _style('Jersey 15', 27, 26);

  /// Big numbers like the life total. Exactly twice the native size, so it is
  /// coarser but still aligned to the grid.
  TextStyle get display => _style('Jersey 15', 54, 40);

  TextStyle _style(String family, int size, int lineHeight) => TextStyle(
    fontFamily: family,
    fontSize: px(size),
    height: lineHeight / size,
    // The fonts have no bold version, a synthetic one would leave the grid.
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
}

/// Text in the biggest of [styles] that fits, instead of being scaled freely.
class PixelFitText extends StatelessWidget {
  const PixelFitText(this.text, {required this.styles, super.key});

  final String text;

  /// Candidates from biggest to smallest, the last one is always allowed.
  final List<TextStyle> styles;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final style = styles.firstWhere((style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: textScaler,
          )..layout();
          final fits =
              painter.width <= constraints.maxWidth &&
              painter.height <= constraints.maxHeight;
          painter.dispose();
          return fits;
        }, orElse: () => styles.last);
        return Text(
          text,
          style: style,
          textAlign: TextAlign.center,
          softWrap: false,
        );
      },
    );
  }
}

/// Limits the system font size to whole steps, everything in between would
/// leave the grid.
class PixelTextScale extends StatelessWidget {
  const PixelTextScale({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(math.max(1, scale.round()).toDouble()),
      ),
      child: child,
    );
  }
}

/// Adds the licenses of the bundled pixel fonts to Flutter's license page.
void registerPixelFontLicenses() {
  const licenses = {
    'Tiny5': 'assets/fonts/OFL-Tiny5.txt',
    'Departure Mono': 'assets/fonts/OFL-DepartureMono.txt',
    'Jersey 15': 'assets/fonts/OFL-Jersey15.txt',
  };
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: font, value: asset) in licenses.entries) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString(asset));
    }
  });
}
