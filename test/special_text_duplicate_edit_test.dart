import 'package:extended_text_field/extended_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _AtomicToken extends SpecialText {
  _AtomicToken(TextStyle? textStyle, this.start) : super('[', ']', textStyle);

  final int start;

  @override
  InlineSpan finishText() => SpecialTextSpan(
        text: toString(),
        actualText: toString(),
        style: textStyle,
        start: start,
        deleteAll: true,
      );
}

class _TokenBuilder extends SpecialTextSpanBuilder {
  @override
  SpecialText? createSpecialText(
    String flag, {
    TextStyle? textStyle,
    SpecialTextGestureTapCallback? onTap,
    required int index,
  }) {
    return isStart(flag, '[') ? _AtomicToken(textStyle, index) : null;
  }
}

const String _original = 'prefix[face]';
const TextEditingValue _raw = TextEditingValue(
  text: 'prefix[face',
  selection: TextSelection.collapsed(offset: 11),
);
const TextEditingValue _corrected = TextEditingValue(
  text: 'prefix',
  selection: TextSelection.collapsed(offset: 6),
);

class _Fixture {
  _Fixture({
    String text = _original,
    this.specialText = true,
    this.formatters,
  }) : controller = TextEditingController(text: text);

  final TextEditingController controller;
  final bool specialText;
  final FocusNode focusNode = FocusNode();
  final _TokenBuilder builder = _TokenBuilder();
  final List<String> changes = <String>[];
  final List<TextInputFormatter>? formatters;
  ValueChanged<String>? onChanged;

  Widget widget({TextEditingController? replacement}) => MaterialApp(
        home: Scaffold(
          body: ExtendedTextField(
            controller: replacement ?? controller,
            focusNode: focusNode,
            specialTextSpanBuilder: specialText ? builder : null,
            inputFormatters: formatters,
            textDirection: TextDirection.ltr,
            autofocus: true,
            onChanged: (String value) {
              changes.add(value);
              onChanged?.call(value);
            },
          ),
        ),
      );

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(widget());
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isTrue);
    controller.selection =
        TextSelection.collapsed(offset: controller.text.length);
    await tester.pump();
  }

  Future<void> deleteToken(WidgetTester tester) async {
    expect(
      ExtendedTextLibraryUtils.hasSpecialText(builder.build(controller.text)),
      isTrue,
    );
    expect(
      ExtendedTextLibraryUtils.hasSpecialText(builder.build(_raw.text)),
      isFalse,
    );
    await _send(tester, _raw);
    expect(controller.value, _corrected);
    expect(changes, <String>['prefix']);
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    focusNode.dispose();
  }
}

Future<void> _send(WidgetTester tester, TextEditingValue value) async {
  tester.testTextInput.updateEditingValue(value);
  await tester.pump();
}

void main() {
  testWidgets('a duplicate partial deletion does not restore an atomic span',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      tester.testTextInput.log.clear();

      await _send(tester, _raw);

      expect(fixture.controller.value, _corrected);
      expect(fixture.changes, <String>['prefix']);
      // The stale raw value was received from the platform, so the platform
      // also needs the corrected editing state again.
      expect(
        tester.testTextInput.log.any((MethodCall call) {
          if (call.method != 'TextInput.setEditingState') {
            return false;
          }
          final Map<dynamic, dynamic> args =
              call.arguments as Map<dynamic, dynamic>;
          return args['text'] == _corrected.text &&
              args['selectionBase'] == _corrected.selection.baseOffset &&
              args['selectionExtent'] == _corrected.selection.extentOffset;
        }),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('ordinary duplicate snapshots do not emit a second change',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture(text: 'prefixx', specialText: false);
    try {
      await fixture.mount(tester);
      await _send(tester, _corrected);
      await _send(tester, _corrected);
      expect(fixture.controller.value, _corrected);
      expect(fixture.changes, <String>['prefix']);
      expect(tester.takeException(), isNull);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('an acknowledgement allows the same text to be entered again',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      await _send(tester, _corrected);
      await _send(tester, _raw);
      expect(fixture.controller.value, _raw);
      expect(fixture.changes, <String>['prefix', 'prefix[face']);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('an intervening IME edit invalidates the pending duplicate',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      await _send(
        tester,
        const TextEditingValue(
          text: 'prefix!',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      await _send(tester, _raw);
      expect(fixture.controller.value, _raw);
      expect(fixture.changes, <String>['prefix', 'prefix!', 'prefix[face']);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('only one identical snapshot is suppressed without an ack',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      await _send(tester, _raw);
      expect(fixture.controller.value, _corrected);
      // The protocol has no edit ID. Do not blacklist this value forever:
      // a later identical snapshot can represent a legitimate insertion.
      await _send(tester, _raw);
      expect(fixture.controller.value, _raw);
      expect(fixture.changes, <String>['prefix', 'prefix[face']);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('a different selection is not a duplicate snapshot',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      final TextEditingValue selectionUpdate = _raw.copyWith(
        selection: const TextSelection.collapsed(offset: 10),
      );
      await _send(tester, selectionUpdate);
      expect(fixture.controller.value, selectionUpdate);
      expect(fixture.changes, <String>['prefix', 'prefix[face']);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('a different composing range is not a duplicate snapshot',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      final TextEditingValue composingUpdate = _raw.copyWith(
        composing: const TextRange(start: 6, end: 11),
      );
      await _send(tester, composingUpdate);
      expect(fixture.controller.value, composingUpdate);
      expect(fixture.changes, <String>['prefix', 'prefix[face']);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('programmatic changes invalidate the pending deletion',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      // Changing away and back must invalidate the guard even if the next
      // IME update sees precisely the same local value as before.
      fixture.controller.value = const TextEditingValue(
        text: 'external',
        selection: TextSelection.collapsed(offset: 8),
      );
      fixture.controller.value = _corrected;
      await tester.pump();
      await _send(tester, _raw);
      expect(fixture.controller.value, _raw);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('programmatic changes in onChanged invalidate the guard',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    fixture.onChanged = (String value) {
      if (value == _corrected.text) {
        fixture.controller.value = const TextEditingValue(
          text: 'external',
          selection: TextSelection.collapsed(offset: 8),
        );
        fixture.controller.value = _corrected;
      }
    };
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      await _send(tester, _raw);
      expect(fixture.controller.value, _raw);
      expect(fixture.changes, <String>['prefix', 'prefix[face']);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('replacing the controller invalidates the pending deletion',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    final TextEditingController replacement =
        TextEditingController.fromValue(_corrected);
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      await tester.pumpWidget(fixture.widget(replacement: replacement));
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isTrue);
      await _send(tester, _raw);
      expect(replacement.value, _raw);
    } finally {
      await fixture.dispose(tester);
      replacement.dispose();
    }
  });

  testWidgets('reconnecting the IME invalidates the pending deletion',
      (WidgetTester tester) async {
    final _Fixture fixture = _Fixture();
    try {
      await fixture.mount(tester);
      await fixture.deleteToken(tester);
      fixture.focusNode.unfocus();
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isFalse);
      fixture.focusNode.requestFocus();
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isTrue);
      await _send(tester, _raw);
      expect(fixture.controller.value, _raw);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('a formatter-rejected deletion is not recorded as a replay',
      (WidgetTester tester) async {
    bool reject = true;
    final _Fixture fixture = _Fixture(
      formatters: <TextInputFormatter>[
        TextInputFormatter.withFunction(
          (TextEditingValue oldValue, TextEditingValue newValue) =>
              reject ? oldValue : newValue,
        ),
      ],
    );
    try {
      await fixture.mount(tester);
      await _send(tester, _raw);
      expect(fixture.controller.text, _original);
      expect(fixture.changes, isEmpty);
      reject = false;
      await _send(tester, _raw);
      expect(fixture.controller.value, _corrected);
      expect(fixture.changes, <String>['prefix']);
    } finally {
      await fixture.dispose(tester);
    }
  });
}
