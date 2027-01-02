import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../profile/models/user_profile.dart';
import '../models/bank_models.dart';
import '../services/bank_service.dart';
import '../utils/vietqr_builder.dart';
import '../widgets/bank_picker_bottom_sheet.dart';

/// Màn hình cập nhật tài khoản ngân hàng nhận quyết toán & hoàn tiền (`PUT /users/me/bank-account`).
class BankAccountScreen extends StatefulWidget {
  final BankAccountInfo? initialBankAccount;
  final bool isRestricted;

  const BankAccountScreen({
    super.key,
    this.initialBankAccount,
    this.isRestricted = false,
  });

  @override
  State<BankAccountScreen> createState() => _BankAccountScreenState();
}

class _BankAccountScreenState extends State<BankAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = BankService();

  final _accountNumberController = TextEditingController();
  final _accountHolderController = TextEditingController();

  List<BankItem> _banks = [];
  BankItem? _selectedBank;
  bool _loadingBanks = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialBankAccount;
    if (initial != null) {
      _accountNumberController.text = initial.accountNumber;
      _accountHolderController.text = initial.accountHolder;
      _selectedBank = BankItem(
        bin: initial.bankBin,
        code: initial.bankCode,
        shortName: initial.bankShortName,
        name: initial.bankName,
      );
    }
    _loadBanks();
  }

  @override
  void dispose() {
    _accountNumberController.dispose();
    _accountHolderController.dispose();
    super.dispose();
  }

  Future<void> _loadBanks() async {
    setState(() => _loadingBanks = true);
    try {
      final result = await _service.getBanks();
      if (!mounted) return;
      setState(() {
        _banks = result;
        if (_selectedBank != null) {
          for (final item in result) {
            if (item.bin == _selectedBank!.bin) {
              _selectedBank = item;
              break;
            }
          }
        }
      });
    } catch (_) {
      // Cho phép tải lại khi mở bottom sheet chọn ngân hàng.
    } finally {
      if (mounted) {
        setState(() => _loadingBanks = false);
      }
    }
  }

  Future<void> _pickBank() async {
    if (_busy) return;
    final picked = await BankPickerBottomSheet.show(
      context,
      banks: _banks.isEmpty ? null : _banks,
      selectedBin: _selectedBank?.bin,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedBank = picked;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_selectedBank == null) {
      setState(() {
        _error = 'Vui lòng chọn ngân hàng nhận tiền.';
      });
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    final normalizedHolder = VietQrBuilder.normalizeAccountHolder(
      _accountHolderController.text,
    );
    _accountHolderController.text = normalizedHolder;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final updatedProfile = await _service.updateMyBankAccount(
        bankBin: _selectedBank!.bin,
        accountNumber: _accountNumberController.text.trim(),
        accountHolder: normalizedHolder,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã cập nhật tài khoản ngân hàng thành công.'),
        ),
      );
      Navigator.pop<UserProfile>(context, updatedProfile);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bank = _selectedBank;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Tài khoản ngân hàng')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: widget.isRestricted
                          ? AppColors.warningBg
                          : AppColors.infoBg,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(
                        color: widget.isRestricted
                            ? AppColors.warningBorder
                            : AppColors.infoBorder,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          widget.isRestricted
                              ? Icons.warning_amber_outlined
                              : Icons.account_balance_outlined,
                          size: 19,
                          color: widget.isRestricted
                              ? AppColors.warningText
                              : AppColors.infoText,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            widget.isRestricted
                                ? 'Tài khoản đang bị hạn chế. Bạn vẫn có thể bổ sung tài khoản ngân hàng 1 lần để nhận hoàn tiền hoặc quyết toán các đơn phát sinh.'
                                : 'Tài khoản ngân hàng dùng để nhận tiền bán hàng và nhận hoàn tiền khi đơn hủy hoặc trả hàng.',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: widget.isRestricted
                                  ? AppColors.warningText
                                  : AppColors.infoText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  RevoSectionCard(
                    title: 'Thông tin tài khoản nhận tiền',
                    icon: Icons.credit_card_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Ngân hàng *',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: _busy ? null : _pickBank,
                          borderRadius: AppRadius.inputBorder,
                          child: InputDecorator(
                            decoration: InputDecoration(
                              hintText: _loadingBanks
                                  ? 'Đang tải danh sách ngân hàng...'
                                  : 'Chọn ngân hàng',
                              prefixIcon: const Icon(
                                Icons.account_balance_outlined,
                                size: 20,
                              ),
                              suffixIcon: const Icon(
                                Icons.keyboard_arrow_down,
                              ),
                            ),
                            child: bank == null
                                ? Text(
                                    _loadingBanks
                                        ? 'Đang tải danh sách ngân hàng...'
                                        : 'Chọn ngân hàng',
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 13.5,
                                    ),
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        bank.displayLabel,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        bank.name,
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
                        ),
                        const SizedBox(height: 14),

                        const Text(
                          'Số tài khoản *',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _accountNumberController,
                          enabled: !_busy,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(20),
                          ],
                          style: AppTheme.tabularStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Nhập 6–20 chữ số tài khoản',
                            prefixIcon: Icon(Icons.numbers_outlined, size: 20),
                          ),
                          validator: (value) {
                            final digits = value?.trim() ?? '';
                            if (!RegExp(r'^\d{6,20}$').hasMatch(digits)) {
                              return 'Số tài khoản phải gồm từ 6 đến 20 chữ số.';
                            }
                            return null;
                          },
                          onChanged: (_) {
                            if (_error != null) setState(() => _error = null);
                          },
                        ),
                        const SizedBox(height: 14),

                        const Text(
                          'Tên chủ tài khoản *',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _accountHolderController,
                          enabled: !_busy,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 100,
                          decoration: const InputDecoration(
                            hintText: 'VD: NGUYEN VAN A',
                            counterText: '',
                            prefixIcon: Icon(Icons.person_outline, size: 20),
                            helperText:
                                'Hệ thống tự động viết hoa không dấu khi lưu.',
                            helperMaxLines: 2,
                          ),
                          validator: (value) {
                            final normalized =
                                VietQrBuilder.normalizeAccountHolder(
                                  value ?? '',
                                );
                            if (normalized.length < 2 ||
                                normalized.length > 100) {
                              return 'Tên chủ tài khoản phải từ 2 đến 100 ký tự.';
                            }
                            if (!RegExp(
                              r'^[A-Z0-9\s\-.]+$',
                            ).hasMatch(normalized)) {
                              return 'Tên chủ tài khoản chỉ gồm chữ cái không dấu, số và khoảng trắng.';
                            }
                            return null;
                          },
                          onChanged: (_) {
                            if (_error != null) setState(() => _error = null);
                          },
                        ),
                      ],
                    ),
                  ),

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
                                fontSize: 13,
                                color: AppColors.dangerText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (_busy) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: StickyBottomBar(
          primary: FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_outlined, size: 18),
            label: Text(_busy ? 'Đang lưu...' : 'Lưu tài khoản ngân hàng'),
          ),
        ),
      ),
    );
  }
}
