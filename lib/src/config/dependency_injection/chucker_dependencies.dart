import '../../features/network_inspector/data/datasources/local/network_transaction_local_data_source.dart';
import '../../features/network_inspector/data/repositories/network_transaction_repository_impl.dart';
import '../../features/network_inspector/domain/repositories/network_transaction_repository.dart';
import '../../features/network_inspector/domain/usecases/record_network_transaction.dart';

class ChuckerDependencies {
  static final NetworkTransactionLocalDataSource _sharedDataSource =
      NetworkTransactionLocalDataSource();
  static List<int>? _encryptionKey;
  ChuckerDependencies({
    required this.transactions,
    required this.recordTransaction,
  });

  factory ChuckerDependencies.create({
    int maximumEntries = 100,
    Duration? retention,
    List<int>? encryptionKey,
  }) {
    if (encryptionKey != null &&
        _encryptionKey != null &&
        !_listEquals(_encryptionKey!, encryptionKey)) {
      throw StateError(
        'The inspector is already using a different encryption key. Dispose it before changing keys.',
      );
    }
    if (encryptionKey != null && _encryptionKey == null) {
      if (_sharedDataSource.isOpen) {
        throw StateError(
          'Encryption must be configured before opening inspector storage.',
        );
      }
      _encryptionKey = List<int>.unmodifiable(encryptionKey);
      _sharedDataSource.setEncryptionKey(_encryptionKey);
    }
    if (_encryptionKey != null && _sharedDataSource.encryptionKey == null) {
      _sharedDataSource.setEncryptionKey(_encryptionKey);
    }
    final repository = NetworkTransactionRepositoryImpl(
      _sharedDataSource,
      maximumEntries: maximumEntries,
      retention: retention,
    );
    return ChuckerDependencies(
      transactions: repository,
      recordTransaction: RecordNetworkTransaction(repository),
    );
  }

  static bool _listEquals(List<int> a, List<int> b) =>
      a.length == b.length &&
      List.generate(a.length, (i) => a[i] == b[i]).every((e) => e);

  final NetworkTransactionRepository transactions;
  final RecordNetworkTransaction recordTransaction;
}
