import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../admin/screens/admin_screen.dart';
import '../../listing/screens/listing_list_screen.dart';
import '../../listing/screens/listing_editor_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../providers/auth_provider.dart';
import 'auth_flow_screen.dart';
import '../../transaction/screens/transaction_screen.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key});

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  final _navigatorKey = GlobalKey<NavigatorState>();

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

  Future<void> _openDestination(BuildContext context, int index) async {
    switch (index) {
      case 1:
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const ListingListScreen(mine: true),
          ),
        );
        break;

      case 2:
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const ListingEditorScreen()));
        break;

      case 3:
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const TransactionScreen()));
        break;

      case 4:
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: _profilePage));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;

    if (user == null) {
      return const SizedBox.shrink();
    }

    return NavigatorPopHandler<Object?>(
      onPopWithResult: (_) {
        _navigatorKey.currentState?.maybePop();
      },
      child: Navigator(
        key: _navigatorKey,
        onGenerateRoute: (settings) {
          return MaterialPageRoute(
            settings: settings,
            builder: (routeContext) {
              if (user.isAdmin) {
                return AdminScreen(
                  onOpenProfile: () async {
                    await Navigator.of(
                      routeContext,
                    ).push(MaterialPageRoute(builder: _profilePage));
                  },
                );
              }

              return ListingListScreen(
                onDestination: (index) {
                  return _openDestination(routeContext, index);
                },
              );
            },
          );
        },
      ),
    );
  }
}
