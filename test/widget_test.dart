import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:revo/features/auth/providers/auth_provider.dart';
import 'package:revo/features/location/models/location_models.dart';
import 'package:revo/features/location/widgets/ward_picker_field.dart';
import 'package:revo/main.dart';

void main() {
  testWidgets('RevoApp hiển thị màn hình khởi động khi đang khôi phục phiên', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: const RevoApp(),
      ),
    );

    expect(find.text('revo'), findsOneWidget);
    expect(find.text('Đang khôi phục phiên...'), findsOneWidget);
  });

  testWidgets('WardPickerField lọc và chọn phường/xã TP.HCM', (
    WidgetTester tester,
  ) async {
    String? selected;

    const wards = [
      ServiceWard(
        id: 1,
        code: 'phuong-ben-thanh',
        name: 'Phường Bến Thành',
        unitType: 'PHUONG',
        zone: 'INNER',
      ),
      ServiceWard(
        id: 2,
        code: 'xa-binh-chanh',
        name: 'Xã Bình Chánh',
        unitType: 'XA',
        zone: 'OUTER',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: WardPickerField(
                  value: selected,
                  wards: wards,
                  allowClear: true,
                  onChanged: (value) {
                    setState(() {
                      selected = value;
                    });
                  },
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byType(WardPickerField));
    await tester.pumpAndSettle();

    expect(find.text('Phường Bến Thành'), findsOneWidget);
    expect(find.text('Nội thành'), findsOneWidget);
    expect(find.text('Xã Bình Chánh'), findsOneWidget);
    expect(find.text('Ngoại thành'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bình chánh');
    await tester.pump();

    expect(find.text('Phường Bến Thành'), findsNothing);
    expect(find.text('Xã Bình Chánh'), findsOneWidget);

    await tester.tap(find.text('Xã Bình Chánh'));
    await tester.pumpAndSettle();

    expect(selected, 'Xã Bình Chánh');
    expect(find.text('Xã Bình Chánh'), findsOneWidget);
  });
}
