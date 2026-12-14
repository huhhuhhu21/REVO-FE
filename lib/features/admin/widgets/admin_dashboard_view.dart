import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../listing/models/listing_models.dart';
import '../models/admin_statistics.dart';
import '../services/admin_service.dart';

class AdminDashboardView extends StatefulWidget {
  const AdminDashboardView({super.key});

  @override
  State<AdminDashboardView> createState() => AdminDashboardViewState();
}

class AdminDashboardViewState extends State<AdminDashboardView> {
  static const _primaryColor = Color(0xFF17664E);

  final _service = AdminService();

  AdminStatistics? _stats;
  bool _loading = false;
  String? _error;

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

  Widget _sectionHeading(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: _primaryColor, size: 22),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _metricRow(
    String label,
    String value, {
    bool highlight = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: TextStyle(
                color: highlight ? null : const Color(0xFF66756B),
                fontWeight: highlight ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
                fontSize: highlight ? 16 : 14,
                color: valueColor ?? (highlight ? _primaryColor : null),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({
    String? title,
    String? badge,
    Color? badgeColor,
    Color? badgeTextColor,
    required List<Widget> children,
  }) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor ?? const Color(0xFFE9F2E9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: badgeTextColor ?? _primaryColor,
                        ),
                      ),
                    ),
                ],
              ),
              const Divider(height: 20),
            ],
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _revenueSection(RevenueStats revenue) {
    final recognized = revenue.recognized;
    final pending = revenue.pendingSettlement;
    final refunded = revenue.refunded;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _primaryColor,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Doanh thu phí sàn đã ghi nhận (SETTLED)',
                style: TextStyle(color: Color(0xFFDCEDE1), fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                formatPrice(recognized.platformFeeVnd),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  Text(
                    'Đơn quyết toán: ${recognized.orderCount}',
                    style: const TextStyle(color: Colors.white),
                  ),
                  Text(
                    'GMV: ${formatPrice(recognized.gmvVnd)}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _card(
          title: 'Đã ghi nhận',
          badge: 'SETTLED',
          children: [
            _metricRow('Số đơn quyết toán', '${recognized.orderCount}'),
            _metricRow(
              'Tổng giá trị hàng (GMV)',
              formatPrice(recognized.gmvVnd),
            ),
            _metricRow(
              'Doanh thu phí sàn',
              formatPrice(recognized.platformFeeVnd),
              highlight: true,
            ),
            _metricRow('Phí giao hàng', formatPrice(recognized.shippingFeeVnd)),
            _metricRow(
              'Thực nhận người bán',
              formatPrice(recognized.sellerPayoutVnd),
            ),
          ],
        ),
        _card(
          title: 'Chờ quyết toán',
          badge: 'HELD',
          badgeColor: const Color(0xFFFFF3E0),
          badgeTextColor: const Color(0xFF946200),
          children: [
            _metricRow('Số đơn đang giữ tiền', '${pending.orderCount}'),
            _metricRow('Tổng giá trị hàng (GMV)', formatPrice(pending.gmvVnd)),
            _metricRow(
              'Phí sàn dự kiến',
              formatPrice(pending.estimatedPlatformFeeVnd),
              highlight: true,
              valueColor: const Color(0xFF946200),
            ),
            _metricRow('Phí giao hàng', formatPrice(pending.shippingFeeVnd)),
            _metricRow(
              'Thực nhận người bán dự kiến',
              formatPrice(pending.estimatedSellerPayoutVnd),
            ),
          ],
        ),
        _card(
          title: 'Đã hoàn tiền',
          badge: 'REFUNDED',
          badgeColor: const Color(0xFFFFE8E8),
          badgeTextColor: const Color(0xFFB3261E),
          children: [
            _metricRow('Số đơn hoàn tiền', '${refunded.orderCount}'),
            _metricRow(
              'Tổng tiền đã hoàn',
              formatPrice(refunded.refundedAmountVnd),
              highlight: true,
              valueColor: const Color(0xFFB3261E),
            ),
          ],
        ),
      ],
    );
  }

  Widget _content(AdminStatistics stats) {
    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const Text(
          'Tổng quan toàn thời gian',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        _revenueSection(stats.revenue),
        _sectionHeading('Dòng tiền COD / Tạm giữ', Icons.payments_outlined),
        _card(
          children: [
            _metricRow(
              'Đang giữ (HELD · ${stats.cod.held.orderCount} đơn)',
              formatPrice(stats.cod.held.amountVnd),
            ),
            _metricRow(
              'Đã quyết toán (SETTLED · ${stats.cod.settled.orderCount} đơn)',
              formatPrice(stats.cod.settled.amountVnd),
              highlight: true,
            ),
            _metricRow(
              'Đã hoàn tiền (REFUNDED · ${stats.cod.refunded.orderCount} đơn)',
              formatPrice(stats.cod.refunded.amountVnd),
              valueColor: const Color(0xFFB3261E),
            ),
          ],
        ),
        _sectionHeading('Người dùng', Icons.people_outline),
        _card(
          children: [
            _metricRow(
              'Tổng người dùng đã xác minh',
              '${stats.users.total}',
              highlight: true,
            ),
            _metricRow('Đang hoạt động', '${stats.users.active}'),
            _metricRow(
              'Đang bị hạn chế',
              '${stats.users.restricted}',
              valueColor: stats.users.restricted > 0
                  ? const Color(0xFFB3261E)
                  : null,
            ),
          ],
        ),
        _sectionHeading('Bài đăng', Icons.inventory_2_outlined),
        _card(
          children: [
            _metricRow(
              'Tổng bài hiện hành',
              '${stats.listings.total}',
              highlight: true,
            ),
            _metricRow('Đang bán', '${stats.listings.byStatus.available}'),
            _metricRow(
              'Đang giao dịch',
              '${stats.listings.byStatus.inTransaction}',
            ),
            _metricRow('Đang ẩn', '${stats.listings.byStatus.hidden}'),
            _metricRow('Đã bán', '${stats.listings.byStatus.sold}'),
            const Divider(),
            _metricRow('Bài đã xóa mềm', '${stats.listings.deletedCount}'),
          ],
        ),
        _sectionHeading('Đơn hàng', Icons.local_shipping_outlined),
        _card(
          children: [
            _metricRow(
              'Tổng số đơn hàng',
              '${stats.orders.total}',
              highlight: true,
            ),
            _metricRow('Đang xử lý', '${stats.orders.byGroup.processing}'),
            _metricRow('Hoàn thành', '${stats.orders.byGroup.completed}'),
            _metricRow('Đã hủy', '${stats.orders.byGroup.canceled}'),
            _metricRow('Đã trả hàng', '${stats.orders.byGroup.returned}'),
          ],
        ),
        const SizedBox(height: 16),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.analytics_outlined,
                size: 56,
                color: Colors.grey,
              ),
              const SizedBox(height: 16),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFB3261E)),
              ),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: reload, child: const Text('Thử lại')),
            ],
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
                  child: Center(child: Text('Chưa có dữ liệu thống kê.')),
                ),
              ],
            )
          : Column(
              children: [
                if (_loading) const LinearProgressIndicator(),
                if (_error != null)
                  Container(
                    width: double.infinity,
                    color: const Color(0xFFFFE8E8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Color(0xFFB3261E)),
                    ),
                  ),
                Expanded(child: _content(stats)),
              ],
            ),
    );
  }
}
