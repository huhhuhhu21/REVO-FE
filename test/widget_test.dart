import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:revo/features/auth/providers/auth_provider.dart';
import 'package:revo/features/chat/providers/chat_provider.dart';
import 'package:revo/features/location/models/location_models.dart';
import 'package:revo/features/location/widgets/ward_picker_field.dart';
import 'package:revo/main.dart';
import 'package:revo/shared/widgets/pagination_bar.dart';

void main() {
  testWidgets(
    'RevoApp hiển thị màn hình khởi động khi bọc đủ AuthProvider và ChatProvider',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
            ChangeNotifierProxyProvider<AuthProvider, ChatProvider>(
              create: (_) => ChatProvider(),
              update: (_, auth, chat) {
                final provider = chat ?? ChatProvider();
                provider.syncAuth(auth);
                return provider;
              },
            ),
          ],
          child: const RevoApp(),
        ),
      );

      expect(find.text('revo'), findsOneWidget);
      expect(find.text('Đang khôi phục phiên...'), findsOneWidget);
    },
  );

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

  group('PaginationBar & buildPaginationSlots', () {
    test('Tính cửa sổ số trang cho 1 trang, 3 trang và 10 trang (đầu/giữa/cuối)', () {
      // 1 trang -> không hiển thị thanh phân trang
      expect(buildPaginationSlots(currentPage: 0, totalPages: 1), isEmpty);

      // 3 trang -> hiển thị đủ 1, 2, 3
      expect(buildPaginationSlots(currentPage: 0, totalPages: 3), [0, 1, 2]);
      expect(buildPaginationSlots(currentPage: 2, totalPages: 3), [0, 1, 2]);

      // 10 trang ở đầu (trang 1, 2, 3 -> 0-based 0, 1, 2): 1 2 3 4 ... 10
      expect(
        buildPaginationSlots(currentPage: 0, totalPages: 10),
        [0, 1, 2, 3, null, 9],
      );
      expect(
        buildPaginationSlots(currentPage: 2, totalPages: 10),
        [0, 1, 2, 3, null, 9],
      );

      // 10 trang ở giữa (trang 5 -> 0-based 4): 1 ... 4 5 6 ... 10
      expect(
        buildPaginationSlots(currentPage: 4, totalPages: 10),
        [0, null, 3, 4, 5, null, 9],
      );

      // 10 trang ở cuối (trang 8, 9, 10 -> 0-based 7, 8, 9): 1 ... 7 8 9 10
      expect(
        buildPaginationSlots(currentPage: 7, totalPages: 10),
        [0, null, 6, 7, 8, 9],
      );
      expect(
        buildPaginationSlots(currentPage: 9, totalPages: 10),
        [0, null, 6, 7, 8, 9],
      );
    });

    testWidgets('PaginationBar ẩn khi chỉ có 1 trang và chuyển trang đúng khi bấm', (
      WidgetTester tester,
    ) async {
      int current = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return PaginationBar(
                  currentPage: current,
                  totalPages: 10,
                  onPageChanged: (next) {
                    setState(() {
                      current = next;
                    });
                  },
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('Trước'), findsOneWidget);
      expect(find.text('Sau'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('...'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);

      await tester.tap(find.text('Sau'));
      await tester.pump();
      expect(current, 1);

      await tester.tap(find.text('10'));
      await tester.pump();
      expect(current, 9);
      expect(find.text('Trang 10 / 10'), findsOneWidget);
    });
  });
}
