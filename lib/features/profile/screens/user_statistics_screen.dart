import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/receipt_row.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../listing/models/listing_models.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/user_statistics.dart';
import '../services/profile_service.dart';

/// Màn 10: Thống kê cá nhân (`U01 GET /users/me/statistics?period=...`).
class UserStatisticsScreen extends StatefulWidget {
  const UserStatisticsScreen({super.key});

  @override
  State<UserStatisticsScreen> createState() => _UserStatisticsScreenState();
}

class _UserStatisticsScreenState extends State<UserStatisticsScreen> {
  static const List<(String, String)> _periods = [
    ('ALL', 'Tất cả'),
    ('7D', '7 ngày'),
    ('30D', '30 ngày'),
    ('THIS_MONTH', 'Tháng này'),
  ];

  final _service = ProfileService();

  bool _isBuyingTab = false;
  String _period = '30D';
  UserStatistics? _stats;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _service.getMyStatistics(period: _period);
      if (!mounted) return;
      setState(() {
        _stats = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Widget _tabs() {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          _tabItem(
            label: 'Bán hàng',
            active: !_isBuyingTab,
            onTap: () => setState(() => _isBuyingTab = false),
          ),
          _tabItem(
            label: 'Mua hàng',
            active: _isBuyingTab,
            onTap: () => setState(() => _isBuyingTab = true),
          ),
        ],
      ),
    );
  }

  Widget _tabItem({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? AppColors.primary : Colors.transparent,
                width: 2.5,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
              color: active ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _periodStrip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (int i = 0; i < _periods.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Material(
                color: _period == _periods[i].$1
                    ? AppColors.primary
                    : AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.pillBorder,
                  side: BorderSide(
                    color: _period == _periods[i].$1
                        ? AppColors.primary
                        : AppColors.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _loading
                      ? null
                      : () {
                          if (_period == _periods[i].$1) return;
                          setState(() => _period = _periods[i].$1);
                          _load();
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 6.5,
                    ),
                    child: Text(
                      _periods[i].$2,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: _period == _periods[i].$1
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _period == _periods[i].$1
                            ? Colors.white
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _heroFinanceCard({
    required String title,
    required String primaryValue,
    required String subtitle,
    required List<(String, String, Color?)> subMetrics,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: AppRadius.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            primaryValue,
            style: AppTheme.tabularStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: AppRadius.innerBorder,
            ),
            child: Column(
              children: [
                for (int i = 0; i < subMetrics.length; i++) ...[
                  if (i > 0) const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          subMetrics[i].$1,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                      ),
                      Text(
                        subMetrics[i].$2,
                        style: AppTheme.tabularStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: subMetrics[i].$3 ?? Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderBreakdownCard(String title, UserOrderPeriodStats orders) {
    return RevoSectionCard(
      title: title,
      icon: Icons.shopping_bag_outlined,
      trailing: StatusBadge(
        label: '${orders.total} đơn',
        tone: StatusTone.info,
        showDot: false,
      ),
      child: Column(
        children: [
          Row(
            children: [
              _statBox(
                label: 'Đang xử lý',
                value: orders.processing,
                tone: StatusTone.info,
              ),
              const SizedBox(width: 8),
              _statBox(
                label: 'Hoàn thành',
                value: orders.completed,
                tone: StatusTone.success,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _statBox(
                label: 'Đã hủy',
                value: orders.canceled,
                tone: StatusTone.danger,
              ),
              const SizedBox(width: 8),
              _statBox(
                label: 'Đã trả hàng',
                value: orders.returned,
                tone: StatusTone.warning,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statBox({
    required String label,
    required int value,
    required StatusTone tone,
  }) {
    final palette = AppColors.paletteFor(tone);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: AppRadius.innerBorder,
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: palette.foreground,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$value',
              style: AppTheme.tabularStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: palette.foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sellingView(UserStatistics stats) {
    final s = stats.selling;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heroFinanceCard(
          title: 'Tiền bán hàng đã quyết toán',
          primaryValue: formatPrice(s.finance.settledPayoutVnd),
          subtitle: 'Theo kỳ đã chọn · Không bao gồm phí giao hàng',
          subMetrics: [
            (
              'Chờ quyết toán (đang giữ)',
              formatPrice(s.finance.pendingPayoutVnd),
              const Color(0xFFFFE5B4),
            ),
            (
              'Tổng giá trị đơn hoàn thành (GMV)',
              formatPrice(s.finance.completedGmvVnd),
              Colors.white,
            ),
            (
              'Tổng phí sàn Revo',
              '−${formatPrice(s.finance.totalPlatformFeeVnd)}',
              const Color(0xFFFFD1CE),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _orderBreakdownCard('Đơn bán trong kỳ', s.orders),
        const SizedBox(height: 12),
        RevoSectionCard(
          title: 'Ảnh chụp tin đăng & yêu cầu hiện tại',
          icon: Icons.storefront_outlined,
          trailing: const StatusBadge(
            label: 'Hiện tại',
            tone: StatusTone.neutral,
            showDot: false,
            fontSize: 10.5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ReceiptRow(
                label: 'Tổng bài đăng (chưa xóa)',
                value: '${s.listings.total}',
              ),
              ReceiptRow(
                label: 'Đang mở bán',
                value: '${s.listings.available}',
                valueColor: AppColors.primary,
              ),
              ReceiptRow(
                label: 'Đang giao dịch',
                value: '${s.listings.inTransaction}',
                valueColor: AppColors.infoText,
              ),
              ReceiptRow(label: 'Đang ẩn', value: '${s.listings.hidden}'),
              ReceiptRow(label: 'Đã đóng / Đã bán', value: '${s.listings.sold}'),
              const ReceiptDivider(),
              ReceiptRow(
                label: 'Yêu cầu mua đang chờ bạn duyệt',
                value: '${s.pendingReceivedRequests}',
                emphasize: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buyingView(UserStatistics stats) {
    final b = stats.buying;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heroFinanceCard(
          title: 'Tổng chi tiêu đơn hoàn thành',
          primaryValue: formatPrice(b.finance.completedSpentVnd),
          subtitle: 'Bao gồm giá sản phẩm và phí giao hàng trong kỳ',
          subMetrics: [
            (
              'Đang được giữ / chờ hoàn tất',
              formatPrice(b.finance.heldAmountVnd),
              const Color(0xFFFFE5B4),
            ),
            (
              'Đã hoàn tiền (hủy / trả hàng)',
              formatPrice(b.finance.refundedAmountVnd),
              Colors.white,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _orderBreakdownCard('Đơn mua trong kỳ', b.orders),
        const SizedBox(height: 12),
        RevoSectionCard(
          title: 'Yêu cầu mua hiện tại',
          icon: Icons.pending_actions_outlined,
          trailing: const StatusBadge(
            label: 'Hiện tại',
            tone: StatusTone.neutral,
            showDot: false,
            fontSize: 10.5,
          ),
          child: ReceiptRow(
            label: 'Yêu cầu mua đã gửi đang chờ duyệt',
            value: '${b.pendingSentRequests}',
            emphasize: true,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final rangeNote = (stats != null && stats.fromAt != null)
        ? 'Kỳ dữ liệu: ${formatTransactionDate(stats.fromAt)} – ${formatTransactionDate(stats.toAt)}'
        : 'Kỳ dữ liệu: Toàn thời gian';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thống kê cá nhân'),
        shape: const Border(),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _tabs(),
            _periodStrip(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null || stats == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.bar_chart_outlined,
                              size: 46,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _error ?? 'Không thể tải thống kê cá nhân.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton(
                              onPressed: _load,
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              rangeNote,
                              style: AppTheme.tabularStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          if (_isBuyingTab)
                            _buyingView(stats)
                          else
                            _sellingView(stats),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
