import '../entities/network_transaction.dart';

abstract interface class NetworkTransactionRepository {
  Future<List<NetworkTransaction>> getAll();

  Future<void> save(NetworkTransaction transaction);

  Future<Duration?> getEndpointAverageDuration(NetworkTransaction transaction);

  Future<void> delete(String id);

  Future<void> deleteMany(Iterable<String> ids);

  Future<void> clear();

  Future<void> dispose();
}
