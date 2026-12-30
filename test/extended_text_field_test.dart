import 'package:extended_text_field/extended_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Tag extends SpecialText {
  _Tag(TextStyle? style, this.start) : super('<', '>', style);

  final int start;

  @override
  InlineSpan finishText() {
    final String value = toString();
    return SpecialTextSpan(
      text: value,
      actualText: value,
      start: start,
      deleteAll: true,
      style: (textStyle ?? const TextStyle()).copyWith(color: Colors.blue),
    );
  }
}

class _TagBuilder extends SpecialTextSpanBuilder {
  @override
  SpecialText? createSpecialText(String flag,
      {TextStyle? textStyle,
      SpecialTextGestureTapCallback? onTap,
      required int index}) {
    if (isStart(flag, '<')) {
      return _Tag(textStyle, index);
    }
    return null;
  }
}

void main() {
  testWidgets('ExtendedTextField renders and edits a special text span',
      (WidgetTester tester) async {
    final TextEditingController controller = TextEditingController();
    final FocusNode focusNode = FocusNode();
    final List<String> changes = <String>[];
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ExtendedTextField(
          controller: controller,
          focusNode: focusNode,
          specialTextSpanBuilder: _TagBuilder(),
          onChanged: changes.add,
        ),
      ),
    ));

    await tester.tap(find.byType(ExtendedTextField));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.hasAnyClients, isTrue);

    tester.testTextInput.enterText('hello <tag>');
    await tester.pump();
    expect(controller.text, 'hello <tag>');
    expect(changes, <String>['hello <tag>']);

    final ExtendedEditableTextState editable = tester
        .state<ExtendedEditableTextState>(find.byType(ExtendedEditableText));
    final List<InlineSpan> children = editable.buildTextSpan().children!;
    final SpecialTextSpan tag = children.whereType<SpecialTextSpan>().single;
    expect(tag.actualText, '<tag>');
    expect(tag.style?.color, Colors.blue);
    expect(tag.deleteAll, isTrue);

    // The platform reports the last character of a special span was deleted.
    // A deleteAll span must remove the whole tag and restore the caret.
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'hello <tag',
      selection: TextSelection.collapsed(offset: 10),
    ));
    await tester.pump();
    expect(controller.text, 'hello ');
    expect(controller.selection, const TextSelection.collapsed(offset: 6));
    expect(changes, <String>['hello <tag>', 'hello ']);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
