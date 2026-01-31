import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_v2ray_client/flutter_v2ray.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/subscription_service.dart';

enum AppConnectionState { disconnected, connecting, connected }

class V2RayController extends ChangeNotifier {
  late final V2ray _v2ray;

  AppConnectionState _state = AppConnectionState.disconnected;
  String _ping = "-";
  String _upload = "0 KB/s";
  String _download = "0 KB/s";
  String _config = "";
  String _jsonConfig = ""; // Store the JSON config
  String _serverName = "VLESS // REALITY";
  List<Map<String, String>> _savedConfigs = [];

  AppConnectionState get state => _state;
  String get ping => _ping;
  String get upload => _upload;
  String get download => _download;
  String get serverName => _serverName;
  bool get hasConfig => _config.isNotEmpty;
  String get currentConfig => _config; // Expose strictly for UI
  List<Map<String, String>> get savedConfigs => _savedConfigs;

  V2RayController() {
    _initV2Ray();
    loadSavedConfigs();
  }

  Future<void> _initV2Ray() async {
    _v2ray = V2ray(
      onStatusChanged: (status) => _updateStatus(status),
    );

    await _v2ray.initialize(
      notificationIconResourceType: "mipmap",
      notificationIconResourceName: "ic_launcher",
    );
  }

  // --- Persistence Methods ---

  Future<void> loadSavedConfigs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String>? list = prefs.getStringList('v2ray_configs');
      if (list != null) {
        _savedConfigs =
            list.map((e) => Map<String, String>.from(jsonDecode(e))).toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint("Error loading saved configs: $e");
    }
  }

  Future<void> saveConfigToPrefs(String remark,
      {SubscriptionInfo? subscriptionInfo}) async {
    if (_config.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final newEntry = <String, dynamic>{
        'remark': remark,
        'config': _config,
        'protocol': _getProtocolFromConfig(_config),
        'savedAt': DateTime.now().toIso8601String(),
      };

      // Add subscription info if available
      if (subscriptionInfo != null) {
        newEntry['subscriptionInfo'] = subscriptionInfo.toJson();
      }

      // Check duplicates (simple check by config string)
      bool exists = _savedConfigs.any((e) => e['config'] == _config);
      if (!exists) {
        _savedConfigs.add(Map<String, String>.from(newEntry
            .map((k, v) => MapEntry(k, v is String ? v : jsonEncode(v)))));
        await _saveListToPrefs(prefs);
        notifyListeners();
      }
    } catch (e) {
      debugPrint("Error saving config: $e");
    }
  }

  String _getProtocolFromConfig(String config) {
    if (config.startsWith("vless://")) return "VLESS";
    if (config.startsWith("vmess://")) return "VMess";
    if (config.startsWith("trojan://")) return "Trojan";
    if (config.startsWith("ss://")) return "Shadowsocks";
    if (config.startsWith("http")) return "Subscription";
    return "Unknown";
  }

  SubscriptionInfo? getSubscriptionInfo(int index) {
    if (index < 0 || index >= _savedConfigs.length) return null;
    final item = _savedConfigs[index];
    final infoJson = item['subscriptionInfo'];
    if (infoJson == null) return null;
    try {
      final decoded = infoJson.startsWith('{') ? jsonDecode(infoJson) : null;
      if (decoded != null) {
        return SubscriptionInfo.fromJson(decoded);
      }
    } catch (e) {
      debugPrint("Error parsing subscription info: $e");
    }
    return null;
  }

  Future<void> refreshSubscriptionInfo(int index) async {
    if (index < 0 || index >= _savedConfigs.length) return;
    final item = _savedConfigs[index];
    final config = item['config'] ?? '';

    if (config.startsWith('http')) {
      final info = await SubscriptionService.fetchSubscriptionInfo(config);
      if (info != null) {
        _savedConfigs[index]['subscriptionInfo'] = jsonEncode(info.toJson());
        final prefs = await SharedPreferences.getInstance();
        await _saveListToPrefs(prefs);
        notifyListeners();
      }
    }
  }

  Future<void> deleteConfig(int index) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (index >= 0 && index < _savedConfigs.length) {
        _savedConfigs.removeAt(index);
        await _saveListToPrefs(prefs);
        notifyListeners();
      }
    } catch (e) {
      debugPrint("Error deleting config: $e");
    }
  }

  Future<void> _saveListToPrefs(SharedPreferences prefs) async {
    final List<String> stringList =
        _savedConfigs.map((e) => jsonEncode(e)).toList();
    await prefs.setStringList('v2ray_configs', stringList);
  }

  Future<void> clearCurrentConfig() async {
    _config = "";
    _jsonConfig = "";
    _serverName = "VLESS // REALITY";
    notifyListeners();
  }

  // --- Connectivity Methods ---

  Future<void> refreshPing() async {
    if (_state != AppConnectionState.connected) return;
    _ping = "...";
    notifyListeners();
    try {
      final delay = await _v2ray.getServerDelay(
          url: 'http://www.google.com', config: _jsonConfig);
      _ping = "$delay ms";
    } catch (e) {
      _ping = "Error";
      debugPrint("Error refreshing ping: $e");
    }
    notifyListeners();
  }

  void _updateStatus(V2RayStatus status) {
    _upload = _formatSpeed(status.uploadSpeed);
    _download = _formatSpeed(status.downloadSpeed);
    notifyListeners();
  }

  String _formatSpeed(int speed) {
    if (speed > 1024 * 1024) {
      return "${(speed / (1024 * 1024)).toStringAsFixed(1)} MB/s";
    } else if (speed > 1024) {
      return "${(speed / 1024).toStringAsFixed(1)} KB/s";
    }
    return "$speed B/s";
  }

  void toggleConnection() async {
    if (_state == AppConnectionState.disconnected) {
      if (_jsonConfig.isEmpty && !_config.startsWith("http")) {
        return; // Modify check
      }
      await _startConnecting();
    } else {
      await _disconnect();
    }
  }

  // Current subscription info (for active config)
  SubscriptionInfo? _currentSubscriptionInfo;
  SubscriptionInfo? get currentSubscriptionInfo => _currentSubscriptionInfo;

  Future<void> setConfig(String config) async {
    if (config.isEmpty) return;
    _config = config.trim();
    _currentSubscriptionInfo = null;

    // Handle Subscription URL (HTTP/HTTPS)
    if (_config.startsWith("http://") || _config.startsWith("https://")) {
      _serverName = "FETCHING SUBSCRIPTION...";
      notifyListeners();

      try {
        // Fetch subscription info (status, usage, expiry) in parallel
        final infoFuture = SubscriptionService.fetchSubscriptionInfo(_config);
        final result = await SubscriptionService.fetchSubscription(_config);

        // Wait for info
        _currentSubscriptionInfo = await infoFuture;

        if (result != null && result.configs.isNotEmpty) {
          final firstConfig = result.configs.first;
          _jsonConfig = firstConfig.jsonConfig;
          _serverName = firstConfig.remark;
        } else {
          _serverName = "SUB LOAD FAILED";
          _jsonConfig = "";
        }
      } catch (e) {
        _serverName = "SUB LOAD FAILED";
        _jsonConfig = "";
        debugPrint("Error fetching subscription: $e");
      }
      notifyListeners();
      return;
    }

    // Use flutter_v2ray_client's built-in parser for protocol links
    if (_config.startsWith("vless://") ||
        _config.startsWith("vmess://") ||
        _config.startsWith("trojan://") ||
        _config.startsWith("ss://")) {
      try {
        final parser = V2ray.parseFromURL(_config);
        _serverName = parser.remark.isNotEmpty ? parser.remark : "V2Ray Server";

        parser.inbound['sniffing'] = {
          "enabled": true,
          "destOverride": ["http", "tls", "quic"],
          "metadataOnly": false,
          "routeOnly": false
        };
        parser.inbound['port'] = 10808;

        _jsonConfig = parser.getFullConfiguration();
        notifyListeners();
        return;
      } catch (e) {
        debugPrint("Parser failed: $e");
        // Parser failed, try extracting server name from URL
        _extractServerName(_config);
      }
    }
    notifyListeners();
  }

  void _extractServerName(String config) {
    if (config.startsWith("vless://") || config.startsWith("trojan://")) {
      try {
        final uri = Uri.parse(config);
        if (uri.fragment.isNotEmpty) {
          _serverName = Uri.decodeComponent(uri.fragment);
        } else {
          _serverName = "V2Ray Server";
        }
      } catch (_) {
        _serverName = "V2Ray Server";
      }
    } else if (config.startsWith("vmess://")) {
      _serverName = "VMess Server";
    } else {
      _serverName = "Unknown Server";
    }
  }

  Future<void> _startConnecting() async {
    if (_jsonConfig.isEmpty) {
      if (_config.startsWith("http")) {
        await setConfig(_config);
        if (_jsonConfig.isEmpty) {
          _state = AppConnectionState.disconnected;
          notifyListeners();
          return;
        }
      } else {
        _state = AppConnectionState.disconnected;
        notifyListeners();
        return;
      }
    }

    _state = AppConnectionState.connecting;
    notifyListeners();

    try {
      if (await Permission.notification.isDenied) {
        await Permission.notification.request();
      }

      if (await _v2ray.requestPermission()) {
        await _v2ray.startV2Ray(
          remark: _serverName,
          config: _jsonConfig,
          proxyOnly: false,
          notificationDisconnectButtonName: "Disconnect",
        );

        _state = AppConnectionState.connected;

        // Wait for Reality handshake
        await Future.delayed(const Duration(seconds: 2));

        // Test connection
        int delay = await _v2ray.getServerDelay(
          url: 'http://www.gstatic.com/generate_204',
          config: _jsonConfig,
        );

        if (delay == -1) {
          delay = await _v2ray.getServerDelay(
            url: 'http://cp.cloudflare.com',
            config: _jsonConfig,
          );
        }

        _ping = delay > 0 ? "$delay ms" : "Error";
      } else {
        _state = AppConnectionState.disconnected;
      }
    } catch (e) {
      debugPrint("Error starting connection: $e");
      _state = AppConnectionState.disconnected;
    }
    notifyListeners();
  }

  Future<void> _disconnect() async {
    await _v2ray.stopV2Ray();
    _state = AppConnectionState.disconnected;
    _ping = "-";
    _upload = "0 KB/s";
    _download = "0 KB/s";
    notifyListeners();
  }
}
