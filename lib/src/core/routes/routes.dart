import 'dart:typed_data';

import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:chucker_flutter_plus/src/config/dependency_injection/chucker_dependencies.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/network_inspector/domain/entities/network_transaction.dart';
import '../../features/network_inspector/domain/repositories/network_transaction_repository.dart';
import '../../features/network_inspector/presentation/pages/network_inspector_page.dart';
import '../../features/network_inspector/presentation/pages/request_detail_page.dart';
import '../../features/network_inspector/presentation/pages/settings_page.dart';
import '../../features/network_inspector/presentation/pages/performance_page.dart';
import '../../features/network_inspector/presentation/pages/endpoint_requests_page.dart';
import '../../features/network_inspector/presentation/pages/request_compare_page.dart';
import 'routes_name.dart';

abstract final class AppRoutes {
  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    ChuckerDependencies? dependencies,
    VoidCallback? onClose,
    String? initialRequestId,
  }) {
    switch (settings.name) {
      case Routes.initialRoute:
      case Routes.networkInspector:
        final args = settings.arguments;
        final deps =
            dependencies ??
            (args is ChuckerDependencies ? args : ChuckerDependencies.create());
        final initialId = args is String
            ? args
            : (args is Map ? args['requestId'] as String? : initialRequestId);
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => NetworkInspectorPage(
            dependencies: deps,
            initiallySelectedId: initialId,
            onClose: onClose,
          ),
        );

      case Routes.requestDetail:
        final args = settings.arguments;
        final transaction = args is Map
            ? args['transaction'] as NetworkTransaction
            : args as NetworkTransaction;
        final repository = args is Map
            ? args['repository'] as NetworkTransactionRepository
            : (dependencies ?? ChuckerDependencies.create()).transactions;
        return PageRouteBuilder<void>(
          settings: settings,
          pageBuilder: (context, animation, secondaryAnimation) =>
              RequestDetailPage(
                transaction: transaction,
                transactions: repository,
              ),
          transitionsBuilder: (context, anim, secondaryAnim, child) =>
              SlideTransition(
                position:
                    Tween<Offset>(
                      begin: const Offset(1, 0),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(
                        parent: anim,
                        curve: Curves.easeInOutCubic,
                      ),
                    ),
                child: child,
              ),
          transitionDuration: const Duration(milliseconds: 250),
        );

      case Routes.settings:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const InspectorSettingsPage(),
        );

      case Routes.performance:
        final deps = dependencies ?? ChuckerDependencies.create();
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => PerformancePage(dependencies: deps),
        );

      case Routes.endpointRequests:
        final args = settings.arguments as Map;
        final deps = dependencies ?? ChuckerDependencies.create();
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => EndpointRequestsPage(
            transactions: args['transactions'] as List<NetworkTransaction>,
            endpointKey: args['endpointKey'] as String,
            repository:
                args['repository'] as NetworkTransactionRepository? ??
                deps.transactions,
          ),
        );

      case Routes.requestCompare:
        final requests = settings.arguments as List<NetworkTransaction>;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => RequestComparePage(requests: requests),
        );

      case Routes.mediaPreview:
        final bytes = settings.arguments as Uint8List;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => Directionality(
            textDirection: TextDirection.ltr,
            child: Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(
                backgroundColor: Colors.black,
                iconTheme: const IconThemeData(color: Colors.white),
              ),
              body: Center(child: InteractiveViewer(child: Image.memory(bytes))),
            ),
          ),
        );

      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => Directionality(
            textDirection: TextDirection.ltr,
            child: Scaffold(
              appBar: AppBar(title: const Text('Not Found')),
              body: Center(child: Text('No route defined for ${settings.name}')),
            ),
          ),
        );
    }
  }
}
