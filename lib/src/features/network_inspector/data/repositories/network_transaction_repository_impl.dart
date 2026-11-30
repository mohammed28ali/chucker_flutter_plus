import '../../domain/entities/network_transaction.dart';
import '../../domain/repositories/network_transaction_repository.dart';
import '../datasources/local/network_transaction_local_data_source.dart';
import '../models/network_transaction_model.dart';

class NetworkTransactionRepositoryImpl implements NetworkTransactionRepository {
  NetworkTransactionRepositoryImpl(
    this._localDataSource, {
    this.maximumEntries = 100,
    this.retention,
  });

  final NetworkTransactionLocalDataSource _localDataSource;
  final int maximumEntries;
  final Duration? retention;
  Future<void> _writes = Future<void>.value();

  Future<T> _queued<T>(Future<T> Function() action) {
    final result = _writes.then((_) => action());
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  @override
  Future<List<NetworkTransaction>> getAll() async {
    final transactions = (await _localDataSource.readAll()).toList();
    transactions.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return _prune(transactions);
  }

  @override
  Future<void> save(NetworkTransaction transaction) => _queued(() async {
    if (maximumEntries <= 0) return;
    await _localDataSource.put(NetworkTransactionModel.fromEntity(transaction));
    await _localDataSource.addEndpointDuration(transaction);
    final transactions = (await _localDataSource.readAll())
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final retained = _prune(transactions).take(maximumEntries).toSet();
    for (final item in transactions) {
      if (!retained.contains(item)) await _localDataSource.delete(item.id);
    }
    await _refreshEndpointDurations();
  });

  @override
  Future<Duration?> getEndpointAverageDuration(
    NetworkTransaction transaction,
  ) => _localDataSource.endpointAverageDuration(transaction);

  @override
  Future<void> delete(String id) => _queued(() async {
    await _localDataSource.delete(id);
    await _refreshEndpointDurations();
  });

  @override
  Future<void> deleteMany(Iterable<String> ids) => _queued(() async {
    for (final id in ids.toSet()) {
      await _localDataSource.delete(id);
    }
    await _refreshEndpointDurations();
  });

  @override
  Future<void> clear() => _queued(_localDataSource.clear);

  @override
  Future<void> dispose() => _queued(_localDataSource.close);

  List<NetworkTransactionModel> _prune(List<NetworkTransactionModel> values) {
    final limit = retention;
    if (limit == null) return values;
    final cutoff = DateTime.now().subtract(limit);
    return values.where((value) => !value.startedAt.isBefore(cutoff)).toList();
  }

  Future<void> _refreshEndpointDurations() async {
    final saved = _prune(await _localDataSource.readAll());
    await _localDataSource.replaceEndpointDurations(saved);
  }
}
