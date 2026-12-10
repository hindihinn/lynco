import 'dart:async';
import 'dart:io' show InternetAddress;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import '../config/supabase_config.dart';

/// Memantau status jaringan perangkat secara real-time menggunakan `connectivity_plus`
/// dan memverifikasi konektivitas internet aktual (DNS lookup ringan ke host Supabase).
class ConnectivityService {
  final Connectivity _connectivity;
  final bool _useMockMode;
  bool _isOnline;

  final StreamController<bool> _statusController =
      StreamController<bool>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _sub;

  ConnectivityService({
    Connectivity? connectivity,
    bool mockMode = false,
    bool initialOnline = false,
  })  : _connectivity = connectivity ?? Connectivity(),
        _useMockMode = mockMode,
        _isOnline = initialOnline;

  bool get isOnline => _isOnline;

  /// Stream yang hanya emit saat status berubah (online <-> offline)
  Stream<bool> get onStatusChanged => _statusController.stream;

  Future<void> startMonitoring() async {
    if (_useMockMode) return;
    await checkNow();
    _sub?.cancel();
    _sub = _connectivity.onConnectivityChanged.listen((results) async {
      final hasInterface =
          results.any((r) => r != ConnectivityResult.none);
      if (!hasInterface) {
        _emitIfChanged(false);
        return;
      }
      final reachable = await _probeInternetAccess();
      _emitIfChanged(reachable);
    });
  }

  Future<bool> checkNow() async {
    if (_useMockMode) return _isOnline;
    try {
      final results = await _connectivity.checkConnectivity();
      final hasInterface =
          results.any((r) => r != ConnectivityResult.none);
      if (!hasInterface) {
        _emitIfChanged(false);
        return false;
      }
      final reachable = await _probeInternetAccess();
      _emitIfChanged(reachable);
      return reachable;
    } catch (e) {
      debugPrint('Connectivity check error: $e');
      _emitIfChanged(false);
      return false;
    }
  }

  /// Hanya untuk unit testing simulasi perubahan jaringan offline <-> online
  void setMockOnline(bool online) {
    _emitIfChanged(online);
  }

  void _emitIfChanged(bool next) {
    if (_isOnline != next) {
      _isOnline = next;
      if (!_statusController.isClosed) {
        _statusController.add(next);
      }
    }
  }

  Future<bool> _probeInternetAccess() async {
    if (kIsWeb) return true;
    try {
      final uri = Uri.tryParse(SupabaseConfig.normalizedUrl);
      final host = (uri != null && uri.host.isNotEmpty)
          ? uri.host
          : 'supabase.co';
      final result = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _sub?.cancel();
    _statusController.close();
  }
}
