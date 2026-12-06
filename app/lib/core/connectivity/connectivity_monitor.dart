import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Contrato inyectable para monitorear conectividad real a Internet (`RNF-04`).
abstract interface class ConnectivityService implements Listenable {
  bool get isOnline;
  Future<bool> checkNow();
  void dispose();
}

/// Implementación real basada en `connectivity_plus` + verificación DNS rápida
/// para detectar interfaces sin salida real a Internet.
class NetworkConnectivityMonitor extends ChangeNotifier
    implements ConnectivityService {
  NetworkConnectivityMonitor({
    Connectivity? connectivity,
    Future<bool> Function()? reachabilityProbe,
    bool initialOnline = true,
  }) : _connectivity = connectivity ?? Connectivity(),
       _reachabilityProbe = reachabilityProbe ?? _defaultDnsProbe,
       _isOnline = initialOnline {
    _init();
  }

  final Connectivity _connectivity;
  final Future<bool> Function() _reachabilityProbe;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _isOnline;
  bool _disposed = false;

  @override
  bool get isOnline => _isOnline;

  static Future<bool> _defaultDnsProbe() async {
    try {
      final addrs = await InternetAddress.lookup(
        'www.googleapis.com',
      ).timeout(const Duration(seconds: 3));
      return addrs.isNotEmpty && addrs.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _init() async {
    await checkNow();
    if (_disposed) return;
    _sub = _connectivity.onConnectivityChanged.listen((results) async {
      if (results.isEmpty || results.contains(ConnectivityResult.none)) {
        _updateOnline(false);
      } else {
        await checkNow();
      }
    });
  }

  @override
  Future<bool> checkNow() async {
    try {
      final results = await _connectivity.checkConnectivity();
      if (results.isEmpty || results.contains(ConnectivityResult.none)) {
        _updateOnline(false);
        return false;
      }
      final reachable = await _reachabilityProbe();
      _updateOnline(reachable);
      return reachable;
    } catch (_) {
      _updateOnline(false);
      return false;
    }
  }

  void _updateOnline(bool next) {
    if (_disposed || _isOnline == next) return;
    _isOnline = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}

/// Implementación determinística en memoria para pruebas unitarias y de widgets.
class ControllableConnectivityService extends ChangeNotifier
    implements ConnectivityService {
  ControllableConnectivityService({bool initialOnline = true})
    : _isOnline = initialOnline;

  bool _isOnline;

  @override
  bool get isOnline => _isOnline;

  void setOnline(bool value) {
    if (_isOnline == value) return;
    _isOnline = value;
    notifyListeners();
  }

  @override
  Future<bool> checkNow() async => _isOnline;
}
