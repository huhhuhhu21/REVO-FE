import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/status_badge.dart';
import '../../features/listing/models/listing_models.dart';

/// Mức phân tầng uy tín theo tỷ lệ và cỡ mẫu đơn ở từng vai trò.
class ReputationTier {
  final String label;
  final StatusTone tone;

  const ReputationTier({required this.label, required this.tone});
}

/// Ngưỡng phân tầng uy tín theo quy chuẩn người dùng:
/// - Rất uy tín: >= 80% (từ 3 đơn trở lên)
/// - Khá tốt: 60% – 79,9% (từ 3 đơn trở lên)
/// - Cần lưu ý: < 60% (từ 3 đơn trở lên)
/// - Ít lịch sử / Chưa có giao dịch: dưới 3 đơn hoặc chưa giao dịch
const int kMinReputationSampleOrders = 3;
const double kHighReputationThreshold = 80.0;
const double kGoodReputationThreshold = 60.0;

extension SellerReputationStats on SellerReputation {
  int get denominator =>
      completedSalesCount + returnedSalesCount + sellerFaultCanceledCount;
}

extension BuyerReputationStats on BuyerReputation {
  /// Trong Backend, DELIVERY_FAILED đã nằm trong buyerFaultCanceledCount,
  /// nên mẫu số chỉ là completedPurchasesCount + buyerFaultCanceledCount.
  int get denominator => completedPurchasesCount + buyerFaultCanceledCount;
}

String formatReputationRate(double? rate) {
  return rate == null ? '—' : '${rate.toStringAsFixed(1)}%';
}

ReputationTier resolveRoleTier(
  double? rate,
  int denominator, {
  String? roleLabel,
}) {
  if (denominator <= 0 || rate == null) {
    return const ReputationTier(
      label: 'Chưa có giao dịch',
      tone: StatusTone.neutral,
    );
  }
  if (denominator < kMinReputationSampleOrders) {
    return ReputationTier(
      label: roleLabel != null && roleLabel.isNotEmpty
          ? 'Ít lịch sử $roleLabel'
          : 'Ít lịch sử',
      tone: StatusTone.neutral,
    );
  }
  if (rate >= kHighReputationThreshold) {
    return const ReputationTier(label: 'Rất uy tín', tone: StatusTone.success);
  }
  if (rate >= kGoodReputationThreshold) {
    return const ReputationTier(label: 'Khá tốt', tone: StatusTone.warning);
  }
  return const ReputationTier(label: 'Cần lưu ý', tone: StatusTone.danger);
}

/// Nút pill "Cách tính" mở Bottom Sheet giải thích công thức & thang màu uy tín.
class ReputationInfoButton extends StatelessWidget {
  final VoidCallback? onTap;

  const ReputationInfoButton({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      borderRadius: AppRadius.pillBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap ?? () => showReputationInfoSheet(context),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.info_outline,
                size: 14,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom Sheet giải thích công thức tính chỉ số uy tín & thang màu nhận diện.
Future<void> showReputationInfoSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Cách tính Chỉ số uy tín Revo',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _infoBlock(
                title: '1. Tỷ lệ giao thành công (Người bán)',
                formula:
                    'Bán thành công / (Bán thành công + Trả hàng + Hủy do lỗi người bán)',
                note:
                    'Đơn bán thành công chỉ được tính sau khi hoàn thành và đã quyết toán tiền. '
                    'Lỗi người bán gồm: tự hủy trước khi lấy hàng, quá hạn bàn giao hàng, lấy hàng thất bại. ',
                boldNote: 'Không bị trừ',
                noteTail:
                    ' khi người mua hủy đơn, giao hàng thất bại, hoặc đơn bị hủy do quản trị viên xử lý vi phạm.',
              ),
              const SizedBox(height: 10),
              _infoBlock(
                title: '2. Tỷ lệ nhận hàng (Người mua)',
                formula:
                    'Mua thành công / (Mua thành công + Hủy do lỗi người mua)',
                note:
                    'Đơn mua thành công chỉ được tính sau khi hoàn thành và đã quyết toán tiền cho người bán. '
                    'Lỗi người mua gồm: tự hủy trước khi lấy hàng, hủy khi đang vận chuyển, giao hàng thất bại, quá hạn thanh toán VNPay. ',
                boldNote: 'Không bị trừ',
                noteTail:
                    ' khi người bán hủy hoặc lấy hàng thất bại, trả hàng hợp lệ, hoặc đơn bị hủy do quản trị viên xử lý vi phạm.',
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: AppRadius.innerBorder,
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '3. Thang màu nhận diện',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _tierLegendRow(
                      label: 'Rất uy tín',
                      tone: StatusTone.success,
                      rule: '≥ 80% (từ 3 đơn trở lên)',
                    ),
                    const SizedBox(height: 6),
                    _tierLegendRow(
                      label: 'Khá tốt',
                      tone: StatusTone.warning,
                      rule: '60% – 79,9% (từ 3 đơn)',
                    ),
                    const SizedBox(height: 6),
                    _tierLegendRow(
                      label: 'Cần lưu ý',
                      tone: StatusTone.danger,
                      rule: '< 60% (từ 3 đơn)',
                    ),
                    const SizedBox(height: 6),
                    _tierLegendRow(
                      label: 'Ít lịch sử / Mới',
                      tone: StatusTone.neutral,
                      rule: 'Dưới 3 đơn hoặc chưa giao dịch',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Đã hiểu'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Widget _infoBlock({
  required String title,
  required String formula,
  required String note,
  required String boldNote,
  required String noteTail,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: AppRadius.innerBorder,
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          formula,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.primary,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
              height: 1.45,
            ),
            children: [
              TextSpan(text: note),
              TextSpan(
                text: boldNote,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              TextSpan(text: noteTail),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _tierLegendRow({
  required String label,
  required StatusTone tone,
  required String rule,
}) {
  return Row(
    children: [
      StatusBadge(
        label: label,
        tone: tone,
        fontSize: 11,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          rule,
          textAlign: TextAlign.right,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ],
  );
}

/// Dải 2 badge xếp hạng theo vai trò (Bán hàng / Mua hàng), đồng bộ `.rep-role-strip`.
class ReputationRoleStrip extends StatelessWidget {
  final UserReputation reputation;

  const ReputationRoleStrip({super.key, required this.reputation});

  @override
  Widget build(BuildContext context) {
    final sellerTier = resolveRoleTier(
      reputation.seller.fulfillmentRate,
      reputation.seller.denominator,
    );
    final buyerTier = resolveRoleTier(
      reputation.buyer.receiveRate,
      reputation.buyer.denominator,
    );

    return Row(
      children: [
        Expanded(child: _rolePill('Bán hàng', sellerTier)),
        const SizedBox(width: 8),
        Expanded(child: _rolePill('Mua hàng', buyerTier)),
      ],
    );
  }

  Widget _rolePill(String roleLabel, ReputationTier tier) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Text(
            roleLabel,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: StatusBadge(
                label: tier.label,
                tone: tier.tone,
                showDot: false,
                fontSize: 10,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lưới 3 ô chỉ số uy tín phân tầng màu ngữ nghĩa kèm cỡ mẫu, đồng bộ `.rep-grid`.
class ReputationMetricGrid extends StatelessWidget {
  final UserReputation reputation;
  final bool showTopDivider;

  const ReputationMetricGrid({
    super.key,
    required this.reputation,
    this.showTopDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final seller = reputation.seller;
    final buyer = reputation.buyer;
    final sellerDenom = seller.denominator;
    final buyerDenom = buyer.denominator;
    final sellerTier = resolveRoleTier(
      seller.fulfillmentRate,
      sellerDenom,
      roleLabel: 'bán',
    );
    final buyerTier = resolveRoleTier(
      buyer.receiveRate,
      buyerDenom,
      roleLabel: 'mua',
    );

    final grid = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MetricCell(
            value: formatReputationRate(seller.fulfillmentRate),
            label: 'Giao thành công',
            sample: '($sellerDenom đơn bán)',
            tone: sellerTier.tone,
          ),
          const SizedBox(width: 8),
          _MetricCell(
            value: formatReputationRate(buyer.receiveRate),
            label: 'Tỷ lệ nhận hàng',
            sample: '($buyerDenom đơn mua)',
            tone: buyerTier.tone,
          ),
          const SizedBox(width: 8),
          _MetricCell(
            value: '${reputation.totalCompletedOrders}',
            label: 'Đơn hoàn thành',
            sample:
                '(${seller.completedSalesCount} bán · ${buyer.completedPurchasesCount} mua)',
          ),
        ],
      ),
    );

    if (!showTopDivider) return grid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Divider(height: 1),
        ),
        grid,
      ],
    );
  }
}

class _MetricCell extends StatelessWidget {
  final String value;
  final String label;
  final String sample;
  final StatusTone? tone;

  const _MetricCell({
    required this.value,
    required this.label,
    required this.sample,
    this.tone,
  });

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color border;
    final Color valueColor;

    switch (tone) {
      case StatusTone.success:
        bg = AppColors.successBg;
        border = AppColors.successBorder;
        valueColor = AppColors.successText;
      case StatusTone.warning:
        bg = AppColors.warningBg;
        border = AppColors.warningBorder;
        valueColor = AppColors.warningText;
      case StatusTone.danger:
        bg = AppColors.dangerBg;
        border = AppColors.dangerBorder;
        valueColor = AppColors.dangerText;
      case StatusTone.neutral:
        bg = AppColors.surfaceAlt;
        border = AppColors.border;
        valueColor = AppColors.textMuted;
      case StatusTone.info:
        bg = AppColors.infoBg;
        border = AppColors.infoBorder;
        valueColor = AppColors.infoText;
      case null:
        bg = AppColors.background;
        border = AppColors.border;
        valueColor = AppColors.textPrimary;
    }

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: AppRadius.innerBorder,
          border: Border.all(color: border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabularStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: valueColor,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sample,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabularStyle(
                fontSize: 10,
                color: AppColors.textMuted,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hàng thẻ đếm nhỏ của người bán trên màn Chi tiết sản phẩm (`.rep-mini-row`).
class SellerReputationMiniRow extends StatelessWidget {
  final SellerReputation seller;

  const SellerReputationMiniRow({super.key, required this.seller});

  @override
  Widget build(BuildContext context) {
    if (seller.denominator <= 0) return const SizedBox.shrink();

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _miniPill(
          count: seller.completedSalesCount,
          label: 'bán thành công',
          tone: null,
        ),
        _miniPill(
          count: seller.returnedSalesCount,
          label: 'trả hàng',
          tone: seller.returnedSalesCount >= 2
              ? StatusTone.danger
              : seller.returnedSalesCount > 0
              ? StatusTone.warning
              : null,
        ),
        _miniPill(
          count: seller.sellerFaultCanceledCount,
          label: 'hủy do bán',
          tone: seller.sellerFaultCanceledCount >= 2
              ? StatusTone.danger
              : seller.sellerFaultCanceledCount > 0
              ? StatusTone.warning
              : null,
        ),
      ],
    );
  }

  Widget _miniPill({
    required int count,
    required String label,
    required StatusTone? tone,
  }) {
    final palette = tone == null ? null : AppColors.paletteFor(tone);
    final bg = palette?.background ?? AppColors.surfaceAlt;
    final border = palette?.border ?? AppColors.border;
    final fg = palette?.foreground ?? AppColors.textSecondary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.badgeBorder,
        border: Border.all(color: border),
      ),
      child: Text.rich(
        TextSpan(
          style: AppTheme.tabularStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
          children: [
            TextSpan(
              text: '$count ',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            TextSpan(text: label),
          ],
        ),
      ),
    );
  }
}

/// Hộp cảnh báo / ghi chú ngữ nghĩa cho khối uy tín (`.rep-alert`).
class ReputationAlertBanner extends StatelessWidget {
  final StatusTone tone;
  final IconData icon;
  final String? boldPrefix;
  final String message;

  const ReputationAlertBanner({
    super.key,
    required this.tone,
    required this.icon,
    required this.message,
    this.boldPrefix,
  });

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color border;
    final Color fg;

    if (tone == StatusTone.neutral) {
      bg = AppColors.surfaceAlt;
      border = AppColors.border;
      fg = AppColors.textSecondary;
    } else {
      final palette = AppColors.paletteFor(tone);
      bg = palette.background;
      border = palette.border;
      fg = palette.foreground;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: fg),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: boldPrefix == null
                ? Text(
                    message,
                    style: TextStyle(fontSize: 11.5, color: fg, height: 1.45),
                  )
                : Text.rich(
                    TextSpan(
                      style: TextStyle(fontSize: 11.5, color: fg, height: 1.45),
                      children: [
                        TextSpan(
                          text: boldPrefix,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: message),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Khối thống kê chi tiết đủ 2 vai trò Người bán & Người mua (`.rep-detail-box`).
class ReputationRoleDetailBox extends StatelessWidget {
  final UserReputation reputation;

  const ReputationRoleDetailBox({super.key, required this.reputation});

  @override
  Widget build(BuildContext context) {
    final seller = reputation.seller;
    final buyer = reputation.buyer;
    final buyerFaultText =
        '${buyer.buyerFaultCanceledCount} đơn'
        '${buyer.deliveryFailedCount > 0 ? ' (gồm ${buyer.deliveryFailedCount} giao thất bại)' : ''}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: AppRadius.innerBorder,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _head(Icons.storefront_outlined, 'Vai trò Người bán'),
          _line('Bán thành công', '${seller.completedSalesCount} đơn'),
          _line(
            'Trả hàng',
            '${seller.returnedSalesCount} đơn',
            valueColor: seller.returnedSalesCount > 0
                ? AppColors.warningText
                : AppColors.textPrimary,
          ),
          _line(
            'Hủy do lỗi người bán',
            '${seller.sellerFaultCanceledCount} đơn',
            valueColor: seller.sellerFaultCanceledCount > 0
                ? AppColors.dangerText
                : AppColors.textPrimary,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          _head(Icons.shopping_bag_outlined, 'Vai trò Người mua'),
          _line('Mua thành công', '${buyer.completedPurchasesCount} đơn'),
          _line(
            'Hủy do lỗi người mua',
            buyerFaultText,
            valueColor: buyer.buyerFaultCanceledCount > 0
                ? AppColors.dangerText
                : AppColors.textPrimary,
          ),
        ],
      ),
    );
  }

  Widget _head(IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: 5),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(
    String label,
    String value, {
    Color valueColor = AppColors.textPrimary,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTheme.tabularStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dải tóm tắt uy tín người mua hiển thị trên thẻ Yêu cầu mua Đã nhận (`.buyer-rep-strip`).
class BuyerReputationStrip extends StatelessWidget {
  final UserReputation reputation;

  const BuyerReputationStrip({super.key, required this.reputation});

  @override
  Widget build(BuildContext context) {
    final buyer = reputation.buyer;
    final denom = buyer.denominator;
    final tier = resolveRoleTier(buyer.receiveRate, denom, roleLabel: 'mua');
    final isRisk = tier.tone == StatusTone.danger;
    final palette = AppColors.paletteFor(tier.tone);
    final failNote = buyer.deliveryFailedCount > 0
        ? ' (${buyer.deliveryFailedCount} giao thất bại)'
        : ' · $denom đơn mua';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(
            isRisk ? Icons.warning_amber_rounded : Icons.verified_user_outlined,
            size: 15,
            color: palette.foreground,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${isRisk ? 'Cần lưu ý · ' : ''}Nhận hàng ${formatReputationRate(buyer.receiveRate)}$failNote',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabularStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: palette.foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
