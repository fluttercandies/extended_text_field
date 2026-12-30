import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// Flutter 3.32 added both the getter and the named argument. Dart prefers
// the real instance getter to this extension whenever it is available.
extension TextSpanCompatibility on TextSpan {
  String? get semanticsIdentifier => null;
}

typedef _TextSpanConstructor = TextSpan Function({
  String? text,
  List<InlineSpan>? children,
  TextStyle? style,
  GestureRecognizer? recognizer,
  MouseCursor? mouseCursor,
  PointerEnterEventListener? onEnter,
  PointerExitEventListener? onExit,
  String? semanticsLabel,
  String? semanticsIdentifier,
  Locale? locale,
  bool? spellOut,
});

// Resolve once, keeping the editor's per-span calls statically typed.
final _TextSpanConstructor createTextSpan = _resolveConstructor(TextSpan.new);

_TextSpanConstructor _resolveConstructor(Function constructor) {
  if (constructor is _TextSpanConstructor) {
    return constructor;
  }
  return ({
    String? text,
    List<InlineSpan>? children,
    TextStyle? style,
    GestureRecognizer? recognizer,
    MouseCursor? mouseCursor,
    PointerEnterEventListener? onEnter,
    PointerExitEventListener? onExit,
    String? semanticsLabel,
    String? semanticsIdentifier,
    Locale? locale,
    bool? spellOut,
  }) =>
      TextSpan(
        text: text,
        children: children,
        style: style,
        recognizer: recognizer,
        mouseCursor: mouseCursor,
        onEnter: onEnter,
        onExit: onExit,
        semanticsLabel: semanticsLabel,
        locale: locale,
        spellOut: spellOut,
      );
}
