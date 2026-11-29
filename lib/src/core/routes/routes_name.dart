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

  /// Inspector preferences and settings page.
  static const String settings = '/settings';

  /// Full-screen media preview page.
  static const String mediaPreview = '/media-preview';

  /// Result of resending a captured request.
  static const String replayResult = '/replay-result';
  static const String requestCompare = '/request-compare';
}
