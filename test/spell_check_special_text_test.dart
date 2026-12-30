import 'package:extended_text_field/extended_text_field.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _source = '@[Mira] hello wrold';
const String _token = '@[Mira]';
const TextStyle _misspelledStyle = TextStyle(
  decoration: TextDecoration.underline,
  decorationColor: Colors.red,
  decorationStyle: TextDecorationStyle.wavy,
);

void main() {
  testWidgets(
    'spell check preserves special spans and metadata during composition',
    (WidgetTester tester) async {
      final TapGestureRecognizer recognizer = TapGestureRecognizer();
      addTearDown(recognizer.dispose);
      await _showEditor(tester, recognizer);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: _source,
          selection: TextSelection.collapsed(offset: 4),
          composing: TextRange(start: 2, end: 4),
        ),
      );
      await tester.pumpAndSettle();

      final ExtendedEditableTextState state =
          tester.state<ExtendedEditableTextState>(
        find.byType(ExtendedEditableText),
      );
      final TextSpan rendered = state.renderEditable.text! as TextSpan;
      final List<TextSpan> textSpans = <TextSpan>[];
      final List<ExtendedWidgetSpan> widgetSpans = <ExtendedWidgetSpan>[];
      rendered.visitChildren((InlineSpan span) {
        if (span is TextSpan && span.text != null) {
          textSpans.add(span);
        }
        if (span is ExtendedWidgetSpan) {
          widgetSpans.add(span);
        }
        return true;
      });

      expect(
        textSpans.where(
          (TextSpan span) =>
              span.text == 'wrold' && span.style == _misspelledStyle,
        ),
        hasLength(1),
      );
      expect(textSpans.where((TextSpan span) => span.text == 'Mi'), isEmpty);
      expect(_hasItalicSpan(rendered), isTrue);
      expect(rendered.recognizer, same(recognizer));
      expect(rendered.mouseCursor, SystemMouseCursors.precise);
      expect(rendered.onEnter, same(_handleEnter));
      expect(rendered.onExit, same(_handleExit));
      if (_supportsIdentifiers) {
        expect((rendered as dynamic).semanticsIdentifier, 'composer-text');
      }
      expect(rendered.locale, const Locale('en'));
      expect(rendered.spellOut, isTrue);
      expect(widgetSpans, hasLength(1));
      expect(widgetSpans.single.actualText, _token);
      expect(ExtendedTextLibraryUtils.textSpanToActualText(rendered), _source);
    },
  );

  testWidgets(
    'composition across the token keeps the decorated word selectable',
    (WidgetTester tester) async {
      final TapGestureRecognizer recognizer = TapGestureRecognizer();
      addTearDown(recognizer.dispose);
      final TextEditingController controller = await _showEditor(
        tester,
        recognizer,
        labelWord: true,
      );
      tester.testTextInput.enterText(_source);
      await tester.pumpAndSettle();
      final ExtendedEditableTextState state =
          tester.state<ExtendedEditableTextState>(
        find.byType(ExtendedEditableText),
      );
      final ExtendedRenderEditable editor =
          state.renderEditable as ExtendedRenderEditable;
      const TextRange composing = TextRange(start: 2, end: 13);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: _source,
          selection: TextSelection.collapsed(offset: 13),
          composing: composing,
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.value.composing, composing);
      expect(editor.plainText, _source);
      final List<InlineSpan> spans = <InlineSpan>[];
      editor.text!.visitChildren((InlineSpan span) {
        spans.add(span);
        return true;
      });
      expect(spans.whereType<ExtendedWidgetSpan>(), hasLength(1));
      expect(spans.whereType<ExtendedWidgetSpan>().single.actualText, _token);
      final Iterable<TextSpan> leaves = spans.whereType<TextSpan>();
      final TextSpan prefix = leaves.singleWhere(
        (TextSpan span) => span.text == ' hello',
      );
      expect(prefix.style?.decoration, TextDecoration.underline);
      final TextSpan word = leaves.singleWhere(
        (TextSpan span) => span.text == 'wrold',
      );
      expect(word.style, _misspelledStyle);
      expect(word.recognizer, same(recognizer));
      expect(word.semanticsLabel, 'world');
      if (_supportsIdentifiers) {
        expect((word as dynamic).semanticsIdentifier, 'misspelling');
      }

      const TextSelection selection =
          TextSelection(baseOffset: 14, extentOffset: 19);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(text: _source, selection: selection),
      );
      await tester.pumpAndSettle();
      expect(controller.selection.textInside(controller.text), 'wrold');
      expect(editor.getActualSelection(),
          const TextSelection(baseOffset: 8, extentOffset: 13));
    },
  );

  testWidgets(
    'spell check and a second edit before layout keep the widget span intact',
    (WidgetTester tester) async {
      final TapGestureRecognizer recognizer = TapGestureRecognizer();
      addTearDown(recognizer.dispose);
      await _showEditor(tester, recognizer);
      await tester.pumpAndSettle();
      tester.testTextInput.enterText(_token);
      // Let spell check finish before the new widget span has been laid out.
      await tester.idle();
      tester.testTextInput.enterText(_source);
      await tester.pumpAndSettle();

      final ExtendedEditableTextState state =
          tester.state<ExtendedEditableTextState>(
        find.byType(ExtendedEditableText),
      );
      expect(state.renderEditable.plainText, _source);
      expect(state.renderEditable.text!.toPlainText(), '\uFFFC hello wrold');
      expect(tester.takeException(), isNull);
    },
  );
}

Future<TextEditingController> _showEditor(
  WidgetTester tester,
  TapGestureRecognizer recognizer, {
  bool labelWord = false,
}) async {
  final TextEditingController controller = TextEditingController();
  final FocusNode focusNode = FocusNode();
  addTearDown(controller.dispose);
  addTearDown(focusNode.dispose);

  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      home: Scaffold(
        body: ExtendedTextField(
          controller: controller,
          focusNode: focusNode,
          specialTextSpanBuilder:
              _TokenFirstSpanBuilder(recognizer, labelWord: labelWord),
          extendedSpellCheckConfiguration: ExtendedSpellCheckConfiguration(
            spellCheckService: _FakeSpellCheckService(),
            misspelledTextStyle: _misspelledStyle,
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.byType(ExtendedTextField));
  return controller;
}

// Probe Flutter independently of the package, including when running the
// same test on the unpatched base.
const Function _spanConstructor = TextSpan.new;
const bool _supportsIdentifiers =
    _spanConstructor is TextSpan Function({String? semanticsIdentifier});

bool _hasItalicSpan(InlineSpan span) {
  if (span.style?.fontStyle == FontStyle.italic) {
    return true;
  }
  if (span is TextSpan) {
    return span.children?.any(_hasItalicSpan) ?? false;
  }
  return false;
}

void _handleEnter(PointerEnterEvent event) {}
void _handleExit(PointerExitEvent event) {}

class _FakeSpellCheckService implements SpellCheckService {
  @override
  Future<List<SuggestionSpan>?> fetchSpellCheckSuggestions(
    Locale locale,
    String text,
  ) async {
    if (!text.endsWith('wrold')) {
      return const <SuggestionSpan>[];
    }
    return const <SuggestionSpan>[
      SuggestionSpan(TextRange(start: 14, end: 19), <String>['world']),
    ];
  }
}

class _TokenFirstSpanBuilder extends SpecialTextSpanBuilder {
  _TokenFirstSpanBuilder(this.recognizer, {this.labelWord = false});

  final bool labelWord;

  final GestureRecognizer recognizer;

  @override
  TextSpan build(
    String data, {
    TextStyle? textStyle,
    SpecialTextGestureTapCallback? onTap,
  }) {
    if (!data.startsWith(_token)) {
      return TextSpan(text: data, style: textStyle);
    }
    final String rest = data.substring(_token.length);
    final List<InlineSpan> children = <InlineSpan>[
      ExtendedWidgetSpan(
        actualText: _token,
        child: const SizedBox(width: 20, height: 20),
      ),
      TextSpan(
        style: const TextStyle(fontStyle: FontStyle.italic),
        children: <InlineSpan>[
          if (labelWord && rest.endsWith('wrold')) ...<InlineSpan>[
            TextSpan(text: rest.substring(0, rest.length - 5)),
            Function.apply(_spanConstructor, const <Object>[], <Symbol, Object>{
              #text: 'wrold',
              #recognizer: recognizer,
              #semanticsLabel: 'world',
              if (_supportsIdentifiers) #semanticsIdentifier: 'misspelling',
            }) as TextSpan,
          ] else
            TextSpan(text: rest),
        ],
      ),
    ];
    return Function.apply(_spanConstructor, const <Object>[], <Symbol, Object?>{
      #style: textStyle,
      #recognizer: recognizer,
      #mouseCursor: SystemMouseCursors.precise,
      #onEnter: _handleEnter,
      #onExit: _handleExit,
      if (_supportsIdentifiers) #semanticsIdentifier: 'composer-text',
      #locale: const Locale('en'),
      #spellOut: true,
      #children: children,
    }) as TextSpan;
  }

  @override
  SpecialText? createSpecialText(
    String flag, {
    TextStyle? textStyle,
    SpecialTextGestureTapCallback? onTap,
    required int index,
  }) {
    return null;
  }
}
