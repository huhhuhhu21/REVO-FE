import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../listing/models/listing_models.dart';
import '../models/transaction_models.dart';
import '../services/transaction_service.dart';
import 'transaction_detail_screen.dart';

class TransactionScreen extends StatefulWidget {
  const TransactionScreen({super.key});

  @override
  State<TransactionScreen> createState() => _TransactionScreenState();
}

class _TransactionScreenState extends State<TransactionScreen> {
  final _service = TransactionService();

  final List<TransactionRecord> _items = [];

  bool _orders = false;
  bool _received = false;

  String _role = 'ALL';
  String _status = 'ALL';

  int _page = 0;
  int _total = 0;
  bool _hasNext = false;

  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;

      if (reset) {
        _items.clear();
        _page = 0;
        _total = 0;
        _hasNext = false;
      }
    });

    try {
      final nextPage = reset ? 0 : _page + 1;

      final result = _orders
          ? await _service.getOrders(
              role: _role,
              status: _status,
              page: nextPage,
            )
          : await _service.getPurchaseRequests(
              received: _received,
              status: _status,
              page: nextPage,
            );

      if (!mounted) return;

      setState(() {
        _items.addAll(result.items);
        _page = result.page;
        _total = result.totalElements;
        _hasNext = result.hasNext;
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

  Future<void> _openDetail(TransactionRecord item) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TransactionDetailScreen(id: item.id, isOrder: _orders),
      ),
    );

    if (mounted) {
      await _load(reset: true);
    }
  }

  Widget _mainTabs() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Yêu cầu mua')),
            ButtonSegment(value: true, label: Text('Đơn hàng')),
          ],
          selected: {_orders},
          showSelectedIcon: false,
          onSelectionChanged: _loading
              ? null
              : (values) {
                  setState(() {
                    _orders = values.first;
                    _status = 'ALL';
                  });

                  _load(reset: true);
                },
        ),
      ),
    );
  }

  Widget _roleTabs() {
    final options = _orders
        ? {'ALL': 'Tất cả', 'BUYER': 'Đơn mua', 'SELLER': 'Đơn bán'}
        : {'SENT': 'Đã gửi', 'RECEIVED': 'Đã nhận'};

    final selected = _orders
        ? _role
        : _received
        ? 'RECEIVED'
        : 'SENT';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        children: [
          for (final option in options.entries)
            ChoiceChip(
              label: Text(option.value),
              selected: selected == option.key,
              onSelected: _loading
                  ? null
                  : (_) {
                      setState(() {
                        _status = 'ALL';

                        if (_orders) {
                          _role = option.key;
                        } else {
                          _received = option.key == 'RECEIVED';
                        }
                      });

                      _load(reset: true);
                    },
            ),
        ],
      ),
    );
  }

  Widget _statusFilter() {
    final statuses = _orders
        ? ['ALL', 'PROCESSING', 'COMPLETED', 'CANCELED', 'RETURNED']
        : ['ALL', 'PENDING', 'ACCEPTED', 'REJECTED', 'EXPIRED', 'ENDED'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey('$_orders-$_status'),
            initialValue: _status,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Trạng thái'),
            items: [
              for (final status in statuses)
                DropdownMenuItem(
                  value: status,
                  child: Text(transactionStatusLabel(status)),
                ),
            ],
            onChanged: _loading
                ? null
                : (value) {
                    if (value == null) return;

                    setState(() {
                      _status = value;
                    });

                    _load(reset: true);
                  },
          ),
          const SizedBox(height: 8),
          Text(
            '$_total ${_orders ? 'đơn hàng' : 'yêu cầu'}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _card(TransactionRecord item) {
    final price = item.number(_orders ? 'transactionPrice' : 'offeredPrice');
    final shippingFee = item.number('shippingFee');
    final total = item.number(_orders ? 'codAmount' : 'totalAmount');
    final method = item.text('paymentMethod');
    final isOnline = method == 'ONLINE';

    final role = item.text('roleInOrder');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_orders ? 'Đơn hàng' : 'Yêu cầu'} '
                      '#${item.id}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ),

                  if (_orders && role != null)
                    Text(role == 'BUYER' ? 'Đơn mua' : 'Đơn bán'),
                ],
              ),

              const SizedBox(height: 12),

              Text(
                item.listingTitle,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 8),

              if (total != null)
                Text(
                  formatPrice(total),
                  style: const TextStyle(
                    color: Color(0xFF17664E),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                )
              else if (price != null)
                Text(
                  formatPrice(price),
                  style: const TextStyle(
                    color: Color(0xFF17664E),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

              if (price != null && shippingFee != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Giá SP: ${formatPrice(price)} · Phí giao: ${formatPrice(shippingFee)}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF66756B),
                  ),
                ),
              ],

              const SizedBox(height: 8),

              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(
                    label: Text(item.statusLabel),
                    backgroundColor: const Color(0xFFE9F2E9),
                  ),
                  Chip(
                    label: Text(paymentMethodShortLabel(method)),
                    backgroundColor: isOnline
                        ? const Color(0xFFE3F2FD)
                        : const Color(0xFFF3F4F6),
                  ),
                ],
              ),

              if (_orders) ...[
                const SizedBox(height: 4),
                Text('Thanh toán: ${item.codLabel}'),
              ],

              if (!_orders && item.buyerName.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('Người mua: ${item.buyerName}'),
              ],

              const SizedBox(height: 12),

              const Divider(height: 1),

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatTransactionDate(item.text('createdAt')),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),

                  const Text(
                    'Chi tiết',
                    style: TextStyle(
                      color: Color(0xFF17664E),
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const Icon(Icons.chevron_right, color: Color(0xFF17664E)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),

            const SizedBox(height: 12),

            OutlinedButton(
              onPressed: () => _load(reset: _items.isEmpty),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    if (_items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(36),
        child: Column(
          children: [
            Icon(Icons.inventory_2_outlined, size: 60, color: Colors.grey),

            SizedBox(height: 16),

            Text('Chưa có giao dịch phù hợp.'),
          ],
        ),
      );
    }

    if (_hasNext) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: OutlinedButton(
          onPressed: () => _load(reset: false),
          child: const Text('Xem thêm'),
        ),
      );
    }

    return const SizedBox(height: 16);
  }

  Widget _content() {
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length + 1,
        itemBuilder: (context, index) {
          if (index == _items.length) {
            return _footer();
          }

          return _card(_items[index]);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Giao dịch'),
        actions: [
          IconButton(
            onPressed: _loading ? null : () => _load(reset: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _mainTabs(),
            _roleTabs(),
            _statusFilter(),
            const Divider(height: 1),
            Expanded(child: _content()),
          ],
        ),
      ),
    );
  }
}
