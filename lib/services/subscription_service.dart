import 'dart:convert';
import 'dart:io';
import 'package:http/io_client.dart';
import 'package:flutter_v2ray_client/flutter_v2ray.dart';

class SubscriptionService {
  /// Fetches subscription info (status, usage, expiry) from panel
  static Future<SubscriptionInfo?> fetchSubscriptionInfo(String url) async {
    try {
      final uri = Uri.parse(url);

      // Create a custom HttpClient that trusts all certificates
      final ioc = HttpClient();
      ioc.badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
      ioc.connectionTimeout = const Duration(seconds: 15);
      final client = IOClient(ioc);

      // Try common info endpoints
      final baseUrl = '${uri.scheme}://${uri.host}:${uri.port}';
      final pathSegments = uri.pathSegments;

      // Extract subscription ID from path (e.g., /sub/3h2rnuiqba24stkg)
      String? subId;
      if (pathSegments.length >= 2 && pathSegments[0] == 'sub') {
        subId = pathSegments[1];
      }

      // Try different info endpoint patterns
      final infoEndpoints = [
        '$baseUrl/sub/$subId/info',
        '$baseUrl/api/v1/client/subscribe?token=$subId',
        '$baseUrl/api/v1/client/info?token=$subId',
        '$baseUrl/client/subscribe?token=$subId',
      ];

      for (final endpoint in infoEndpoints) {
        if (!endpoint.contains('null')) {
          try {
            final response = await client.get(Uri.parse(endpoint));
            if (response.statusCode == 200) {
              final data = jsonDecode(response.body);
              if (data is Map<String, dynamic>) {
                return _parseSubscriptionInfo(data, url);
              }
            }
          } catch (_) {
            continue;
          }
        }
      }

      // Try parsing from response headers of main subscription URL
      final mainResponse = await client.get(uri);
      if (mainResponse.statusCode == 200) {
        return _parseFromHeaders(mainResponse.headers, url);
      }
    } catch (_) {}
    return null;
  }

  static SubscriptionInfo? _parseSubscriptionInfo(
      Map<String, dynamic> data, String url) {
    try {
      // Handle different panel response formats
      final nested = data['data'] ?? data;

      return SubscriptionInfo(
        subscriptionUrl: url,
        status: _extractString(nested, ['status', 'state']) ?? 'Unknown',
        totalQuota: _extractBytes(
            nested, ['total', 'total_traffic', 'transfer_total', 'quota']),
        usedQuota: _extractBytes(nested, ['used', 'used_traffic', 'u', 'd']),
        downloaded: _extractBytes(nested, ['d', 'download', 'downloaded']),
        uploaded: _extractBytes(nested, ['u', 'upload', 'uploaded']),
        expiry: _extractDateTime(
            nested, ['expire', 'expired_at', 'expiry', 'expire_time']),
        lastOnline: _extractDateTime(
            nested, ['last_online', 'lastOnline', 'online_at']),
      );
    } catch (_) {}
    return null;
  }

  static SubscriptionInfo? _parseFromHeaders(
      Map<String, String> headers, String url) {
    // Some panels send info in response headers
    final profileInfo =
        headers['subscription-userinfo'] ?? headers['profile-update-interval'];
    if (profileInfo != null) {
      final parts = profileInfo.split(';').map((s) => s.trim()).toList();
      int? upload, download, total, expire;

      for (final part in parts) {
        final kv = part.split('=');
        if (kv.length == 2) {
          final key = kv[0].trim().toLowerCase();
          final value = int.tryParse(kv[1].trim());
          switch (key) {
            case 'upload':
              upload = value;
              break;
            case 'download':
              download = value;
              break;
            case 'total':
              total = value;
              break;
            case 'expire':
              expire = value;
              break;
          }
        }
      }

      if (upload != null || download != null || total != null) {
        return SubscriptionInfo(
          subscriptionUrl: url,
          status: total == 0 ? 'Unlimited' : 'Active',
          totalQuota: total ?? 0,
          usedQuota: (upload ?? 0) + (download ?? 0),
          downloaded: download ?? 0,
          uploaded: upload ?? 0,
          expiry: expire != null
              ? DateTime.fromMillisecondsSinceEpoch(expire * 1000)
              : null,
          lastOnline: null,
        );
      }
    }
    return null;
  }

  static String? _extractString(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      if (data.containsKey(key) && data[key] != null) {
        return data[key].toString();
      }
    }
    return null;
  }

  static int _extractBytes(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      if (data.containsKey(key) && data[key] != null) {
        final value = data[key];
        if (value is int) return value;
        if (value is double) return value.toInt();
        if (value is String) return int.tryParse(value) ?? 0;
      }
    }
    return 0;
  }

  static DateTime? _extractDateTime(
      Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      if (data.containsKey(key) && data[key] != null) {
        final value = data[key];
        if (value is int) {
          // Unix timestamp (seconds or milliseconds)
          if (value > 1000000000000) {
            return DateTime.fromMillisecondsSinceEpoch(value);
          }
          return DateTime.fromMillisecondsSinceEpoch(value * 1000);
        }
        if (value is String) {
          return DateTime.tryParse(value);
        }
      }
    }
    return null;
  }

  /// Fetches the subscription from the given URL and returns all valid configs.
  /// Supports: VLESS, VMess, Trojan, Shadowsocks
  static Future<SubscriptionResult?> fetchSubscription(String url) async {
    try {
      final uri = Uri.parse(url);

      // Create a custom HttpClient that trusts all certificates
      final ioc = HttpClient();
      ioc.badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
      ioc.connectionTimeout = const Duration(seconds: 15);
      final client = IOClient(ioc);

      final response = await client.get(uri);

      if (response.statusCode == 200) {
        // Decode Base64 body
        String decodedBody = _decodeSubscriptionBody(response.body);

        final lines = LineSplitter.split(decodedBody).toList();
        final List<SubscriptionConfig> configs = [];

        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;

          final config = _parseConfigLine(trimmed);
          if (config != null) {
            configs.add(config);
          }
        }

        if (configs.isNotEmpty) {
          return SubscriptionResult(
            configs: configs,
            rawContent: decodedBody,
          );
        }
      }
    } catch (_) {}
    return null;
  }

  /// Legacy method for backward compatibility - returns first config JSON
  static Future<String?> fetchAndParseFirst(String url) async {
    final result = await fetchSubscription(url);
    if (result != null && result.configs.isNotEmpty) {
      return result.configs.first.jsonConfig;
    }
    return null;
  }

  /// Decode subscription body (Base64 or plain text)
  static String _decodeSubscriptionBody(String body) {
    final trimmedBody = body.trim();

    // Try standard Base64
    try {
      return utf8.decode(base64Decode(trimmedBody));
    } catch (_) {}

    // Try URL-safe Base64
    try {
      return utf8.decode(base64Url.decode(trimmedBody));
    } catch (_) {}

    // Try Base64 with padding fix
    try {
      String padded = trimmedBody;
      while (padded.length % 4 != 0) {
        padded += '=';
      }
      return utf8.decode(base64Decode(padded));
    } catch (_) {}

    // Return as-is (plain text)
    return trimmedBody;
  }

  /// Parse a single config line and return SubscriptionConfig
  static SubscriptionConfig? _parseConfigLine(String line) {
    try {
      if (line.startsWith("vless://") ||
          line.startsWith("vmess://") ||
          line.startsWith("trojan://") ||
          line.startsWith("ss://")) {
        // Use flutter_v2ray_client's built-in parser
        final parser = V2ray.parseFromURL(line);

        // Configure inbound for tun2socks
        parser.inbound['port'] = 10808;
        parser.inbound['sniffing'] = {
          "enabled": true,
          "destOverride": ["http", "tls", "quic"],
          "metadataOnly": false,
          "routeOnly": false
        };

        final protocol = _getProtocolFromUrl(line);
        final remark = parser.remark.isNotEmpty
            ? parser.remark
            : "${protocol.toUpperCase()} Server";

        return SubscriptionConfig(
          protocol: protocol,
          remark: remark,
          originalUrl: line,
          jsonConfig: parser.getFullConfiguration(),
        );
      }
    } catch (_) {
      if (line.startsWith("vless://")) {
        try {
          final json = _parseVlessToJSON(line);
          if (json.isNotEmpty) {
            final remark = _extractRemark(line);
            return SubscriptionConfig(
              protocol: "vless",
              remark: remark,
              originalUrl: line,
              jsonConfig: json,
            );
          }
        } catch (_) {}
      }
    }
    return null;
  }

  static String _getProtocolFromUrl(String url) {
    if (url.startsWith("vless://")) return "vless";
    if (url.startsWith("vmess://")) return "vmess";
    if (url.startsWith("trojan://")) return "trojan";
    if (url.startsWith("ss://")) return "shadowsocks";
    return "unknown";
  }

  static String _extractRemark(String url) {
    try {
      final uri = Uri.parse(url);
      if (uri.fragment.isNotEmpty) {
        return Uri.decodeComponent(uri.fragment);
      }
    } catch (_) {}
    return "Server";
  }

  /// Fallback VLESS parser with Reality support
  static String _parseVlessToJSON(String vlessLink) {
    try {
      final uri = Uri.parse(vlessLink);

      // Extract Basic Components
      final uuid = uri.userInfo;
      final ip = uri.host;
      final port = uri.port;
      final query = uri.queryParameters;

      // Extract Query Params
      final security = query['security'] ?? 'none';
      final sni = query['sni'] ?? '';
      final pbk = query['pbk'] ?? '';
      final userFlow = query['flow'] ?? '';
      final sid = query['sid'] ?? '';
      final type = query['type'] ?? 'tcp';
      final fp = query['fp'] ?? 'chrome';
      final spx =
          query['spx'] != null ? Uri.decodeComponent(query['spx']!) : '';
      final headerType = query['headerType'] ?? 'none';

      // Build stream settings
      final streamSettings = <String, dynamic>{
        "network": type,
        "security": security,
      };

      // TCP Settings (needed for Reality with TCP)
      if (type == 'tcp') {
        streamSettings['tcpSettings'] = {
          "header": {
            "type": headerType,
          }
        };
      }

      // Add Reality Settings if security is 'reality'
      if (security == 'reality') {
        streamSettings['realitySettings'] = {
          "show": false,
          "fingerprint": fp,
          "serverName": sni,
          "publicKey": pbk,
          "shortId": sid,
          "spiderX": spx,
        };
      } else if (security == 'tls') {
        final alpn = query['alpn']?.split(',') ?? ['h2', 'http/1.1'];
        streamSettings['tlsSettings'] = {
          "serverName": sni.isNotEmpty ? sni : ip,
          "allowInsecure": false,
          "alpn": alpn,
          "fingerprint": fp,
        };
      }

      // WS Settings
      if (type == 'ws') {
        final host = query['host'] ?? ip;
        final path = query['path'] ?? '/';
        streamSettings['wsSettings'] = {
          "path": path,
          "headers": {"Host": host}
        };
      }

      // gRPC Settings
      if (type == 'grpc') {
        final serviceName = query['serviceName'] ?? query['sn'] ?? '';
        streamSettings['grpcSettings'] = {
          "serviceName": serviceName,
          "multiMode": query['mode'] == 'multi',
        };
      }

      // Build user object
      final userObj = <String, dynamic>{
        "id": uuid,
        "encryption": "none",
        "level": 0
      };

      // Only add flow if it exists and security requires it
      if (userFlow.isNotEmpty && (security == 'reality' || security == 'tls')) {
        userObj["flow"] = userFlow;
      }

      // Construct JSON Map
      final Map<String, dynamic> configMap = {
        "log": {"access": "", "error": "", "loglevel": "warning"},
        "inbounds": [
          {
            "tag": "socks",
            "port": 10808,
            "listen": "127.0.0.1",
            "protocol": "socks",
            "sniffing": {
              "enabled": true,
              "destOverride": ["http", "tls", "quic"],
              "routeOnly": false
            },
            "settings": {
              "auth": "noauth",
              "udp": true,
              "allowTransparent": false
            }
          },
          {
            "tag": "http",
            "port": 10809,
            "listen": "127.0.0.1",
            "protocol": "http",
            "sniffing": {
              "enabled": true,
              "destOverride": ["http", "tls"],
              "routeOnly": false
            },
            "settings": {"allowTransparent": false}
          }
        ],
        "outbounds": [
          {
            "tag": "proxy",
            "protocol": "vless",
            "settings": {
              "vnext": [
                {
                  "address": ip,
                  "port": port,
                  "users": [userObj]
                }
              ]
            },
            "streamSettings": streamSettings,
            "mux": {"enabled": false, "concurrency": -1}
          },
          {
            "tag": "direct",
            "protocol": "freedom",
            "settings": {"domainStrategy": "UseIP"}
          },
          {
            "tag": "block",
            "protocol": "blackhole",
            "settings": {
              "response": {"type": "http"}
            }
          }
        ],
        "dns": {
          "servers": ["8.8.8.8", "1.1.1.1", "208.67.222.222"],
          "queryStrategy": "UseIP"
        },
        "routing": {
          "domainStrategy": "IPIfNonMatch",
          "rules": [
            {
              "type": "field",
              "outboundTag": "direct",
              "ip": [
                "10.0.0.0/8",
                "172.16.0.0/12",
                "192.168.0.0/16",
                "127.0.0.0/8",
                "::1/128"
              ]
            },
            {
              "type": "field",
              "outboundTag": "direct",
              "domain": ["localhost"]
            },
            {"type": "field", "network": "tcp,udp", "outboundTag": "proxy"}
          ]
        }
      };

      return jsonEncode(configMap);
    } catch (_) {
      return "";
    }
  }
}

/// Result from subscription fetch containing all parsed configs
class SubscriptionResult {
  final List<SubscriptionConfig> configs;
  final String rawContent;

  SubscriptionResult({
    required this.configs,
    required this.rawContent,
  });

  /// Get the first config or null
  SubscriptionConfig? get first => configs.isNotEmpty ? configs.first : null;

  /// Get all configs of a specific protocol
  List<SubscriptionConfig> byProtocol(String protocol) {
    return configs.where((c) => c.protocol == protocol).toList();
  }
}

/// Single parsed configuration from subscription
class SubscriptionConfig {
  final String protocol;
  final String remark;
  final String originalUrl;
  final String jsonConfig;

  SubscriptionConfig({
    required this.protocol,
    required this.remark,
    required this.originalUrl,
    required this.jsonConfig,
  });

  @override
  String toString() => '$protocol: $remark';
}

/// Subscription account info (status, usage, expiry)
class SubscriptionInfo {
  final String subscriptionUrl;
  final String status;
  final int totalQuota; // bytes
  final int usedQuota; // bytes
  final int downloaded; // bytes
  final int uploaded; // bytes
  final DateTime? expiry;
  final DateTime? lastOnline;

  SubscriptionInfo({
    required this.subscriptionUrl,
    required this.status,
    required this.totalQuota,
    required this.usedQuota,
    required this.downloaded,
    required this.uploaded,
    this.expiry,
    this.lastOnline,
  });

  bool get isUnlimited =>
      totalQuota == 0 || status.toLowerCase() == 'unlimited';
  bool get hasExpiry => expiry != null;
  bool get isExpired => expiry != null && expiry!.isBefore(DateTime.now());

  double get usagePercentage {
    if (isUnlimited || totalQuota == 0) return 0;
    return (usedQuota / totalQuota).clamp(0.0, 1.0);
  }

  String get formattedTotal => isUnlimited ? '∞' : _formatBytes(totalQuota);
  String get formattedUsed => _formatBytes(usedQuota);
  String get formattedDownloaded => _formatBytes(downloaded);
  String get formattedUploaded => _formatBytes(uploaded);
  String get formattedExpiry {
    if (expiry == null) return 'No expiry';
    return '${expiry!.day}/${expiry!.month}/${expiry!.year}';
  }

  String get formattedLastOnline {
    if (lastOnline == null) return 'Unknown';
    return '${lastOnline!.day}/${lastOnline!.month}/${lastOnline!.year} ${lastOnline!.hour}:${lastOnline!.minute.toString().padLeft(2, '0')}';
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    var i = 0;
    double size = bytes.toDouble();
    while (size >= 1024 && i < suffixes.length - 1) {
      size /= 1024;
      i++;
    }
    return '${size.toStringAsFixed(2)} ${suffixes[i]}';
  }

  Map<String, dynamic> toJson() => {
        'subscriptionUrl': subscriptionUrl,
        'status': status,
        'totalQuota': totalQuota,
        'usedQuota': usedQuota,
        'downloaded': downloaded,
        'uploaded': uploaded,
        'expiry': expiry?.toIso8601String(),
        'lastOnline': lastOnline?.toIso8601String(),
      };

  factory SubscriptionInfo.fromJson(Map<String, dynamic> json) =>
      SubscriptionInfo(
        subscriptionUrl: json['subscriptionUrl'] ?? '',
        status: json['status'] ?? 'Unknown',
        totalQuota: json['totalQuota'] ?? 0,
        usedQuota: json['usedQuota'] ?? 0,
        downloaded: json['downloaded'] ?? 0,
        uploaded: json['uploaded'] ?? 0,
        expiry:
            json['expiry'] != null ? DateTime.tryParse(json['expiry']) : null,
        lastOnline: json['lastOnline'] != null
            ? DateTime.tryParse(json['lastOnline'])
            : null,
      );
}
