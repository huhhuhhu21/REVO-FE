import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../admin/screens/admin_screen.dart';
import '../../listing/screens/listing_editor_screen.dart';
import '../../listing/screens/listing_list_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../../shipper/screens/shipper_screen.dart';
import '../../transaction/screens/transaction_screen.dart';
import '../providers/auth_provider.dart';
import 'auth_flow_screen.dart';
import 'login_screen.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key});

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  bool _wasAuthenticated = false;
  String? _lastRole;

  Future<void> _openPassword(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (routeContext) => AuthFlowScreen(
          mode: AuthMode.change,
          onBack: (_) {
            Navigator.pop(routeContext);
          },
        ),
      ),
    );
  }

  Widget _profilePage(BuildContext context) {
    return ProfileScreen(
      onChangePassword: () {
        _openPassword(context);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isAuthenticated = auth.isAuthenticated;
    final currentRole = auth.user?.role;

    // Khi đăng xuất hoặc chuyển đổi giữa các vai trò (ADMIN <-> SHIPPER <-> USER/Khách),
    // đưa ngăn xếp điều hướng về thẳng route đầu tiên.
    if ((_wasAuthenticated && !isAuthenticated) || (_lastRole != currentRole)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      });
    }
    _wasAuthenticated = isAuthenticated;
    _lastRole = currentRole;

    return NavigatorPopHandler<Object?>(
      onPopWithResult: (_) {
        _navigatorKey.currentState?.maybePop();
      },
      child: Navigator(
        key: _navigatorKey,
        onGenerateRoute: (settings) {
          return MaterialPageRoute(
            settings: settings,
            builder: (routeContext) => _SessionRoot(
              onOpenProfile: () async {
                await Navigator.of(
                  routeContext,
                ).push(MaterialPageRoute(builder: _profilePage));
              },
              onChangePassword: () => _openPassword(routeContext),
            ),
          );
        },
      ),
    );
  }
}

class _SessionRoot extends StatelessWidget {
  final Future<void> Function() onOpenProfile;
  final VoidCallback onChangePassword;

  const _SessionRoot({
    required this.onOpenProfile,
    required this.onChangePassword,
  });

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;

    if (user != null && user.isAdmin) {
      return AdminScreen(onOpenProfile: onOpenProfile);
    }

    if (user != null && user.isShipper) {
      return ShipperScreen(onOpenProfile: onOpenProfile);
    }

    return _UserMainShell(onChangePassword: onChangePassword);
  }
}

class _UserMainShell extends StatefulWidget {
  final VoidCallback onChangePassword;

  const _UserMainShell({required this.onChangePassword});

  @override
  State<_UserMainShell> createState() => _UserMainShellState();
}

class _UserMainShellState extends State<_UserMainShell> {
  int _currentIndex = 0;
  int _refreshTick = 0;

  Future<bool> _ensureAuthenticated() async {
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated) return true;

    final loggedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const LoginScreen(allowBack: true)),
    );

    if (!mounted) return false;
    return loggedIn == true && context.read<AuthProvider>().isAuthenticated;
  }

  Future<void> _onDestinationSelected(int index) async {
    if (index == 0) {
      if (_currentIndex != 0) {
        setState(() {
          _currentIndex = 0;
        });
      }
      return;
    }

    final authenticated = await _ensureAuthenticated();
    if (!authenticated || !mounted) return;

    // Nếu vừa đăng nhập bằng tài khoản ADMIN hoặc SHIPPER thì root sẽ tự chuyển giao diện.
    final loggedInUser = context.read<AuthProvider>().user;
    if (loggedInUser?.isAdmin == true || loggedInUser?.isShipper == true) {
      return;
    }

    if (index == 2) {
      final created = await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const ListingEditorScreen()));

      if (mounted && created != null) {
        setState(() {
          _refreshTick++;
        });
      }
      return;
    }

    if (_currentIndex != index) {
      setState(() {
        _currentIndex = index;
      });
    }
  }

  Widget _buildTabBody(int activeIndex) {
    return switch (activeIndex) {
      1 => KeyedSubtree(
        key: ValueKey('tab-mine-$_refreshTick'),
        child: const ListingListScreen(mine: true),
      ),
      3 => KeyedSubtree(
        key: ValueKey('tab-tx-$_refreshTick'),
        child: const TransactionScreen(),
      ),
      4 => KeyedSubtree(
        key: ValueKey('tab-profile-$_refreshTick'),
        child: ProfileScreen(onChangePassword: widget.onChangePassword),
      ),
      _ => KeyedSubtree(
        key: ValueKey('tab-home-$_refreshTick'),
        child: const ListingListScreen(),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = context.watch<AuthProvider>().isAuthenticated;

    // Khi đăng xuất, tự động quay về Trang chủ ở chế độ khách.
    if (!isAuthenticated && _currentIndex != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _currentIndex != 0) {
          setState(() {
            _currentIndex = 0;
          });
        }
      });
    }

    final activeIndex = isAuthenticated ? _currentIndex : 0;

    return PopScope(
      canPop: activeIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && activeIndex != 0) {
          setState(() {
            _currentIndex = 0;
          });
        }
      },
      child: Scaffold(
        body: _buildTabBody(activeIndex),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              top: BorderSide(color: AppColors.border, width: 1),
            ),
          ),
          child: NavigationBar(
            selectedIndex: activeIndex,
            onDestinationSelected: _onDestinationSelected,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Trang chủ',
              ),
              NavigationDestination(
                icon: Icon(Icons.list_alt_outlined),
                selectedIcon: Icon(Icons.list_alt),
                label: 'Bài đăng',
              ),
              NavigationDestination(
                icon: Icon(Icons.add_box_outlined),
                selectedIcon: Icon(Icons.add_box),
                label: 'Đăng bán',
              ),
              NavigationDestination(
                icon: Icon(Icons.shopping_bag_outlined),
                selectedIcon: Icon(Icons.shopping_bag),
                label: 'Giao dịch',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Tài khoản',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
