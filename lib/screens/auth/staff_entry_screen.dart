import 'package:flutter/material.dart';

import '../../utils/auth_login_routes.dart';
import 'manager_login_screen.dart';
import 'pos_login_screen.dart';
import 'super_admin_login_screen.dart';

/// Entry when users open `/app` from the marketing site or bookmarks.
class StaffEntryScreen extends StatelessWidget {
  const StaffEntryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'المنيو برو',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF6B1124),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'اختر نوع الدخول',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(color: Colors.black54),
                  ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        settings: const RouteSettings(name: AuthLoginRoutes.manager),
                        builder: (_) => const ManagerLoginScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.admin_panel_settings_outlined),
                    label: const Text('دخول المدير / الإدارة'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: const Color(0xFF6B1124),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        settings: const RouteSettings(name: AuthLoginRoutes.pos),
                        builder: (_) => const PosLoginScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.point_of_sale),
                    label: const Text('دخول الكاشير (POS)'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: const Color(0xFF6B1124),
                      side: const BorderSide(color: Color(0xFF6B1124)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        settings: const RouteSettings(name: AuthLoginRoutes.superAdmin),
                        builder: (_) => const SuperAdminLoginScreen(),
                      ),
                    ),
                    child: const Text('سوبر أدمن'),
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