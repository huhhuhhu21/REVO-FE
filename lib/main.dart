import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/network/api_client.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/auth/screens/session_screen.dart';
import 'features/chat/providers/chat_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final auth = AuthProvider();

            ApiClient.instance.configureAuth(
              getAccessToken: auth.validAccessToken,
              onUnauthorized: auth.invalidateIfCurrent,
            );

            auth.restore();

            return auth;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, ChatProvider>(
          create: (_) => ChatProvider(),
          update: (_, auth, chat) {
            final provider = chat ?? ChatProvider();
            provider.syncAuth(auth);
            return provider;
          },
        ),
      ],
      child: const RevoApp(),
    ),
  );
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

        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF17664E)),

        scaffoldBackgroundColor: const Color(0xFFF7F8F5),

        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,

          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),

          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFD8DFD9)),
          ),

          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFD8DFD9)),
          ),

          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF17664E), width: 1.5),
          ),
        ),
      ),

      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.isRestoring) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'revo',
                style: TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF17664E),
                ),
              ),

              SizedBox(height: 32),

              CircularProgressIndicator(),

              SizedBox(height: 16),

              Text('Đang khôi phục phiên...'),
            ],
          ),
        ),
      );
    }

    if (auth.startupError != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 64),

                  const SizedBox(height: 20),

                  const Text(
                    'Không thể khôi phục phiên',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  Text(auth.startupError!, textAlign: TextAlign.center),

                  const SizedBox(height: 24),

                  FilledButton(
                    onPressed: () {
                      auth.restore();
                    },
                    child: const Text('Thử lại'),
                  ),

                  TextButton(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) {
                          return AlertDialog(
                            title: const Text('Xóa phiên trên thiết bị?'),
                            content: const Text(
                              'Phiên lưu trên thiết bị sẽ '
                              'bị xóa. Phiên trên máy chủ '
                              'có thể vẫn còn hiệu lực.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () {
                                  Navigator.pop(context, false);
                                },
                                child: const Text('Hủy'),
                              ),

                              FilledButton(
                                onPressed: () {
                                  Navigator.pop(context, true);
                                },
                                child: const Text('Xác nhận'),
                              ),
                            ],
                          );
                        },
                      );

                      if (confirmed == true) {
                        await auth.discardStoredSession();
                      }
                    },
                    child: const Text('Quay về đăng nhập'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (auth.isAuthenticated) {
      return const SessionScreen();
    }

    return const LoginScreen();
  }
}
