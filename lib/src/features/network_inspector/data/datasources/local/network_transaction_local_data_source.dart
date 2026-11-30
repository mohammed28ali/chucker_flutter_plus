import 'dart:convert';
import 'dart:typed_data';

import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:hive_ce/hive.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import '../../models/network_transaction_model.dart';
import 'chucker_hive.dart';

class NetworkTransactionLocalDataSource {
  NetworkTransactionLocalDataSource({
    this.typeId = 30001,
    this.maximumBodyBytes = 1024 * 1024,
    this.encryptionKey,
    this.initializeHive,
  });
  static const boxName = 'chucker_flutter_plus_requests';
  static const endpointMetricsBoxName = 'chucker_flutter_plus_endpoint_metrics';
  final int typeId;
  final int maximumBodyBytes;
  final List<int>? encryptionKey;
  final Future<void> Function()? initializeHive;
  LazyBox<NetworkTransactionModel>? _box;
  Box<Map>? _endpointMetricsBox;
  Future<void> _writes = Future<void>.value();

  Future<T> _queued<T>(Future<T> Function() operation) {
    final result = _writes.then((_) => operation());
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<LazyBox<NetworkTransactionModel>> get _open async {
    if (!ChuckerHive.initialized) {
      if (initializeHive != null) {
        await initializeHive!();
      } else {
        await ChuckerHive.initialize();
      }
      ChuckerHive.markInitialized();
    }
    if (!Hive.isAdapterRegistered(typeId)) {
      Hive.registerAdapter(_RequestLogAdapter(typeId));
    }
    return _box ??= await Hive.openLazyBox<NetworkTransactionModel>(
      boxName,
      encryptionCipher: encryptionKey == null
          ? null
          : HiveAesCipher(Uint8List.fromList(encryptionKey!)),
    );
  }

  Future<List<NetworkTransactionModel>> readAll() async {
    final box = await _open;
    final values = await Future.wait(box.keys.map((key) => box.get(key)));
    return values.whereType<NetworkTransactionModel>().toList();
  }

  Future<void> writeAll(List<NetworkTransactionModel> transactions) async {
    await _queued(() async {
      final box = await _open;
      final ids = transactions.map((e) => e.id).toSet();
      for (final key in box.keys.toList()) {
        if (!ids.contains(key)) await box.delete(key);
      }
      for (final transaction in transactions) {
        await box.put(transaction.id, _truncate(transaction));
      }
    });
  }

  Future<void> put(NetworkTransactionModel transaction) => _queued(() async {
    await (await _open).put(transaction.id, _truncate(transaction));
  });

  Future<void> addEndpointDuration(NetworkTransaction transaction) =>
      _queued(() async {
        await _open;
        final box = _endpointMetricsBox ??= await Hive.openBox<Map>(
          endpointMetricsBoxName,
        );
        final previous = box.get(transaction.endpointKey);
        final count = (previous?['count'] as int? ?? 0) + 1;
        final total =
            (previous?['totalMicroseconds'] as int? ?? 0) +
            transaction.duration.inMicroseconds;
        await box.put(transaction.endpointKey, {
          'count': count,
          'totalMicroseconds': total,
          'averageMicroseconds': (total / count).round(),
        });
      });

  Future<void> replaceEndpointDurations(
    Iterable<NetworkTransaction> transactions,
  ) => _queued(() async {
    await _open;
    final box = _endpointMetricsBox ??= await Hive.openBox<Map>(
      endpointMetricsBoxName,
    );
    final aggregates = <String, (int, int)>{};
    for (final transaction in transactions) {
      final current = aggregates[transaction.endpointKey] ?? (0, 0);
      aggregates[transaction.endpointKey] = (
        current.$1 + 1,
        current.$2 + transaction.duration.inMicroseconds,
      );
    }
    await box.clear();
    for (final entry in aggregates.entries) {
      final (count, total) = entry.value;
      await box.put(entry.key, {
        'count': count,
        'totalMicroseconds': total,
        'averageMicroseconds': (total / count).round(),
      });
    }
  });

  Future<Duration?> endpointAverageDuration(
    NetworkTransaction transaction,
  ) async {
    await _open;
    final box = _endpointMetricsBox ??= await Hive.openBox<Map>(
      endpointMetricsBoxName,
    );
    final average =
        box.get(transaction.endpointKey)?['averageMicroseconds'] as int?;
    return average == null ? null : Duration(microseconds: average);
  }

  Future<void> delete(String id) => _queued(() async {
    await (await _open).delete(id);
  });

  Future<void> clear() => _queued(() async {
    await (await _open).clear();
    final metrics = _endpointMetricsBox ??= await Hive.openBox<Map>(
      endpointMetricsBoxName,
    );
    await metrics.clear();
  });
  Future<void> close() async {
    await _writes;
    await _box?.close();
    await _endpointMetricsBox?.close();
    _box = null;
    _endpointMetricsBox = null;
  }

  NetworkTransactionModel _truncate(NetworkTransactionModel value) {
    final contentType = value.contentType?.toLowerCase() ?? '';
    if (contentType.startsWith('image/') || contentType.startsWith('video/')) {
      final media = _capMedia(value.rawResponseBody);
      final request = _cap(value.rawRequestBody);
      return NetworkTransactionModel.fromJson({
        ...value.toJson(),
        'rawResponseBody': media.$1,
        'rawRequestBody': request.$1,
        'requestBodyTruncated': value.requestBodyTruncated || request.$2,
        'responseBodyTruncated': value.responseBodyTruncated || media.$2,
      });
    }
    final request = _cap(value.rawRequestBody);
    final response = _cap(value.rawResponseBody);
    return NetworkTransactionModel.fromJson({
      ...value.toJson(),
      'rawRequestBody': request.$1,
      'rawResponseBody': response.$1,
      'requestBodyTruncated': value.requestBodyTruncated || request.$2,
      'responseBodyTruncated': value.responseBodyTruncated || response.$2,
    });
  }

  (String?, bool) _capMedia(String? value) {
    if (value == null) return (null, false);
    try {
      final encoded = value.startsWith('data:')
          ? value.substring(value.indexOf(',') + 1)
          : value;
      final bytes = base64Decode(encoded);
      if (bytes.length <= maximumBodyBytes) return (value, false);
    } on FormatException {
      // Preserve non-base64 media bodies only when their stored form is small.
      if (utf8.encode(value).length <= maximumBodyBytes) return (value, false);
    }
    return (null, true);
  }

  (String?, bool) _cap(String? value) {
    if (value == null || utf8.encode(value).length <= maximumBodyBytes) {
      return (value, false);
    }
    final bytes = utf8.encode(value);
    var end = maximumBodyBytes;
    while (end > 0 && (bytes[end] & 0xC0) == 0x80) {
      end--;
    }
    return (utf8.decode(bytes.sublist(0, end), allowMalformed: false), true);
  }
}

class _RequestLogAdapter extends TypeAdapter<NetworkTransactionModel> {
  const _RequestLogAdapter(this.typeId);
  @override
  final int typeId;
  @override
  NetworkTransactionModel read(BinaryReader reader) =>
      NetworkTransactionModel.fromJson(
        (reader.read() as Map).cast<String, Object?>(),
      );
  @override
  void write(BinaryWriter writer, NetworkTransactionModel value) =>
      writer.write(value.toJson());
}
