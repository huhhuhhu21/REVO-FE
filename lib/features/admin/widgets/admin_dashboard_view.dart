import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/receipt_row.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../listing/models/listing_models.dart';
import '../models/admin_statistics.dart';
import '../services/admin_service.dart';

class AdminDashboardView extends StatefulWidget {
  const AdminDashboardView({super.key});

  @override
  State<AdminDashboardView> createState() => AdminDashboardViewState();
}

class AdminDashboardViewState extends State<AdminDashboardView> {
  final _service = AdminService();

  AdminStatistics? _stats;
  bool _loading = false;
  String? _error;
  int _revenueTab = 0; // 0: Đã ghi nhận, 1: Chờ quyết toán, 2: Đã hoàn tiền

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _service.getStatistics();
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

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8, left: 2),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _revenueSegmentBtn(int index, String label) {
    final active = _revenueTab == index;
    return Expanded(
      child: Material(
        color: active ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            if (_revenueTab == index) return;
            setState(() {
              _revenueTab = index;
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _revenueSection(RevenueStats revenue) {
    final recognized = revenue.recognized;
    final pending = revenue.pendingSettlement;
    final refundPending = revenue.refundPending;
    final refunded = revenue.refunded;
    final lateRefund = revenue.latePaymentRefundRequired;

    final rows = switch (_revenueTab) {
      0 => [
        ReceiptRow(
          label: 'Số đơn quyết toán',
          value: '${recognized.orderCount} đơn',
        ),
        ReceiptRow(
          label: 'Tổng giá trị hàng',
          value: formatPrice(recognized.gmvVnd),
        ),
        ReceiptRow(
          label: 'Doanh thu phí sàn',
          value: formatPrice(recognized.platformFeeVnd),
          emphasize: true,
          valueColor: AppColors.primary,
        ),
        ReceiptRow(
          label: 'Phí giao hàng',
          value: formatPrice(recognized.shippingFeeVnd),
        ),
        ReceiptRow(
          label: 'Thực nhận người bán',
          value: formatPrice(recognized.sellerPayoutVnd),
        ),
      ],
      1 => [
        ReceiptRow(
          label: 'Số đơn đang giữ tiền',
          value: '${pending.orderCount} đơn',
        ),
        ReceiptRow(
          label: 'Tổng giá trị hàng',
          value: formatPrice(pending.gmvVnd),
        ),
        ReceiptRow(
          label: 'Phí sàn dự kiến',
          value: formatPrice(pending.estimatedPlatformFeeVnd),
          emphasize: true,
          valueColor: AppColors.warningText,
        ),
        ReceiptRow(
          label: 'Phí giao hàng',
          value: formatPrice(pending.shippingFeeVnd),
        ),
        ReceiptRow(
          label: 'Thực nhận người bán dự kiến',
          value: formatPrice(pending.estimatedSellerPayoutVnd),
        ),
      ],
      _ => [
        ReceiptRow(
          label: 'Đơn chờ hoàn tiền',
          value: '${refundPending.orderCount} đơn',
        ),
        ReceiptRow(
          label: 'Tổng tiền chờ hoàn',
          value: formatPrice(refundPending.refundedAmountVnd),
          valueColor: AppColors.warningText,
        ),
        const ReceiptDivider(verticalPadding: 4),
        ReceiptRow(
          label: 'Số đơn đã hoàn tiền',
          value: '${refunded.orderCount} đơn',
        ),
        ReceiptRow(
          label: 'Tổng tiền đã hoàn',
          value: formatPrice(refunded.refundedAmountVnd),
          emphasize: true,
          valueColor: AppColors.dangerText,
        ),
        if (lateRefund.transactionCount > 0) ...[
          const ReceiptDivider(verticalPadding: 4),
          ReceiptRow(
            label: 'VNPay muộn chờ hoàn · ${lateRefund.transactionCount} giao dịch',
            value: formatPrice(lateRefund.amountVnd),
            valueColor: AppColors.dangerText,
          ),
        ],
      ],
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero Doanh thu sàn
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: AppRadius.cardBorder,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Doanh thu phí sàn đã ghi nhận',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.86),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                formatPrice(recognized.platformFeeVnd),
                style: AppTheme.tabularStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    Text(
                      '${recognized.orderCount} đơn quyết toán',
                      style: AppTheme.tabularStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Tổng giá trị: ${formatPrice(recognized.gmvVnd)}',
                      style: AppTheme.tabularStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Bảng báo cáo tài chính 3 nhóm
        RevoSectionCard(
          title: 'Báo cáo doanh thu sàn',
          icon: Icons.account_balance_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    _revenueSegmentBtn(0, 'Đã ghi nhận'),
                    _revenueSegmentBtn(1, 'Tạm giữ'),
                    _revenueSegmentBtn(2, 'Hoàn tiền'),
                  ],
                ),
              ),
              ...rows,
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpiTile({
    required String title,
    required String value,
    required String subtitle,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTheme.tabularStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(AdminStatistics stats) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _revenueSection(stats.revenue),

        _sectionLabel('Chỉ số vận hành hệ thống'),

        // Lưới KPI 2×2 nhanh
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _kpiTile(
                  title: 'Người dùng',
                  value: '${stats.users.total}',
                  subtitle:
                      '${stats.users.active} hoạt động · ${stats.users.restricted} hạn chế',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _kpiTile(
                  title: 'Bài đăng',
                  value: '${stats.listings.total}',
                  subtitle:
                      '${stats.listings.byStatus.available} bán · ${stats.listings.byStatus.inTransaction} GD · ${stats.listings.byStatus.sold} đã bán',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _kpiTile(
                  title: 'Đơn hàng',
                  value: '${stats.orders.total}',
                  subtitle:
                      '${stats.orders.byGroup.processing} xử lý · ${stats.orders.byGroup.completed} hoàn thành',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _kpiTile(
                  title: 'Đang giữ',
                  value: formatPrice(stats.cod.held.amountVnd),
                  valueColor: AppColors.primary,
                  subtitle:
                      '${stats.cod.held.orderCount} đơn · Đã QT ${stats.cod.settled.orderCount} đơn',
                ),
              ),
            ],
          ),
        ),

        _sectionLabel('Chi tiết dòng tiền & vận hành'),

        RevoSectionCard(
          title: 'Dòng tiền & Tạm giữ',
          icon: Icons.payments_outlined,
          child: Column(
            children: [
              ReceiptRow(
                label: 'Đang tạm giữ · ${stats.cod.held.orderCount} đơn',
                value: formatPrice(stats.cod.held.amountVnd),
              ),
              ReceiptRow(
                label: 'Đã quyết toán · ${stats.cod.settled.orderCount} đơn',
                value: formatPrice(stats.cod.settled.amountVnd),
                emphasize: true,
              ),
              ReceiptRow(
                label:
                    'Chờ hoàn tiền · ${stats.cod.refundPending.orderCount} đơn',
                value: formatPrice(stats.cod.refundPending.amountVnd),
                valueColor: stats.cod.refundPending.orderCount > 0
                    ? AppColors.warningText
                    : null,
              ),
              ReceiptRow(
                label: 'Đã hoàn tiền · ${stats.cod.refunded.orderCount} đơn',
                value: formatPrice(stats.cod.refunded.amountVnd),
                valueColor: AppColors.dangerText,
              ),
              if (stats.revenue.latePaymentRefundRequired.transactionCount >
                  0) ...[
                const ReceiptDivider(verticalPadding: 6),
                ReceiptRow(
                  label:
                      'VNPay muộn chờ hoàn · ${stats.revenue.latePaymentRefundRequired.transactionCount} giao dịch',
                  value: formatPrice(
                    stats.revenue.latePaymentRefundRequired.amountVnd,
                  ),
                  valueColor: AppColors.dangerText,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        RevoSectionCard(
          title: 'Người dùng',
          icon: Icons.people_outline,
          child: Column(
            children: [
              ReceiptRow(
                label: 'Tổng người dùng đã xác minh',
                value: '${stats.users.total}',
                emphasize: true,
              ),
              ReceiptRow(
                label: 'Đang hoạt động',
                value: '${stats.users.active}',
              ),
              ReceiptRow(
                label: 'Đang bị hạn chế',
                value: '${stats.users.restricted}',
                valueColor: stats.users.restricted > 0
                    ? AppColors.dangerText
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        RevoSectionCard(
          title: 'Bài đăng',
          icon: Icons.inventory_2_outlined,
          child: Column(
            children: [
              ReceiptRow(
                label: 'Tổng bài hiện hành',
                value: '${stats.listings.total}',
                emphasize: true,
              ),
              ReceiptRow(
                label: 'Đang bán',
                value: '${stats.listings.byStatus.available}',
              ),
              ReceiptRow(
                label: 'Đang giao dịch',
                value: '${stats.listings.byStatus.inTransaction}',
              ),
              ReceiptRow(
                label: 'Đang ẩn',
                value: '${stats.listings.byStatus.hidden}',
              ),
              ReceiptRow(
                label: 'Đã bán',
                value: '${stats.listings.byStatus.sold}',
              ),
              const ReceiptDivider(verticalPadding: 6),
              ReceiptRow(
                label: 'Bài đã xóa mềm',
                value: '${stats.listings.deletedCount}',
                valueColor: AppColors.textSecondary,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        RevoSectionCard(
          title: 'Đơn hàng',
          icon: Icons.local_shipping_outlined,
          child: Column(
            children: [
              ReceiptRow(
                label: 'Tổng số đơn hàng',
                value: '${stats.orders.total}',
                emphasize: true,
              ),
              ReceiptRow(
                label: 'Đang xử lý',
                value: '${stats.orders.byGroup.processing}',
              ),
              ReceiptRow(
                label: 'Hoàn thành',
                value: '${stats.orders.byGroup.completed}',
              ),
              ReceiptRow(
                label: 'Đã hủy',
                value: '${stats.orders.byGroup.canceled}',
                valueColor: stats.orders.byGroup.canceled > 0
                    ? AppColors.dangerText
                    : null,
              ),
              ReceiptRow(
                label: 'Đã trả hàng',
                value: '${stats.orders.byGroup.returned}',
                valueColor: stats.orders.byGroup.returned > 0
                    ? AppColors.warningText
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;

    if (_loading && stats == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && stats == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: RevoSectionCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.analytics_outlined,
                  size: 48,
                  color: AppColors.textMuted,
                ),
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.dangerText),
                ),
                const SizedBox(height: 14),
                OutlinedButton(onPressed: reload, child: const Text('Thử lại')),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: reload,
      child: stats == null
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: Text(
                      'Chưa có dữ liệu thống kê.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                if (_loading) const LinearProgressIndicator(minHeight: 2),
                if (_error != null)
                  Container(
                    width: double.infinity,
                    color: AppColors.dangerBg,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.dangerText,
                        fontSize: 13,
                      ),
                    ),
                  ),
                Expanded(child: _content(stats)),
              ],
            ),
    );
  }
}
