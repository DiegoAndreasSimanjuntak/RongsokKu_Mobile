import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rongsokku_mobile/theme.dart';
import 'package:rongsokku_mobile/utils/pickup_ui_logic.dart';
import 'package:rongsokku_mobile/widgets.dart';

void main() {
  test('date options contain 14 consecutive dates across year change', () {
    final options = buildPickupDateOptions(now: DateTime(2024, 12, 28));

    expect(options, hasLength(14));
    expect(options.first.date, DateTime(2024, 12, 28));
    expect(options.last.date, DateTime(2025, 1, 10));
    expect(options.map((option) => option.weekdayLabel).take(7), [
      'Sab',
      'Min',
      'Sen',
      'Sel',
      'Rab',
      'Kam',
      'Jum',
    ]);
    expect(options.first.monthLabel, 'Des');
    expect(options[4].monthLabel, 'Jan');
    expect(formatPickupDate(options[4].date), '2025-01-01');
  });

  test('saved date outside the window is inserted as selected option', () {
    final savedDate = DateTime(2026, 12, 10);
    final options = buildPickupDateOptions(
      now: DateTime(2026, 12, 14),
      selectedDate: savedDate,
    );

    expect(options, hasLength(15));
    expect(options.first.date, savedDate);
    expect(options.first.weekdayLabel, 'Kam');
    expect(options[1].date, DateTime(2026, 12, 14));
  });

  testWidgets('date picker scrolls without overflow at 360 dp', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final options = buildPickupDateOptions(
      now: DateTime(2026, 12, 14),
      selectedDate: DateTime(2026, 12, 10),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: PickupDatePicker(
              dates: options,
              selectedDate: DateTime(2026, 12, 10),
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    final savedChip = find.byKey(
      const ValueKey<String>('pickup-date-2026-12-10'),
    );
    expect(savedChip, findsOneWidget);
    final decoration =
        tester
                .widget<Container>(
                  find
                      .descendant(
                        of: savedChip,
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(decoration.color, AppColors.merk600);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
