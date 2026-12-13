/// Keeps taps on what lies over the map from reaching it in a browser, where
/// the map is a part of the page of its own and takes them.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class OverMap extends StatelessWidget {
  const OverMap({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return child;
    // An empty part of the page in between.
    return Stack(
      children: [
        Positioned.fill(child: HtmlElementView.fromTagName(tagName: 'div')),
        child,
      ],
    );
  }
}
