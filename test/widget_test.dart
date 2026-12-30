import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:revo/core/theme/app_colors.dart';
import 'package:revo/features/auth/providers/auth_provider.dart';
import 'package:revo/features/chat/providers/chat_provider.dart';
import 'package:revo/features/listing/models/listing_models.dart';
import 'package:revo/features/location/models/location_models.dart';
import 'package:revo/features/location/widgets/ward_picker_field.dart';
import 'package:revo/features/profile/models/user_profile.dart';
import 'package:revo/features/profile/screens/profile_screen.dart';
import 'package:revo/features/profile/services/profile_service.dart';
import 'package:revo/main.dart';
import 'package:revo/shared/widgets/pagination_bar.dart';
import 'package:revo/shared/widgets/reputation_widgets.dart';

class _FakeProfileService extends ProfileService {
  final UserProfile profile;
  final Future<UserReputation?> Function(int userId)? onGetReputation;

  _FakeProfileService({required this.profile, this.onGetReputation});

  @override
  Future<UserProfile> getMyProfile() async => profile;

  @override
  Future<UserReputation?> getUserReputation(int userId) async {
    if (onGetReputation != null) {
      return onGetReputation!(userId);
    }
    return null;
  }
}

UserProfile _sampleProfile({
  int id = 10,
  String role = 'USER',
  UserReputation? reputation,
}) {
  return UserProfile(
    id: id,
    role: role,
    status: 'ACTIVE',
    fullName: 'Nguyễn Văn A',
    email: 'a@example.com',
    phone: '0912345678',
    emailVerified: true,
    phoneVerified: false,
    avatarUrl: null,
    addressLine: '123 Lê Lợi',
    province: 'Thành phố Hồ Chí Minh',
    ward: 'Phường Bến Thành',
    createdAt: DateTime.parse('2026-12-13T07:00:00Z'),
    updatedAt: DateTime.parse('2026-12-13T07:05:00Z'),
    reputation: reputation,
  );
}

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
    test(
      'Tính cửa sổ số trang cho 1 trang, 3 trang và 10 trang (đầu/giữa/cuối)',
      () {
        // 1 trang -> không hiển thị thanh phân trang
        expect(buildPaginationSlots(currentPage: 0, totalPages: 1), isEmpty);

        // 3 trang -> hiển thị đủ 1, 2, 3
        expect(buildPaginationSlots(currentPage: 0, totalPages: 3), [0, 1, 2]);
        expect(buildPaginationSlots(currentPage: 2, totalPages: 3), [0, 1, 2]);

        // 10 trang ở đầu (trang 1, 2, 3 -> 0-based 0, 1, 2): 1 2 3 4 ... 10
        expect(buildPaginationSlots(currentPage: 0, totalPages: 10), [
          0,
          1,
          2,
          3,
          null,
          9,
        ]);
        expect(buildPaginationSlots(currentPage: 2, totalPages: 10), [
          0,
          1,
          2,
          3,
          null,
          9,
        ]);

        // 10 trang ở giữa (trang 5 -> 0-based 4): 1 ... 4 5 6 ... 10
        expect(buildPaginationSlots(currentPage: 4, totalPages: 10), [
          0,
          null,
          3,
          4,
          5,
          null,
          9,
        ]);

        // 10 trang ở cuối (trang 8, 9, 10 -> 0-based 7, 8, 9): 1 ... 7 8 9 10
        expect(buildPaginationSlots(currentPage: 7, totalPages: 10), [
          0,
          null,
          6,
          7,
          8,
          9,
        ]);
        expect(buildPaginationSlots(currentPage: 9, totalPages: 10), [
          0,
          null,
          6,
          7,
          8,
          9,
        ]);
      },
    );

    testWidgets(
      'PaginationBar ẩn khi chỉ có 1 trang và chuyển trang đúng khi bấm',
      (WidgetTester tester) async {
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
      },
    );
  });

  group('ReputationTier & Widgets', () {
    test('Phân tầng đúng ngưỡng 80% / 60% và cỡ mẫu tối thiểu 3 đơn', () {
      expect(resolveRoleTier(null, 0).label, 'Chưa có giao dịch');
      expect(resolveRoleTier(null, 0).tone, StatusTone.neutral);

      expect(resolveRoleTier(100.0, 2).label, 'Ít lịch sử');
      expect(
        resolveRoleTier(100.0, 2, roleLabel: 'bán').label,
        'Ít lịch sử bán',
      );
      expect(resolveRoleTier(50.0, 2).tone, StatusTone.neutral);

      expect(resolveRoleTier(80.0, 3).label, 'Rất uy tín');
      expect(resolveRoleTier(80.0, 3).tone, StatusTone.success);

      expect(resolveRoleTier(79.9, 3).label, 'Khá tốt');
      expect(resolveRoleTier(79.9, 3).tone, StatusTone.warning);
      expect(resolveRoleTier(60.0, 5).label, 'Khá tốt');
      expect(resolveRoleTier(60.0, 5).tone, StatusTone.warning);

      expect(resolveRoleTier(59.9, 3).label, 'Cần lưu ý');
      expect(resolveRoleTier(59.9, 3).tone, StatusTone.danger);
    });

    testWidgets(
      'BuyerReputationStrip hiển thị cảnh báo khi tỷ lệ < 60% từ 3 đơn',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: BuyerReputationStrip(
                reputation: UserReputation(
                  totalCompletedOrders: 2,
                  seller: SellerReputation(
                    completedSalesCount: 0,
                    returnedSalesCount: 0,
                    sellerFaultCanceledCount: 0,
                    fulfillmentRate: null,
                  ),
                  buyer: BuyerReputation(
                    completedPurchasesCount: 2,
                    deliveryFailedCount: 2,
                    buyerFaultCanceledCount: 2,
                    receiveRate: 50.0,
                  ),
                ),
              ),
            ),
          ),
        );

        expect(
          find.text('Cần lưu ý · Nhận hàng 50.0% (2 giao thất bại)'),
          findsOneWidget,
        );
      },
    );
  });

  group('ProfileScreen - Chỉ số uy tín cá nhân', () {
    testWidgets(
      'Hiển thị đầy đủ chỉ số uy tín từ public-profile cho tài khoản USER và mở sheet Cách tính',
      (WidgetTester tester) async {
        final service = _FakeProfileService(
          profile: _sampleProfile(),
          onGetReputation: (_) async => const UserReputation(
            totalCompletedOrders: 7,
            seller: SellerReputation(
              completedSalesCount: 4,
              returnedSalesCount: 1,
              sellerFaultCanceledCount: 0,
              fulfillmentRate: 80.0,
            ),
            buyer: BuyerReputation(
              completedPurchasesCount: 3,
              deliveryFailedCount: 0,
              buyerFaultCanceledCount: 0,
              receiveRate: 100.0,
            ),
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => AuthProvider(),
            child: MaterialApp(
              home: ProfileScreen(onChangePassword: () {}, service: service),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Chỉ số uy tín của bạn'), findsOneWidget);
        expect(find.text('Rất uy tín'), findsNWidgets(2));
        expect(find.text('80.0%'), findsOneWidget);
        expect(find.text('100.0%'), findsOneWidget);
        expect(find.text('7'), findsOneWidget);
        expect(find.text('(5 đơn bán)'), findsOneWidget);
        expect(find.text('(3 đơn mua)'), findsOneWidget);
        expect(find.text('Vai trò Người bán'), findsOneWidget);
        expect(find.text('Vai trò Người mua'), findsOneWidget);
        expect(find.text('4 đơn'), findsOneWidget);
        expect(find.text('3 đơn'), findsOneWidget);

        await tester.tap(find.byType(ReputationInfoButton));
        await tester.pumpAndSettle();

        expect(find.text('Cách tính Chỉ số uy tín Revo'), findsOneWidget);
        expect(find.text('≥ 80% (từ 3 đơn trở lên)'), findsOneWidget);
        expect(find.text('60% – 79,9% (từ 3 đơn)'), findsOneWidget);
        expect(find.text('< 60% (từ 3 đơn)'), findsOneWidget);
      },
    );

    testWidgets(
      'Hiển thị dấu gạch ngang và ghi chú khi chưa có lịch sử giao dịch',
      (WidgetTester tester) async {
        final service = _FakeProfileService(
          profile: _sampleProfile(),
          onGetReputation: (_) async => const UserReputation(
            totalCompletedOrders: 0,
            seller: SellerReputation(
              completedSalesCount: 0,
              returnedSalesCount: 0,
              sellerFaultCanceledCount: 0,
              fulfillmentRate: null,
            ),
            buyer: BuyerReputation(
              completedPurchasesCount: 0,
              deliveryFailedCount: 0,
              buyerFaultCanceledCount: 0,
              receiveRate: null,
            ),
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => AuthProvider(),
            child: MaterialApp(
              home: ProfileScreen(onChangePassword: () {}, service: service),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('—'), findsNWidgets(2));
        expect(find.text('Chưa có giao dịch'), findsNWidgets(2));
        expect(
          find.text(
            'Bạn chưa có lịch sử giao dịch để tính tỷ lệ uy tín. '
            'Hoàn thành ít nhất 3 đơn ở mỗi vai trò để nhận xếp hạng.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('Ẩn khối chỉ số uy tín đối với tài khoản ADMIN', (
      WidgetTester tester,
    ) async {
      bool reputationFetched = false;
      final service = _FakeProfileService(
        profile: _sampleProfile(role: 'ADMIN'),
        onGetReputation: (_) async {
          reputationFetched = true;
          return null;
        },
      );

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: MaterialApp(
            home: ProfileScreen(onChangePassword: () {}, service: service),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(reputationFetched, isFalse);
      expect(find.text('Chỉ số uy tín của bạn'), findsNothing);
    });

    testWidgets('Ẩn khối chỉ số uy tín và hiển thị vai trò Nhân viên vận chuyển cho SHIPPER', (
      WidgetTester tester,
    ) async {
      bool reputationFetched = false;
      final service = _FakeProfileService(
        profile: _sampleProfile(role: 'SHIPPER'),
        onGetReputation: (_) async {
          reputationFetched = true;
          return null;
        },
      );

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: MaterialApp(
            home: ProfileScreen(onChangePassword: () {}, service: service),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(reputationFetched, isFalse);
      expect(find.text('Chỉ số uy tín của bạn'), findsNothing);
      expect(find.text('Nhân viên vận chuyển Revo'), findsOneWidget);
      expect(find.text('Thống kê cá nhân'), findsNothing);
    });

    testWidgets('Vẫn hiển thị hồ sơ và nút Thử lại khi lỗi tải chỉ số uy tín', (
      WidgetTester tester,
    ) async {
      var attempt = 0;
      final service = _FakeProfileService(
        profile: _sampleProfile(),
        onGetReputation: (_) async {
          attempt++;
          if (attempt == 1) {
            throw Exception('Network error');
          }
          return const UserReputation(
            totalCompletedOrders: 2,
            seller: SellerReputation(
              completedSalesCount: 2,
              returnedSalesCount: 0,
              sellerFaultCanceledCount: 0,
              fulfillmentRate: 100.0,
            ),
            buyer: BuyerReputation(
              completedPurchasesCount: 0,
              deliveryFailedCount: 0,
              buyerFaultCanceledCount: 0,
              receiveRate: null,
            ),
          );
        },
      );

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: MaterialApp(
            home: ProfileScreen(onChangePassword: () {}, service: service),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nguyễn Văn A'), findsOneWidget);
      expect(find.text('Không thể tải chỉ số uy tín lúc này.'), findsOneWidget);

      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('100.0%'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Ít lịch sử'), findsOneWidget);
      expect(find.text('Chưa có giao dịch'), findsOneWidget);
    });
  });
}
