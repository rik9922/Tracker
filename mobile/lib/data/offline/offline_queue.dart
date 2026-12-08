import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../data/api/api_client.dart';
import '../../data/api/goasplit_api.dart';
import '../../data/models/models.dart';

class QueuedOperation {
  const QueuedOperation({
    required this.id,
    required this.kind,
    required this.tripId,
    required this.createdAt,
    required this.idempotencyKey,
    required this.payload,
    this.files = const [],
    this.expenseId,
    this.attempts = 0,
    this.lastError,
  });

  final String id;
  final String kind; // 'expense' | 'settlement' | 'receipt'
  final int tripId;
  final String createdAt;
  final String idempotencyKey;
  final Map<String, dynamic> payload;
  final List<LocalAttachment> files;
  final int? expenseId;
  final int attempts;
  final String? lastError;

  QueuedOperation copyWith({
    int? attempts,
    String? lastError,
  }) =>
      QueuedOperation(
        id: id,
        kind: kind,
        tripId: tripId,
        createdAt: createdAt,
        idempotencyKey: idempotencyKey,
        payload: payload,
        files: files,
        expenseId: expenseId,
        attempts: attempts ?? this.attempts,
        lastError: lastError,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'tripId': tripId,
        'createdAt': createdAt,
        'idempotencyKey': idempotencyKey,
        'payload': payload,
        'files': files.map((f) => f.toJson()).toList(),
        'expenseId': expenseId,
        'attempts': attempts,
        'lastError': lastError,
      };

  factory QueuedOperation.fromJson(Map<String, dynamic> json) =>
      QueuedOperation(
        id: asString(json['id']),
        kind: asString(json['kind'], 'expense'),
        tripId: asInt(json['tripId']),
        createdAt: asString(json['createdAt']),
        idempotencyKey: asString(json['idempotencyKey']),
        payload: asMap(json['payload']),
        files: asList(json['files'])
            .map((e) => LocalAttachment.fromJson(asMap(e)))
            .toList(),
        expenseId: asIntOrNull(json['expenseId']),
        attempts: asInt(json['attempts']),
        lastError: asStringOrNull(json['lastError']),
      );
}

class OfflineQueueState {
  const OfflineQueueState({
    this.isOnline = true,
    this.flushing = false,
    this.items = const [],
  });

  final bool isOnline;
  final bool flushing;
  final List<QueuedOperation> items;

  int get pendingCount => items.length;
}

class OfflineQueueNotifier extends StateNotifier<OfflineQueueState> {
  OfflineQueueNotifier(this._api, this._userId)
      : super(const OfflineQueueState()) {
    _init();
  }

  final GoaSplitApi _api;
  final int? _userId;
  final _uuid = const Uuid();
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _disposed = false;

  String get _storageKey => 'goasplit.offline_queue.${_userId ?? 0}';

  Future<void> _init() async {
    try {
      final results = await Connectivity().checkConnectivity();
      final online = !results.every((r) => r == ConnectivityResult.none);
      if (!_disposed) {
        state = OfflineQueueState(
          isOnline: online,
          flushing: state.flushing,
          items: state.items,
        );
      }
      _sub = Connectivity().onConnectivityChanged.listen((list) {
        final nowOnline = !list.every((r) => r == ConnectivityResult.none);
        if (_disposed) return;
        final wasOffline = !state.isOnline;
        state = OfflineQueueState(
          isOnline: nowOnline,
          flushing: state.flushing,
          items: state.items,
        );
        if (nowOnline && wasOffline && state.items.isNotEmpty) {
          flush();
        }
      });
    } catch (_) {}

    if (_userId != null) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw) as List<dynamic>;
          final list = decoded
              .map((e) => QueuedOperation.fromJson(asMap(e)))
              .toList();
          if (!_disposed) {
            state = OfflineQueueState(
              isOnline: state.isOnline,
              flushing: false,
              items: list,
            );
            if (state.isOnline && list.isNotEmpty) {
              unawaited(flush());
            }
          }
        } catch (_) {}
      }
    }
  }

  Future<void> _save(List<QueuedOperation> items) async {
    if (_userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<LocalAttachment> _persistFile(LocalAttachment file) async {
    final docDir = await getApplicationDocumentsDirectory();
    final queueDir = Directory('${docDir.path}/goasplit/queue/${_userId ?? 0}');
    if (!await queueDir.exists()) {
      await queueDir.create(recursive: true);
    }
    final safe = file.name.replaceAll(RegExp(r'[^\w.-]+'), '_');
    final targetPath = '${queueDir.path}/${_uuid.v4()}-$safe';
    await File(file.path).copy(targetPath);
    return LocalAttachment(
      path: targetPath,
      name: file.name,
      mimeType: file.mimeType,
      sizeBytes: file.sizeBytes,
    );
  }

  Future<String> enqueueExpense({
    required int tripId,
    required Map<String, dynamic> payload,
    List<LocalAttachment> files = const [],
  }) async {
    final persisted = <LocalAttachment>[];
    for (final f in files) {
      persisted.add(await _persistFile(f));
    }
    final op = QueuedOperation(
      id: _uuid.v4(),
      kind: 'expense',
      tripId: tripId,
      createdAt: DateTime.now().toIso8601String(),
      idempotencyKey: _uuid.v4(),
      payload: payload,
      files: persisted,
    );
    final next = [...state.items, op];
    state = OfflineQueueState(
      isOnline: state.isOnline,
      flushing: state.flushing,
      items: next,
    );
    await _save(next);
    return op.id;
  }

  Future<String> enqueueSettlement({
    required int tripId,
    required Map<String, dynamic> payload,
    LocalAttachment? screenshot,
  }) async {
    final persisted = <LocalAttachment>[];
    if (screenshot != null) {
      persisted.add(await _persistFile(screenshot));
    }
    final op = QueuedOperation(
      id: _uuid.v4(),
      kind: 'settlement',
      tripId: tripId,
      createdAt: DateTime.now().toIso8601String(),
      idempotencyKey: _uuid.v4(),
      payload: payload,
      files: persisted,
    );
    final next = [...state.items, op];
    state = OfflineQueueState(
      isOnline: state.isOnline,
      flushing: state.flushing,
      items: next,
    );
    await _save(next);
    return op.id;
  }

  Future<void> discard(String opId) async {
    final removed = state.items.where((e) => e.id == opId).toList();
    for (final op in removed) {
      for (final f in op.files) {
        final file = File(f.path);
        if (await file.exists()) {
          await file.delete().catchError((_) => file);
        }
      }
    }
    final next = state.items.where((e) => e.id != opId).toList();
    state = OfflineQueueState(
      isOnline: state.isOnline,
      flushing: state.flushing,
      items: next,
    );
    await _save(next);
  }

  Future<int> flush() async {
    if (state.flushing || state.items.isEmpty) return 0;
    state = OfflineQueueState(
      isOnline: state.isOnline,
      flushing: true,
      items: state.items,
    );
    var synced = 0;
    final remaining = <QueuedOperation>[];

    for (final op in state.items) {
      try {
        if (op.kind == 'expense') {
          final receiptIds = <int>[
            ...asList(op.payload['receipt_ids']).map((e) => asInt(e)),
          ];
          for (final file in op.files) {
            final uploaded = await _api.uploadReceipt(op.tripId, file);
            receiptIds.add(uploaded.id);
          }
          await _api.createExpense(
            op.tripId,
            {
              ...op.payload,
              if (receiptIds.isNotEmpty) 'receipt_ids': receiptIds,
            },
            idempotencyKey: op.idempotencyKey,
          );
        } else if (op.kind == 'settlement') {
          await _api.createSettlement(
            op.tripId,
            op.payload,
            screenshot: op.files.firstOrNull,
            idempotencyKey: op.idempotencyKey,
          );
        } else if (op.kind == 'receipt' && op.files.isNotEmpty) {
          await _api.uploadReceipt(
            op.tripId,
            op.files.first,
            expenseId: op.expenseId,
          );
        }
        synced++;
        for (final f in op.files) {
          final file = File(f.path);
          if (await file.exists()) {
            await file.delete().catchError((_) => file);
          }
        }
      } on ApiException catch (e) {
        remaining.add(
          op.copyWith(attempts: op.attempts + 1, lastError: e.message),
        );
      } catch (e) {
        remaining.add(
          op.copyWith(attempts: op.attempts + 1, lastError: e.toString()),
        );
      }
    }

    if (!_disposed) {
      state = OfflineQueueState(
        isOnline: state.isOnline,
        flushing: false,
        items: remaining,
      );
      await _save(remaining);
    }
    return synced;
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
