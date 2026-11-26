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

  List<TransactionRecord> _items = [];

  bool _orders = false;
  bool _received = false;

  String _role = 'ALL';
  String _status = 'ALL';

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
      _items = [];
    });

    try {
      final result = _orders
          ? await _service.getOrders(role: _role, status: _status)
          : await _service.getPurchaseRequests(
              received: _received,
              status: _status,
            );

      if (!mounted) return;

      setState(() {
        _items = result;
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
      await _load();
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

                  _load();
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

                      _load();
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
      padding: const EdgeInsets.all(16),
      child: DropdownButtonFormField<String>(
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

                _load();
              },
      ),
    );
  }

  Widget _card(TransactionRecord item) {
    final price = item.number(_orders ? 'transactionPrice' : 'offeredPrice');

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

              if (price != null)
                Text(
                  formatPrice(price),
                  style: const TextStyle(
                    color: Color(0xFF17664E),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

              const SizedBox(height: 8),

              Chip(
                label: Text(item.statusLabel),
                backgroundColor: const Color(0xFFE9F2E9),
              ),

              if (_orders) Text('COD: ${item.codLabel}'),

              if (!_orders && item.buyerName.isNotEmpty)
                Text('Người mua: ${item.buyerName}'),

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

  Widget _content() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),

              const SizedBox(height: 16),

              OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.isEmpty ? 1 : _items.length,
        itemBuilder: (context, index) {
          if (_items.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(36),
              child: Column(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 60,
                    color: Colors.grey,
                  ),

                  SizedBox(height: 16),

                  Text('Chưa có giao dịch phù hợp.'),
                ],
              ),
            );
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
            onPressed: _loading ? null : _load,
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
