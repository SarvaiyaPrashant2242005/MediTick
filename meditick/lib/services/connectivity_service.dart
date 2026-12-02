import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

enum ConnectionStatus { online, offline, unknown }

class ConnectivityService {
  ConnectivityService({Connectivity? connectivity})
    : connectivity = connectivity ?? Connectivity();

  final Connectivity connectivity;
  Connectivity get _client => connectivity;

  ConnectionStatus _lastStatus = ConnectionStatus.unknown;
  ConnectionStatus get lastStatus => _lastStatus;

  Future<ConnectionStatus> checkStatus() async {
    try {
      final results = await _client.checkConnectivity();
      _lastStatus = _mapResults(results);
      return _lastStatus;
    } catch (_) {
      _lastStatus = ConnectionStatus.unknown;
      return _lastStatus;
    }
  }

  Stream<ConnectionStatus> watchStatus() async* {
    yield await checkStatus();
    await for (final results in _client.onConnectivityChanged) {
      _lastStatus = _mapResults(results);
      yield _lastStatus;
    }
  }

  ConnectionStatus _mapResults(List<ConnectivityResult> results) {
    if (results.isEmpty ||
        results.every((result) => result == ConnectivityResult.none)) {
      return ConnectionStatus.offline;
    }
    return ConnectionStatus.online;
  }
}
