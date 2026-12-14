import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../listing/models/listing_models.dart';
import '../../location/models/location_models.dart';
import '../../location/services/location_service.dart';
import '../../location/widgets/ward_picker_field.dart';
import '../../profile/services/profile_service.dart';
import '../models/transaction_models.dart';
import '../services/transaction_service.dart';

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
  String _paymentMethod = 'COD';

  ShippingFeeQuote? _shippingQuote;
  bool _quotingShipping = false;
  String? _shippingError;
  int _quoteSeq = 0;

  bool _loading = true;
  bool _busy = false;
  bool _ready = false;
  bool _uncertain = false;

  String? _error;

  @override
  void initState() {
    super.initState();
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

      if (!profile.hasPhone || !profile.hasDeliveryAddress) {
        setState(() {
          _error =
              'Vui lòng cập nhật số điện thoại '
              'và địa chỉ nhận hàng trong mục Tài khoản '
              'trước khi gửi yêu cầu mua.';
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
    if (_busy || _uncertain) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    final offeredPrice = int.parse(_price.text.trim());
    final shippingFee = _shippingQuote?.shippingFee;
    final totalAmount = shippingFee == null ? null : offeredPrice + shippingFee;

    final summaryLines = [
      'Giá đề xuất: ${formatPrice(offeredPrice)}',
      if (shippingFee != null)
        'Phí giao hàng: ${formatPrice(shippingFee)} (${_shippingQuote!.routeLabel})',
      if (totalAmount != null) 'Tổng thanh toán: ${formatPrice(totalAmount)}',
      'Phương thức thanh toán: ${paymentMethodLabel(_paymentMethod)}',
    ];

    final confirmed = await showConfirmDialog(
      context,
      title: 'Gửi yêu cầu mua?',
      message: summaryLines.join('\n'),
      cancelText: 'Quay lại',
      confirmText: 'Gửi yêu cầu',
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

      Navigator.pop(context, result.id);
    } catch (e) {
      if (!mounted) return;

      // Không tự gửi lại khi chưa biết kết quả server.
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

  Widget _field({
    required String label,
    required TextEditingController controller,
    required int maxLength,
    TextInputType? keyboard,
    int maxLines = 1,
    bool requiredField = true,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        enabled: !_busy && !_uncertain,
        maxLength: maxLength,
        maxLines: maxLines,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: label, counterText: ''),
        validator:
            validator ??
            (value) {
              if (requiredField && (value?.trim().isEmpty ?? true)) {
                return 'Vui lòng nhập $label.';
              }

              return null;
            },
      ),
    );
  }

  Widget _costRow(
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                color: bold ? null : const Color(0xFF66756B),
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                fontSize: bold ? 16 : 14,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _costSummaryCard() {
    final offeredPrice = int.tryParse(_price.text.trim());
    final validPrice = offeredPrice != null && offeredPrice > 0
        ? offeredPrice
        : null;
    final quote = _shippingQuote;
    final totalAmount = validPrice != null && quote != null
        ? validPrice + quote.shippingFee
        : null;

    return Card(
      color: Colors.white,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Tóm tắt chi phí',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            _costRow(
              'Giá đề xuất',
              validPrice == null ? 'Chưa nhập' : formatPrice(validPrice),
            ),
            if (_selectedWard == null || _selectedWard!.isEmpty)
              _costRow('Phí giao hàng', 'Chọn phường / xã để tính')
            else if (_quotingShipping)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    Text('Đang tính phí giao hàng...'),
                  ],
                ),
              )
            else if (_shippingError != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _shippingError!,
                      style: const TextStyle(
                        color: Color(0xFFB3261E),
                        fontSize: 13,
                      ),
                    ),
                    TextButton(
                      onPressed: _busy || _uncertain
                          ? null
                          : () => _quoteShippingFee(_selectedWard!),
                      child: const Text('Tính lại phí giao hàng'),
                    ),
                  ],
                ),
              )
            else if (quote != null) ...[
              _costRow('Phí giao hàng', formatPrice(quote.shippingFee)),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'Tuyến giao: ${quote.fromWard} → ${quote.toWard} (${quote.routeLabel})',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF66756B),
                  ),
                ),
              ),
            ],
            const Divider(),
            _costRow(
              'Tổng thanh toán',
              totalAmount == null ? '—' : formatPrice(totalAmount),
              bold: true,
              valueColor: const Color(0xFF17664E),
            ),
          ],
        ),
      ),
    );
  }

  Widget _editor() {
    final disabled = _busy || _uncertain;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(widget.listing.title),
                subtitle: Text(
                  'Giá niêm yết: '
                  '${formatPrice(widget.listing.listedPrice)}',
                ),
              ),
            ),

            const SizedBox(height: 24),

            const Text(
              'Giá đề xuất của bạn',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            _field(
              label: 'Mức giá mong muốn (đ)',
              controller: _price,
              maxLength: 19,
              keyboard: TextInputType.number,
              validator: (value) {
                final price = int.tryParse(value?.trim() ?? '');

                if (price == null || price <= 0) {
                  return 'Vui lòng nhập giá hợp lệ.';
                }

                return null;
              },
            ),

            const Text(
              'Giá giao dịch sẽ được cố định khi '
              'người bán chấp nhận yêu cầu.',
            ),

            const SizedBox(height: 24),

            const Text(
              'Phương thức thanh toán',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'COD',
                  icon: Icon(Icons.payments_outlined),
                  label: Text('COD'),
                ),
                ButtonSegment(
                  value: 'ONLINE',
                  icon: Icon(Icons.account_balance_wallet_outlined),
                  label: Text('VNPay'),
                ),
              ],
              selected: {_paymentMethod},
              showSelectedIcon: false,
              onSelectionChanged: disabled
                  ? null
                  : (values) {
                      setState(() {
                        _paymentMethod = values.first;
                      });
                    },
            ),

            const SizedBox(height: 8),

            Text(
              _paymentMethod == 'ONLINE'
                  ? 'Thanh toán trước qua cổng VNPay Sandbox sau khi người bán chấp nhận yêu cầu.'
                  : 'Thanh toán tiền mặt khi nhận hàng (COD).',
              style: const TextStyle(fontSize: 13, color: Color(0xFF66756B)),
            ),

            const SizedBox(height: 24),

            const Text(
              'Thông tin nhận hàng',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 16),

            _field(
              label: 'Họ tên người nhận',
              controller: _name,
              maxLength: 120,
            ),

            _field(
              label: 'Số điện thoại nhận hàng',
              controller: _phone,
              maxLength: 20,
              keyboard: TextInputType.phone,
              validator: (value) {
                final phone = value?.trim() ?? '';

                final valid = RegExp(r'^(0\d{9}|\+84\d{9})$').hasMatch(phone);

                return valid ? null : 'Số điện thoại không hợp lệ.';
              },
            ),

            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Tỉnh / Thành phố',
                  prefixIcon: Icon(Icons.location_city_outlined),
                  suffixIcon: Icon(Icons.lock_outline),
                ),
                child: const Text(kHcmProvince),
              ),
            ),

            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: WardPickerField(
                value: _selectedWard,
                wards: _wards.isEmpty ? null : _wards,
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
            ),

            _field(
              label: 'Số nhà, tên đường',
              controller: _address,
              maxLength: 255,
            ),

            _field(
              label: 'Ghi chú (không bắt buộc)',
              controller: _note,
              maxLength: 2000,
              maxLines: 3,
              requiredField: false,
            ),

            _costSummaryCard(),

            if (_error != null) ...[
              const SizedBox(height: 16),

              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],

            const SizedBox(height: 24),

            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: disabled ? null : _submit,
                child: _busy
                    ? const CircularProgressIndicator(strokeWidth: 2)
                    : const Text('Gửi yêu cầu mua'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Yêu cầu mua')),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : !_ready
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.info_outline, size: 52),

                        const SizedBox(height: 16),

                        Text(
                          _error ?? 'Không thể gửi yêu cầu.',
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 16),

                        OutlinedButton(
                          onPressed: _loadProfile,
                          child: const Text('Kiểm tra lại'),
                        ),
                      ],
                    ),
                  ),
                )
              : _editor(),
        ),
      ),
    );
  }
}
