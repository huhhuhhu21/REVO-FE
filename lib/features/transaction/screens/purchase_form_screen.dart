import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/thousands_dot_formatter.dart';
import '../../../core/widgets/receipt_row.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/widgets/listing_card.dart';
import '../../location/models/location_models.dart';
import '../../location/services/location_service.dart';
import '../../location/widgets/ward_picker_field.dart';
import '../../profile/services/profile_service.dart';
import '../models/transaction_models.dart';
import '../services/transaction_service.dart';

/// Kết quả khi gửi `C01 POST /purchase-requests`.
/// - Nếu mua ngay `ONLINE` đúng giá: `orderId != null` → mở thẳng Chi tiết đơn hàng (`PENDING_PAYMENT` 15 phút).
/// - Nếu trả giá `ONLINE` hoặc `COD`: `orderId == null` → mở Chi tiết yêu cầu mua (`PENDING`).
class PurchaseSubmitResult {
  final int requestId;
  final int? orderId;

  const PurchaseSubmitResult({required this.requestId, this.orderId});
}

class PurchaseFormScreen extends StatefulWidget {
  final Listing listing;

  const PurchaseFormScreen({super.key, required this.listing});

  @override
  State<PurchaseFormScreen> createState() => _PurchaseFormScreenState();
}

class _PurchaseFormScreenState extends State<PurchaseFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _service = TransactionService();
  final _profileService = ProfileService();
  final _locationService = LocationService();

  final _price = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();

  List<ServiceWard> _wards = [];
  String? _selectedWard;
  String _paymentMethod = 'ONLINE';

  ShippingFeeQuote? _shippingQuote;
  bool _quotingShipping = false;
  String? _shippingError;
  int _quoteSeq = 0;

  bool _loading = true;
  bool _busy = false;
  bool _ready = false;
  bool _uncertain = false;

  String? _error;

  bool get _allowNegotiation => widget.listing.allowNegotiation;

  int get _listedPrice => widget.listing.listedPrice;

  @override
  void initState() {
    super.initState();
    _price.text = ThousandsDotInputFormatter.formatInt(_listedPrice);
    _price.addListener(_onPriceChanged);
    _loadProfile();
  }

  @override
  void dispose() {
    _price.removeListener(_onPriceChanged);
    _price.dispose();
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _note.dispose();
    super.dispose();
  }

  void _onPriceChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  int? _parsePriceInput(String? text) => ThousandsDotInputFormatter.parse(text);

  int? get _effectivePrice {
    if (!_allowNegotiation) return _listedPrice;
    final parsed = _parsePriceInput(_price.text);
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  bool get _exceedsListedPrice {
    if (!_allowNegotiation) return false;
    final parsed = _parsePriceInput(_price.text);
    return parsed != null && parsed > _listedPrice;
  }

  bool get _isPriceValid => _effectivePrice != null && !_exceedsListedPrice;

  bool get _isInstantOnline =>
      _paymentMethod == 'ONLINE' &&
      _isPriceValid &&
      _effectivePrice == _listedPrice;

  bool get _isNegotiateOnline =>
      _paymentMethod == 'ONLINE' &&
      _isPriceValid &&
      _effectivePrice! < _listedPrice;

  int? get _totalAmount {
    if (!_isPriceValid) return null;
    final quote = _shippingQuote;
    if (quote == null) return null;
    return _effectivePrice! + quote.shippingFee;
  }

  String get _appBarTitle => _isInstantOnline ? 'Đặt mua ngay' : 'Yêu cầu mua';

  String get _ctaLabel {
    if (_isInstantOnline) return 'Mua ngay · VNPay';
    if (_isNegotiateOnline) return 'Gửi đề xuất giá';
    return 'Gửi yêu cầu mua';
  }

  Future<void> _quoteShippingFee(String ward) async {
    final normalized = ward.trim();
    if (normalized.isEmpty) {
      setState(() {
        _shippingQuote = null;
        _shippingError = null;
        _quotingShipping = false;
      });
      return;
    }

    final seq = ++_quoteSeq;

    setState(() {
      _quotingShipping = true;
      _shippingError = null;
      _shippingQuote = null;
    });

    try {
      final quote = await _locationService.quoteShippingFee(
        listingId: widget.listing.id,
        deliveryWard: normalized,
      );

      if (!mounted || seq != _quoteSeq) return;

      setState(() {
        _shippingQuote = quote;
      });
    } catch (e) {
      if (!mounted || seq != _quoteSeq) return;

      setState(() {
        _shippingError = ApiError.message(e);
      });
    } finally {
      if (mounted && seq == _quoteSeq) {
        setState(() {
          _quotingShipping = false;
        });
      }
    }
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
      _ready = false;
      _error = null;
    });

    try {
      final profile = await _profileService.getMyProfile();

      if (!mounted) return;

      if (profile.isAdmin || profile.status != 'ACTIVE') {
        setState(() {
          _error = 'Tài khoản không đủ quyền gửi yêu cầu mua.';
        });
        return;
      }

      if (!profile.emailVerified) {
        setState(() {
          _error = 'Bạn cần xác minh email.';
        });
        return;
      }

      if (!profile.phoneVerified || !profile.hasPhone) {
        setState(() {
          _error =
              'Vui lòng xác minh số điện thoại bằng mã OTP trong mục Tài khoản trước khi đặt mua.';
        });
        return;
      }

      if (!profile.hasDeliveryAddress) {
        setState(() {
          _error =
              'Vui lòng cập nhật địa chỉ nhận hàng tại TP.HCM trong mục Tài khoản trước khi đặt mua.';
        });
        return;
      }

      List<ServiceWard> wards = [];
      try {
        final wardList = await _locationService.getWards();
        wards = wardList.items;
      } catch (_) {
        // Cho phép tải lại danh sách phường/xã khi mở bộ chọn.
      }

      if (!mounted) return;

      String? matchedWard;
      final profileWard = profile.ward?.trim();
      if (profileWard != null && profileWard.isNotEmpty) {
        final matched = wards.where(
          (w) => w.name.toLowerCase() == profileWard.toLowerCase(),
        );
        if (matched.isNotEmpty) {
          matchedWard = matched.first.name;
        }
      }

      setState(() {
        _wards = wards;
        _name.text = profile.fullName;
        _phone.text = profile.phone ?? '';
        _selectedWard = matchedWard;
        _address.text = profile.addressLine ?? '';
        _ready = true;
      });

      if (matchedWard != null) {
        await _quoteShippingFee(matchedWard);
      }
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

  Future<void> _submit() async {
    if (_busy || _uncertain || !_isPriceValid) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    final offeredPrice = _effectivePrice!;
    final shippingFee = _shippingQuote?.shippingFee;
    final totalAmount = shippingFee == null ? null : offeredPrice + shippingFee;

    final summaryLines = [
      '${_allowNegotiation ? 'Giá đề xuất' : 'Giá sản phẩm'}: ${formatPrice(offeredPrice)}',
      if (shippingFee != null) 'Phí giao hàng: ${formatPrice(shippingFee)}',
      if (totalAmount != null) 'Tổng thanh toán: ${formatPrice(totalAmount)}',
      'Phương thức: ${paymentMethodLabel(_paymentMethod)}',
      if (_isInstantOnline)
        '\nĐơn hàng sẽ được tạo ngay lập tức với thời hạn thanh toán VNPay 15 phút.'
      else if (_isNegotiateOnline)
        '\nYêu cầu trả giá sẽ chờ người bán duyệt. Sau khi duyệt, bạn có 12 giờ để thanh toán VNPay.'
      else
        '\nYêu cầu mua COD sẽ gửi đến người bán xác nhận trước khi tạo đơn hàng.',
    ];

    final confirmed = await showConfirmDialog(
      context,
      title: _isInstantOnline ? 'Xác nhận mua ngay VNPay?' : 'Gửi yêu cầu mua?',
      message: summaryLines.join('\n'),
      cancelText: 'Quay lại',
      confirmText: _isInstantOnline ? 'Mua ngay' : 'Gửi yêu cầu',
    );

    if (!confirmed || !mounted || _busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await _service.createPurchaseRequest({
        'listingId': widget.listing.id,
        'offeredPrice': offeredPrice,
        'paymentMethod': _paymentMethod,
        'recipientName': _name.text.trim(),
        'recipientPhone': _phone.text.trim(),
        'deliveryProvince': kHcmProvince,
        'deliveryWard': _selectedWard!.trim(),
        'deliveryAddressLine': _address.text.trim(),
        'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      });

      if (!mounted) return;

      final instantOrderId = result.status == 'ACCEPTED'
          ? result.orderId
          : null;

      Navigator.pop(
        context,
        PurchaseSubmitResult(requestId: result.id, orderId: instantOrderId),
      );
    } catch (e) {
      if (!mounted) return;

      final code = ApiError.code(e);

      setState(() {
        _uncertain = code == null;

        _error = _uncertain
            ? 'Chưa xác định được kết quả gửi yêu cầu. '
                  'Hãy kiểm tra mục Giao dịch trước khi gửi lại.'
            : ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _field({
    required String label,
    required String hint,
    required TextEditingController controller,
    required int maxLength,
    TextInputType? keyboard,
    int maxLines = 1,
    bool requiredField = true,
    double bottomSpacing = 14,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          TextFormField(
            controller: controller,
            enabled: !_busy && !_uncertain,
            maxLength: maxLength,
            maxLines: maxLines,
            keyboardType: keyboard,
            decoration: InputDecoration(
              hintText: hint,
              counterText: '',
              alignLabelWithHint: maxLines > 1,
            ),
            validator:
                validator ??
                (value) {
                  if (requiredField && (value?.trim().isEmpty ?? true)) {
                    return 'Vui lòng nhập $label.';
                  }
                  return null;
                },
          ),
        ],
      ),
    );
  }

  Widget _paymentOptionCard({
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool disabled,
  }) {
    final selected = _paymentMethod == value;

    return Material(
      color: selected ? AppColors.primarySoft : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.innerBorder,
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled
            ? null
            : () {
                setState(() {
                  _paymentMethod = value;
                });
              },
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      icon,
                      size: 18,
                      color: selected ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
              if (selected)
                const Positioned(
                  right: 0,
                  top: 0,
                  child: Icon(
                    Icons.check_circle,
                    size: 18,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _flowBanner() {
    final ({Color bg, Color border, Color fg, IconData icon, String text}) cfg;

    if (_paymentMethod == 'COD') {
      cfg = (
        bg: AppColors.neutralBg,
        border: AppColors.neutralBorder,
        fg: AppColors.neutralText,
        icon: Icons.local_shipping_outlined,
        text:
            'Yêu cầu mua COD sẽ gửi đến người bán xác nhận trước khi tạo đơn hàng.',
      );
    } else if (_isInstantOnline) {
      cfg = (
        bg: AppColors.primarySoft,
        border: AppColors.successBorder,
        fg: AppColors.primary,
        icon: Icons.bolt,
        text:
            'Mua đúng giá qua VNPay: chốt đơn ngay lập tức, hoàn tất thanh toán trong 15 phút.',
      );
    } else {
      cfg = (
        bg: AppColors.infoBg,
        border: AppColors.infoBorder,
        fg: AppColors.infoText,
        icon: Icons.schedule_outlined,
        text:
            'Trả giá qua VNPay: gửi chờ người bán duyệt. Sau khi duyệt, bạn có 12 giờ để thanh toán.',
      );
    }

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: cfg.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cfg.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(cfg.icon, size: 17, color: cfg.fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              cfg.text,
              style: TextStyle(
                fontSize: 12,
                color: cfg.fg,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _costSummaryCard() {
    final effPrice = _isPriceValid ? _effectivePrice : null;
    final quote = _shippingQuote;
    final totalAmount = _totalAmount;
    final isOnline = _paymentMethod == 'ONLINE';

    return RevoSectionCard(
      title: 'Tóm tắt chi phí',
      icon: Icons.receipt_long_outlined,
      accentTop: true,
      trailing: StatusBadge(
        label: isOnline ? 'VNPay' : 'COD',
        tone: isOnline ? StatusTone.info : StatusTone.neutral,
        showDot: false,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReceiptRow(
            label: _allowNegotiation ? 'Giá đề xuất' : 'Giá sản phẩm',
            value: effPrice == null ? '—' : formatPrice(effPrice),
            valueColor: effPrice == null ? AppColors.textMuted : null,
          ),
          if (_selectedWard == null || _selectedWard!.isEmpty)
            const ReceiptRow(
              label: 'Phí giao hàng',
              value: 'Chọn phường / xã',
              valueColor: AppColors.textMuted,
            )
          else if (_quotingShipping)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 9),
                  Text(
                    'Đang tính phí giao hàng...',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else if (_shippingError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _shippingError!,
                    style: const TextStyle(
                      color: AppColors.dangerText,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _busy || _uncertain
                        ? null
                        : () => _quoteShippingFee(_selectedWard!),
                    child: const Text('Tính lại phí giao hàng'),
                  ),
                ],
              ),
            )
          else if (quote != null)
            ReceiptRow(
              label: 'Phí giao hàng',
              subtitle:
                  '${quote.fromWard} → ${quote.toWard} (${quote.routeLabel})',
              value: formatPrice(quote.shippingFee),
            ),
          const ReceiptDivider(),
          ReceiptRow(
            label: 'Tổng thanh toán',
            value: totalAmount == null ? '—' : formatPrice(totalAmount),
            emphasize: true,
          ),
        ],
      ),
    );
  }

  Widget _editor() {
    final disabled = _busy || _uncertain;
    final listing = widget.listing;
    final matchesListedPrice = _effectivePrice == _listedPrice;
    final vnpaySubtitle = _effectivePrice == _listedPrice
        ? 'Chốt đơn ngay · Hạn 15 phút'
        : 'Chờ duyệt · Hạn 12 giờ';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Tóm tắt sản phẩm
            RevoSectionCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: AppRadius.innerBorder,
                    child: SizedBox(
                      width: 58,
                      height: 58,
                      child: ListingPhoto(url: listing.coverUrl),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          listing.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              formatPrice(listing.listedPrice),
                              style: AppTheme.tabularStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                            if (!_allowNegotiation)
                              const StatusBadge(
                                label: 'Giá cố định',
                                tone: StatusTone.neutral,
                                showDot: false,
                                fontSize: 10,
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Gửi từ: ${listing.ward}, TP.HCM',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Giá đề xuất (khóa nếu allowNegotiation == false, chặn vượt listedPrice)
            RevoSectionCard(
              title: _allowNegotiation
                  ? 'Giá đề xuất của bạn'
                  : 'Giá mua sản phẩm',
              icon: Icons.sell_outlined,
              trailing: _allowNegotiation
                  ? Material(
                      color: matchesListedPrice
                          ? AppColors.primary
                          : AppColors.primarySoft,
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.pillBorder,
                        side: BorderSide(
                          color: matchesListedPrice
                              ? AppColors.primary
                              : AppColors.successBorder,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: disabled
                            ? null
                            : () {
                                final formatted =
                                    ThousandsDotInputFormatter.formatInt(
                                      _listedPrice,
                                    );
                                _price.text = formatted;
                                _price.selection = TextSelection.collapsed(
                                  offset: _price.text.length,
                                );
                              },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Text(
                            'Đúng giá niêm yết',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: matchesListedPrice
                                  ? Colors.white
                                  : AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                    )
                  : const StatusBadge(
                      label: 'Không trả giá',
                      tone: StatusTone.neutral,
                      showDot: false,
                      fontSize: 10.5,
                    ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_allowNegotiation)
                    InputDecorator(
                      decoration: const InputDecoration(
                        fillColor: AppColors.lockedFill,
                        suffixIcon: Icon(Icons.lock_outline, size: 18),
                      ),
                      child: Text(
                        formatPrice(_listedPrice),
                        style: AppTheme.tabularStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    )
                  else
                    TextFormField(
                      controller: _price,
                      enabled: !disabled,
                      maxLength: 23,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsDotInputFormatter()],
                      style: AppTheme.tabularStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Nhập số tiền mong muốn...',
                        suffixText: 'đ',
                        suffixStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                        counterText: '',
                      ),
                      validator: (value) {
                        final price = _parsePriceInput(value);
                        if (price == null || price <= 0) {
                          return 'Vui lòng nhập giá hợp lệ.';
                        }
                        if (price > _listedPrice) {
                          return 'Giá đề xuất không được vượt quá giá niêm yết (${formatPrice(_listedPrice)}).';
                        }
                        return null;
                      },
                    ),
                  const SizedBox(height: 7),
                  if (_exceedsListedPrice)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 15,
                          color: AppColors.dangerText,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'Giá đề xuất không được cao hơn giá niêm yết (${formatPrice(_listedPrice)}).',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.dangerText,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      _allowNegotiation
                          ? 'Nhập đúng giá niêm yết để mua ngay qua VNPay, hoặc đề xuất giá thấp hơn.'
                          : 'Người bán chỉ chấp nhận mua đúng giá niêm yết.',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Phương thức thanh toán + Banner 3 luồng đồng bộ tức thời
            RevoSectionCard(
              title: 'Phương thức thanh toán',
              icon: Icons.payments_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _paymentOptionCard(
                            value: 'ONLINE',
                            icon: Icons.account_balance_wallet_outlined,
                            title: 'VNPay',
                            subtitle: vnpaySubtitle,
                            disabled: disabled,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _paymentOptionCard(
                            value: 'COD',
                            icon: Icons.payments_outlined,
                            title: 'COD',
                            subtitle: 'Trả khi nhận · Chờ duyệt',
                            disabled: disabled,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _flowBanner(),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Địa chỉ nhận hàng TP.HCM (WardPickerBottomSheet có hiển thị phí giao từ L02)
            RevoSectionCard(
              title: 'Địa chỉ nhận hàng',
              icon: Icons.location_on_outlined,
              trailing: const StatusBadge(
                label: 'TP.HCM',
                tone: StatusTone.success,
                showDot: false,
                fontSize: 10.5,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel('Phường / Xã nhận hàng (TP.HCM)'),
                  WardPickerField(
                    value: _selectedWard,
                    wards: _wards.isEmpty ? null : _wards,
                    fromWard: listing.ward,
                    currentQuote: _shippingQuote,
                    label: 'Phường / Xã',
                    hintText: 'Chọn phường / xã nhận hàng (TP.HCM)',
                    enabled: !disabled,
                    onChanged: (ward) {
                      setState(() {
                        _selectedWard = ward;
                      });
                      if (ward != null && ward.trim().isNotEmpty) {
                        _quoteShippingFee(ward);
                      }
                    },
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Vui lòng chọn Phường / Xã.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _field(
                    label: 'Số nhà, tên đường',
                    hint: 'Nhập địa chỉ nhận hàng',
                    controller: _address,
                    maxLength: 255,
                  ),
                  _field(
                    label: 'Họ tên người nhận',
                    hint: 'Nhập họ tên',
                    controller: _name,
                    maxLength: 120,
                  ),
                  _field(
                    label: 'Số điện thoại nhận hàng',
                    hint: 'VD: 0908456789',
                    controller: _phone,
                    maxLength: 20,
                    keyboard: TextInputType.phone,
                    validator: (value) {
                      final phone = value?.trim() ?? '';
                      final valid = RegExp(
                        r'^(0\d{9}|\+84\d{9})$',
                      ).hasMatch(phone);
                      return valid ? null : 'Số điện thoại không hợp lệ.';
                    },
                  ),
                  _field(
                    label: 'Ghi chú (không bắt buộc)',
                    hint: 'Lời nhắn cho người bán hoặc giao nhận...',
                    controller: _note,
                    maxLength: 2000,
                    maxLines: 3,
                    requiredField: false,
                    bottomSpacing: 0,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            _costSummaryCard(),

            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.dangerBg,
                  borderRadius: AppRadius.innerBorder,
                  border: Border.all(color: AppColors.dangerBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 18,
                      color: AppColors.dangerText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.dangerText,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _busy || _uncertain || !_isPriceValid;
    final total = _totalAmount;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(_appBarTitle)),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : !_ready
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: RevoSectionCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.info_outline,
                            size: 48,
                            color: AppColors.warningText,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error ?? 'Không thể gửi yêu cầu.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textSecondary,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: _loadProfile,
                            child: const Text('Kiểm tra lại'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : _editor(),
        ),
        bottomNavigationBar: _ready
            ? StickyBottomBar(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Tổng thanh toán',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            total == null ? '—' : formatPrice(total),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.tabularStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: AppSpacing.buttonHeight,
                      child: FilledButton.icon(
                        onPressed: disabled ? null : _submit,
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                _isInstantOnline
                                    ? Icons.bolt
                                    : Icons.send_outlined,
                                size: 17,
                              ),
                        label: Text(_ctaLabel),
                      ),
                    ),
                  ],
                ),
              )
            : null,
      ),
    );
  }
}
