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
  int maximumEntries;
  Duration? retention;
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
    var index = await _localDataSource.readIndex();
    if (!await _localDataSource.indexIsConsistent) {
      await _localDataSource.rebuildIndex(await _localDataSource.readAll());
      index = await _localDataSource.readIndex();
    }
    final previousKey = index[transaction.id]?['endpointKey'] as String?;
    await _localDataSource.put(NetworkTransactionModel.fromEntity(transaction));
    await _localDataSource.updateIndex(transaction);
    index = await _localDataSource.readIndex();
    final entries = index.entries.toList()
      ..sort(
        (a, b) => (b.value['startedAt'] as int).compareTo(
          a.value['startedAt'] as int,
        ),
      );
    final cutoff = retention == null
        ? null
        : DateTime.now().subtract(retention!).millisecondsSinceEpoch;
    final retainedIds = <String>{};
    for (final entry in entries) {
      final startedAt = entry.value['startedAt'] as int;
      if (cutoff != null && startedAt < cutoff) continue;
      if (retainedIds.length >= maximumEntries) continue;
      retainedIds.add(entry.key);
    }
    final affectedKeys = <String>{
      transaction.endpointKey,
      if (previousKey != null) previousKey,
    };
    for (final entry in entries) {
      if (!retainedIds.contains(entry.key)) {
        final key = entry.value['endpointKey'] as String?;
        if (key != null) affectedKeys.add(key);
        await _localDataSource.delete(entry.key);
        await _localDataSource.deleteIndex(entry.key);
      }
    }
    await _localDataSource.refreshMetricsFromIndex(affectedKeys: affectedKeys);
  });

  @override
  Future<Duration?> getEndpointAverageDuration(
    NetworkTransaction transaction,
  ) => _localDataSource.endpointAverageDuration(transaction);

  @override
  Future<void> delete(String id) => _queued(() async {
    var index = await _localDataSource.readIndex();
    if (!await _localDataSource.indexIsConsistent) {
      await _localDataSource.rebuildIndex(await _localDataSource.readAll());
      index = await _localDataSource.readIndex();
    }
    final key = index[id]?['endpointKey'] as String?;
    await _localDataSource.delete(id);
    if (key != null) {
      await _localDataSource.refreshMetricsFromIndex(affectedKeys: {key});
    }
  });

  @override
  Future<void> deleteMany(Iterable<String> ids) => _queued(() async {
    var index = await _localDataSource.readIndex();
    if (!await _localDataSource.indexIsConsistent) {
      await _localDataSource.rebuildIndex(await _localDataSource.readAll());
      index = await _localDataSource.readIndex();
    }
    final keys = <String>{};
    for (final id in ids.toSet()) {
      final key = index[id]?['endpointKey'] as String?;
      if (key != null) keys.add(key);
      await _localDataSource.delete(id);
    }
    await _localDataSource.refreshMetricsFromIndex(
      affectedKeys: keys.isEmpty ? null : keys,
    );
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
}
