import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../listing/models/listing_models.dart';
import '../../profile/services/profile_service.dart';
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

  final _price = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _province = TextEditingController();
  final _ward = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();

  bool _loading = true;
  bool _busy = false;
  bool _ready = false;
  bool _uncertain = false;

  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _price.dispose();
    _name.dispose();
    _phone.dispose();
    _province.dispose();
    _ward.dispose();
    _address.dispose();
    _note.dispose();

    super.dispose();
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

      setState(() {
        _name.text = profile.fullName;
        _phone.text = profile.phone ?? '';
        _province.text = profile.province ?? '';
        _ward.text = profile.ward ?? '';
        _address.text = profile.addressLine ?? '';

        _ready = true;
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

  Future<void> _submit() async {
    if (_busy || _uncertain) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    final confirmed = await showConfirmDialog(
      context,
      title: 'Gửi yêu cầu mua?',
      message:
          'Giá đề xuất: '
          '${formatPrice(int.parse(_price.text.trim()))}\n\n'
          'Người bán có 48 giờ để phản hồi yêu cầu.',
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
        'offeredPrice': int.parse(_price.text.trim()),
        'recipientName': _name.text.trim(),
        'recipientPhone': _phone.text.trim(),
        'deliveryProvince': _province.text.trim(),
        'deliveryWard': _ward.text.trim(),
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

  Widget _editor() {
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

            _field(
              label: 'Tỉnh / Thành phố',
              controller: _province,
              maxLength: 100,
            ),

            _field(label: 'Phường / Xã', controller: _ward, maxLength: 100),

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

            const Text(
              'Phương thức thanh toán: COD mô phỏng\n'
              'Phí vận chuyển: 0 đ',
            ),

            if (_error != null) ...[
              const SizedBox(height: 16),

              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],

            const SizedBox(height: 24),

            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: _busy || _uncertain ? null : _submit,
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
