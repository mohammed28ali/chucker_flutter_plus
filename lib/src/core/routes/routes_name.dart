/// Route name definitions used throughout the network inspector.
abstract final class Routes {
  /// Initial / main inspector list route.
  static const String initialRoute = '/';

  /// Network inspector list page.
  static const String networkInspector = '/network-inspector';

  /// Detailed view for a specific network transaction.
  static const String requestDetail = '/request-detail';

  /// Performance dashboard for captured network requests.
  static const String performance = '/performance';

  /// Filterable request history for a single endpoint.
  static const String endpointRequests = '/endpoint-requests';

  /// Inspector preferences and settings page.
  static const String settings = '/settings';

  /// Full-screen media preview page.
  static const String mediaPreview = '/media-preview';

  static const String requestCompare = '/request-compare';
}
