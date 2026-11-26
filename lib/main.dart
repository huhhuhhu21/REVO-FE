import 'package:flutter/material.dart';
import 'package:dio/dio.dart';

import 'core/network/api_client.dart';

void main() {
  runApp(const RevoApp());
}

class RevoApp extends StatelessWidget {
  const RevoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Revo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF17664E),
        ),
      ),
      home: const ConnectionTestScreen(),
    );
  }
}

class ConnectionTestScreen extends StatefulWidget {
  const ConnectionTestScreen({super.key});

  @override
  State<ConnectionTestScreen> createState() =>
      _ConnectionTestScreenState();
}

class _ConnectionTestScreenState
    extends State<ConnectionTestScreen> {
  bool isLoading = false;

  String result = 'Chưa kiểm tra kết nối';

  Future<void> testConnection() async {
    setState(() {
      isLoading = true;
      result = 'Đang kết nối backend...';
    });

    try {
      final response = await ApiClient.instance.dio.get(
        '/categories',
      );

      if (!mounted) return;

      setState(() {
        result = 'Kết nối thành công!\n'
            'HTTP: ${response.statusCode}\n\n'
            '${response.data}';
      });
    } on DioException catch (e) {
      if (!mounted) return;

      setState(() {
        result = 'Kết nối thất bại\n'
            '${e.response?.statusCode ?? ''}\n'
            '${e.response?.data ?? e.message}';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        result = 'Lỗi: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Revo - API Test'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              onPressed: isLoading ? null : testConnection,
              child: const Text('Kiểm tra kết nối'),
            ),
            const SizedBox(height: 24),
            if (isLoading)
              const Center(
                child: CircularProgressIndicator(),
              ),
            if (!isLoading)
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(result),
                ),
              ),
          ],
        ),
      ),
    );
  }
}