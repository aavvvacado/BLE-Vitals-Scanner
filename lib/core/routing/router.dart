import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../features/vitals_scanner/presentation/screens/scan_screen.dart';
import '../../features/vitals_scanner/presentation/screens/detail_screen.dart';
import '../../features/vitals_scanner/presentation/screens/history_screen.dart';

final goRouter = GoRouter(
  initialLocation: '/',
  debugLogDiagnostics: true,
  routes: [
    GoRoute(
      path: '/',
      name: 'scan',
      builder: (context, state) => const ScanScreen(),
    ),
    GoRoute(
      path: '/device/:id',
      name: 'device_detail',
      pageBuilder: (context, state) {
        final deviceId = state.pathParameters['id'] ?? '';
        final deviceName = state.uri.queryParameters['name'] ?? 'Unknown Device';
        final isSimulated = state.uri.queryParameters['simulated'] == 'true';
        
        return CustomTransitionPage(
          key: state.pageKey,
          child: DetailScreen(
            deviceId: deviceId,
            deviceName: deviceName,
            isSimulated: isSimulated,
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurveTween(curve: Curves.easeInOut).animate(animation),
              child: child,
            );
          },
        );
      },
    ),
    GoRoute(
      path: '/history',
      name: 'history',
      pageBuilder: (context, state) {
        return CustomTransitionPage(
          key: state.pageKey,
          child: const HistoryScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(1, 0),
                end: Offset.zero,
              ).animate(CurvedAnimation(parent: animation, curve: Curves.easeInOut)),
              child: child,
            );
          },
        );
      },
    ),
  ],
);
