import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../services/transaction_service.dart';

class ReturnFormScreen extends StatefulWidget {
  final int orderId;

  const ReturnFormScreen({super.key, required this.orderId});

  @override
  State<ReturnFormScreen> createState() => _ReturnFormScreenState();
}

class _ReturnFormScreenState extends State<ReturnFormScreen> {
  final _service = TransactionService();
  final _picker = ImagePicker();

  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();

  final List<XFile> _images = [];

  bool _busy = false;
  bool _uncertain = false;

  String? _error;
  String _progress = '';

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickImages() async {
    if (_busy || _uncertain || _images.length >= 5) {
      return;
    }

    setState(() {
      _busy = true;
      _progress = 'Đang chọn ảnh...';
      _error = null;
    });

    try {
      final selected = await _picker.pickMultiImage();

      if (!mounted) return;

      for (final image in selected) {
        if (_images.length >= 5) {
          _notify('Chỉ được chọn tối đa 5 ảnh.');
          break;
        }

        final size = await image.length();

        if (!mounted) return;

        if (size <= 0 || size > 3 * 1024 * 1024) {
          _notify('Ảnh không hợp lệ hoặc vượt quá 3 MB.');

          continue;
        }

        setState(() {
          _images.add(image);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể chọn ảnh.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_busy || _uncertain) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_images.isEmpty) {
      _notify('Vui lòng bổ sung ảnh bằng chứng.');
      return;
    }

    FocusScope.of(context).unfocus();

    final confirmed = await showConfirmDialog(
      context,
      title: 'Gửi yêu cầu trả hàng?',
      message:
          'Mỗi đơn hàng chỉ được gửi một yêu cầu '
          'trả hàng. Hãy kiểm tra kỹ lý do và ảnh '
          'bằng chứng trước khi xác nhận.',
      cancelText: 'Tiếp tục sửa',
      confirmText: 'Gửi yêu cầu',
    );

    if (!confirmed || !mounted || _busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _progress = 'Đang chuẩn bị ảnh...';
    });

    bool submitting = false;

    try {
      final tokens = <String>[];

      for (int i = 0; i < _images.length; i++) {
        if (!mounted) return;

        setState(() {
          _progress = 'Đang tải ảnh ${i + 1}/${_images.length}...';
        });

        final token = await _service.uploadReturnEvidence(_images[i]);

        tokens.add(token);
      }

      if (!mounted) return;

      setState(() {
        _progress = 'Đang gửi yêu cầu trả hàng...';
      });

      submitting = true;

      await _service.createReturnRequest(
        orderId: widget.orderId,
        reason: _reason.text,
        imageTokens: tokens,
      );

      if (!mounted) return;

      _notify('Đã gửi yêu cầu trả hàng.');

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      final uncertain = submitting && ApiError.code(e) == null;

      setState(() {
        _uncertain = uncertain;

        _error = uncertain
            ? 'Chưa xác định được kết quả. '
                  'Vui lòng quay lại chi tiết đơn hàng '
                  'để kiểm tra trước khi gửi lại.'
            : ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  Widget _imageTile(int index) {
    return SizedBox(
      width: 100,
      height: 100,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(_images[index].path),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) {
                return const Center(child: Icon(Icons.broken_image));
              },
            ),
          ),

          Positioned(
            right: 2,
            top: 2,
            child: IconButton(
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                minimumSize: const Size(30, 30),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _busy || _uncertain
                  ? null
                  : () {
                      setState(() {
                        _images.removeAt(index);
                      });
                    },
              icon: const Icon(Icons.close, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _busy || _uncertain;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Yêu cầu trả hàng')),
        body: SafeArea(
          child: SingleChildScrollView(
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
                      title: Text('Đơn hàng #${widget.orderId}'),
                      subtitle: const Text('Yêu cầu trả lại sản phẩm'),
                    ),
                  ),

                  const SizedBox(height: 24),

                  const Text(
                    'Lý do trả hàng',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  TextFormField(
                    controller: _reason,
                    enabled: !disabled,
                    maxLength: 2000,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText: 'Mô tả vấn đề của sản phẩm...',
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      if (value?.trim().isEmpty ?? true) {
                        return 'Vui lòng nhập lý do.';
                      }

                      return null;
                    },
                  ),

                  const SizedBox(height: 24),

                  Text(
                    'Ảnh bằng chứng (${_images.length}/5)',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  const Text('Từ 1–5 ảnh, tối đa 3 MB mỗi ảnh.'),

                  const SizedBox(height: 16),

                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (int i = 0; i < _images.length; i++) _imageTile(i),

                      if (_images.length < 5)
                        SizedBox(
                          width: 100,
                          height: 100,
                          child: OutlinedButton(
                            onPressed: disabled ? null : _pickImages,
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_photo_alternate_outlined),

                                SizedBox(height: 8),

                                Text('Thêm ảnh'),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9F2E9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Yêu cầu sẽ được ADMIN xem xét. '
                      'Nếu được chấp nhận, bạn cần bàn giao '
                      'hàng trả trong vòng 48 giờ. '
                      'COD chỉ được hoàn khi người bán '
                      'đã nhận lại hàng thành công.',
                    ),
                  ),

                  if (_error != null) ...[
                    const SizedBox(height: 16),

                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],

                  if (_busy) ...[
                    const SizedBox(height: 20),

                    const LinearProgressIndicator(),

                    const SizedBox(height: 8),

                    Text(_progress, textAlign: TextAlign.center),
                  ],

                  const SizedBox(height: 24),

                  SizedBox(
                    height: 54,
                    child: FilledButton(
                      onPressed: disabled ? null : _submit,
                      child: const Text('Gửi yêu cầu trả hàng'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
