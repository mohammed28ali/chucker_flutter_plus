import 'dart:io';
import 'dart:convert';
import 'package:chucker_flutter_plus/src/features/network_inspector/data/datasources/local/network_transaction_local_data_source.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/data/repositories/network_transaction_repository_impl.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/domain/entities/network_transaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory hiveDirectory;
  setUpAll(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('chucker_hive_test');
  });
  NetworkTransaction transaction(String id, DateTime startedAt) =>
      NetworkTransaction(
        id: id,
        startedAt: startedAt,
        completedAt: startedAt.add(const Duration(milliseconds: 10)),
        method: 'GET',
        uri: Uri.parse('https://example.com/$id'),
        statusCode: 200,
        requestHeaders: const {'accept': 'application/json'},
        responseHeaders: const {'content-type': 'application/json'},
        responseBody: const {'ok': true},
      );

  test('keeps the newest records within its configured capacity', () async {
    final repository = NetworkTransactionRepositoryImpl(
      NetworkTransactionLocalDataSource(
        initializeHive: () async => Hive.init(hiveDirectory.path),
      ),
      maximumEntries: 2,
    );
    final first = DateTime.utc(2025);

    await repository.save(transaction('one', first));
    await repository.save(
      transaction('two', first.add(const Duration(seconds: 1))),
    );
    await repository.save(
      transaction('three', first.add(const Duration(seconds: 2))),
    );

    final records = await repository.getAll();

    expect(records.map((record) => record.id), ['three', 'two']);
  });

  test('clears persisted records', () async {
    final repository = NetworkTransactionRepositoryImpl(
      NetworkTransactionLocalDataSource(
        initializeHive: () async => Hive.init(hiveDirectory.path),
      ),
    );
    await repository.save(transaction('one', DateTime.utc(2025)));

    await repository.clear();

    expect(await repository.getAll(), isEmpty);
  });

  test('serializes 100 parallel saves without dropping records', () async {
    final repository = NetworkTransactionRepositoryImpl(
      NetworkTransactionLocalDataSource(
        initializeHive: () async => Hive.init(hiveDirectory.path),
      ),
      maximumEntries: 200,
    );
    await repository.clear();
    final at = DateTime.utc(2025);
    await Future.wait([
      for (var i = 0; i < 100; i++)
        repository.save(
          transaction('parallel-$i', at.add(Duration(seconds: i))),
        ),
    ]);

    expect(await repository.getAll(), hasLength(100));
  });

  test(
    'keeps existing truncation flags and caps UTF-8 at a character boundary',
    () async {
      final dataSource = NetworkTransactionLocalDataSource(
        maximumBodyBytes: 9,
        initializeHive: () async => Hive.init(hiveDirectory.path),
      );
      final repository = NetworkTransactionRepositoryImpl(dataSource);
      await repository.clear();
      final at = DateTime.utc(2025);
      await repository.save(
        NetworkTransaction(
          id: 'unicode',
          startedAt: at,
          completedAt: at,
          method: 'POST',
          uri: Uri.parse('https://example.com/unicode'),
          statusCode: 200,
          requestHeaders: const {},
          responseHeaders: const {},
          rawRequestBody: 'مرحبا🙂OK',
          rawResponseBody: 'kept',
          requestBodyTruncated: true,
          responseBodyTruncated: true,
        ),
      );

      final saved = (await repository.getAll()).single;
      expect(saved.requestBodyTruncated, isTrue);
      expect(saved.responseBodyTruncated, isTrue);
      expect(utf8.encode(saved.rawRequestBody!).length, lessThanOrEqualTo(9));
      expect(
        () => utf8.decode(utf8.encode(saved.rawRequestBody!)),
        returnsNormally,
      );
    },
  );
}
