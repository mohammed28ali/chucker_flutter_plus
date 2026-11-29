import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:chucker_flutter_plus/network_logger_dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('README imports expose one shared logger API', () {
    final logger = NetworkLogger(
      config: const NetworkLogConfig(enabled: true),
      printer: (_) {},
    );
    final interceptor = DioNetworkLoggerInterceptor(logger: logger);

    expect(interceptor, isA<DioNetworkLoggerInterceptor>());
  });
}
