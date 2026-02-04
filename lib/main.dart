import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_v2ray_client/flutter_v2ray.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/subscription_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => V2RayController()),
      ],
      child: const V2RayApp(),
    ),
  );
}

// --- App Theme & Configuration ---
class AppColors {
  static const Color background = Color(0xFF121212);
  static const Color surface = Color(0xFF1E1E1E);
  static const Color neonTeal = Color(0xFF00FFC2); // Electric Teal
  static const Color neonPurple = Color(0xFFBC13FE); // Cyberpunk Purple
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xB3FFFFFF);
  static const Color error = Color(0xFFFF3366);
}

class V2RayApp extends StatelessWidget {
  const V2RayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'V2Ray Elite',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: AppColors.background,
        primaryColor: AppColors.neonTeal,
        brightness: Brightness.dark,
        textTheme:
            GoogleFonts.poppinsTextTheme(Theme.of(context).textTheme).apply(
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        ),
        colorScheme: const ColorScheme.dark(
          primary: AppColors.neonTeal,
          secondary: AppColors.neonPurple,
          surface: AppColors.surface,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

// --- Logic / State Management ---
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
    _initialize();
  }

  Future<void> _initialize() async {
    await _initV2Ray();
    await loadSavedConfigs();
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
      
      // Load last selected config
      await _loadLastSelectedConfig(prefs);
    } catch (_) {}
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
    } catch (_) {}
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
    } catch (_) {}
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
    } catch (_) {}
  }

  Future<void> _saveListToPrefs(SharedPreferences prefs) async {
    final List<String> stringList =
        _savedConfigs.map((e) => jsonEncode(e)).toList();
    await prefs.setStringList('v2ray_configs', stringList);
  }

  Future<void> _loadLastSelectedConfig(SharedPreferences prefs) async {
    try {
      final lastConfig = prefs.getString('last_selected_config');
      print('DEBUG: Loading last config: $lastConfig');
      if (lastConfig != null && lastConfig.isNotEmpty) {
        _config = lastConfig.trim();
        _currentSubscriptionInfo = null;
        
        // Process config without calling setConfig to avoid saving again
        if (_config.startsWith("http://") || _config.startsWith("https://")) {
          _serverName = "FETCHING SUBSCRIPTION...";
          notifyListeners();
          try {
            final infoFuture = SubscriptionService.fetchSubscriptionInfo(_config);
            final result = await SubscriptionService.fetchSubscription(_config);
            _currentSubscriptionInfo = await infoFuture;
            if (result != null && result.configs.isNotEmpty) {
              final firstConfig = result.configs.first;
              _jsonConfig = firstConfig.jsonConfig;
              _serverName = firstConfig.remark;
            } else {
              _serverName = "SUB LOAD FAILED";
              _jsonConfig = "";
            }
          } catch (_) {
            _serverName = "SUB LOAD FAILED";
            _jsonConfig = "";
          }
        } else if (_config.startsWith("vless://") ||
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
          } catch (_) {
            _extractServerName(_config);
          }
        }
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _saveLastSelectedConfig(String config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('last_selected_config', config);
      print('DEBUG: Saved last config: ${config.length > 50 ? config.substring(0, 50) + "..." : config}');
    } catch (e) {
      print('DEBUG: Error saving last config: $e');
    }
  }

  Future<void> clearCurrentConfig() async {
    _config = "";
    _jsonConfig = "";
    _serverName = "VLESS // REALITY";
    
    // Clear last selected config
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('last_selected_config');
    } catch (_) {}
    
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
    
    // Save as last selected config (fire and forget)
    _saveLastSelectedConfig(_config);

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
      } catch (_) {
        _serverName = "SUB LOAD FAILED";
        _jsonConfig = "";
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
      } catch (_) {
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
    } catch (_) {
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

// --- UI Components ---

// Glassmorphism Container
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double opacity;
  final double blur;
  final EdgeInsetsGeometry? padding;

  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.opacity = 0.07,
    this.blur = 15,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding ?? const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(opacity),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: Colors.white.withOpacity(0.1),
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

// The Big Connect Button
class ConnectButton extends StatefulWidget {
  const ConnectButton({super.key});

  @override
  State<ConnectButton> createState() => _ConnectButtonState();
}

class _ConnectButtonState extends State<ConnectButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );

    _glowAnimation = Tween<double>(begin: 0.0, end: 10.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<V2RayController>();
    final isConnected = controller.state == AppConnectionState.connected;
    final isConnecting = controller.state == AppConnectionState.connecting;

    if (isConnected) {
      _controller.repeat(reverse: true);
    } else {
      _controller.reset();
    }

    IconData icon;
    String label;

    switch (controller.state) {
      case AppConnectionState.disconnected:
        icon = Icons.power_settings_new_rounded;
        label = "TAP TO CONNECT";
        break;
      case AppConnectionState.connecting:
        icon = Icons.settings_ethernet_rounded;
        label = "CONNECTING...";
        break;
      case AppConnectionState.connected:
        icon = Icons.shield_rounded;
        label = "SECURE";
        break;
    }

    return GestureDetector(
      onTap: () {
        if (!controller.hasConfig) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "Please enter or paste a configuration first!",
                style: GoogleFonts.poppins(color: Colors.white),
              ),
              backgroundColor: AppColors.error,
            ),
          );
          return;
        }
        controller.toggleConnection();
      },
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.background,
                  boxShadow: [
                    // Outer Glow
                    BoxShadow(
                      color: isConnected
                          ? AppColors.neonTeal.withOpacity(0.4)
                          : Colors.transparent,
                      blurRadius: 20 + _glowAnimation.value * 2,
                      spreadRadius: _glowAnimation.value,
                    ),
                    // Inner Glow
                    BoxShadow(
                      color: isConnected
                          ? AppColors.neonTeal.withOpacity(0.2)
                          : Colors.transparent,
                      blurRadius: 30,
                      spreadRadius: -10,
                      offset: const Offset(0, 0),
                      blurStyle: BlurStyle.inner, // Use standard BlurStyle
                    ),
                  ],
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isConnected
                        ? [
                            AppColors.neonTeal.withOpacity(0.8),
                            AppColors.neonTeal.withOpacity(0.2),
                          ]
                        : [
                            Colors.grey.shade800,
                            Colors.black,
                          ],
                  ),
                  border: Border.all(
                    color: isConnected
                        ? AppColors.neonTeal
                        : Colors.white.withOpacity(0.1),
                    width: 2,
                  ),
                ),
                child: Center(
                  child: isConnecting
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Icon(
                          icon,
                          size: 60,
                          color: Colors.white,
                        ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                label,
                style: GoogleFonts.montserrat(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 2.0,
                  color: isConnected
                      ? AppColors.neonTeal
                      : AppColors.textSecondary,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// --- Screens ---

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController configController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Initialize with current config from controller
    final controller = context.read<V2RayController>();
    if (controller.hasConfig) {
      configController.text = controller.currentConfig;
    }
  }

  @override
  void dispose() {
    configController.dispose();
    super.dispose();
  }

  void _promptSave(BuildContext context) {
    final controller = context.read<V2RayController>();
    if (!controller.hasConfig) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No configuration to save provided!")),
      );
      return;
    }

    final remarkController = TextEditingController(text: controller.serverName);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text("Save Configuration",
            style: GoogleFonts.poppins(color: Colors.white)),
        content: TextField(
          controller: remarkController,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: "Remark (Name)",
            labelStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
            enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white.withOpacity(0.2))),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () {
              controller.saveConfigToPrefs(
                remarkController.text,
                subscriptionInfo: controller.currentSubscriptionInfo,
              );
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Configuration saved!")),
              );
            },
            child:
                const Text("Save", style: TextStyle(color: AppColors.neonTeal)),
          ),
        ],
      ),
    );
  }

  void _showSavedConfigs(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => Consumer<V2RayController>(
          builder: (context, c, _) {
            final list = c.savedConfigs;
            if (list.isEmpty) {
              return Center(
                child: Text(
                  "No saved configurations.",
                  style: GoogleFonts.poppins(color: Colors.white54),
                ),
              );
            }
            return Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Text("Saved Configs",
                      style: GoogleFonts.montserrat(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white)),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: list.length,
                      itemBuilder: (ctx, i) {
                        final item = list[i];
                        final subInfo = c.getSubscriptionInfo(i);
                        final protocol = item['protocol'] ?? 'Unknown';
                        final isSubscription =
                            (item['config'] ?? '').startsWith('http');

                        return _buildConfigCard(
                          context: context,
                          controller: c,
                          index: i,
                          remark: item['remark'] ?? 'Unknown',
                          protocol: protocol,
                          config: item['config'] ?? '',
                          isSubscription: isSubscription,
                          subscriptionInfo: subInfo,
                          onTap: () {
                            configController.text = item['config'] ?? "";
                            c.setConfig(item['config'] ?? "");
                            Navigator.pop(ctx);
                          },
                          onDelete: () => c.deleteConfig(i),
                          onRefresh: isSubscription
                              ? () => c.refreshSubscriptionInfo(i)
                              : null,
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildConfigCard({
    required BuildContext context,
    required V2RayController controller,
    required int index,
    required String remark,
    required String protocol,
    required String config,
    required bool isSubscription,
    required SubscriptionInfo? subscriptionInfo,
    required VoidCallback onTap,
    required VoidCallback onDelete,
    VoidCallback? onRefresh,
  }) {
    return Card(
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.white.withOpacity(0.1)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getProtocolColor(protocol).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      protocol,
                      style: TextStyle(
                        color: _getProtocolColor(protocol),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      remark,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onRefresh != null)
                    IconButton(
                      icon: const Icon(Icons.refresh,
                          color: AppColors.neonTeal, size: 20),
                      onPressed: onRefresh,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                    ),
                  IconButton(
                    icon: const Icon(Icons.delete_rounded,
                        color: AppColors.error, size: 20),
                    onPressed: onDelete,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                  ),
                ],
              ),

              // Subscription Info (if available)
              if (subscriptionInfo != null) ...[
                const SizedBox(height: 12),
                _buildSubscriptionInfoWidget(subscriptionInfo),
              ] else if (isSubscription) ...[
                const SizedBox(height: 8),
                Text(
                  "Tap refresh to load subscription details",
                  style: TextStyle(
                      color: Colors.white.withOpacity(0.4), fontSize: 11),
                ),
              ],

              // Config preview
              const SizedBox(height: 8),
              Text(
                config.length > 50 ? "${config.substring(0, 50)}..." : config,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.3),
                  fontSize: 9,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubscriptionInfoWidget(SubscriptionInfo info) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status & Expiry Row
          Row(
            children: [
              _buildInfoChip(
                icon: Icons.check_circle_outline,
                label: "Status",
                value: info.status,
                color: info.isExpired ? AppColors.error : AppColors.neonTeal,
              ),
              const SizedBox(width: 12),
              _buildInfoChip(
                icon: Icons.event,
                label: "Expiry",
                value: info.formattedExpiry,
                color: info.isExpired ? AppColors.error : Colors.white70,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Usage Bar
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Usage: ${info.formattedUsed} / ${info.formattedTotal}",
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                  if (!info.isUnlimited)
                    Text(
                      "${(info.usagePercentage * 100).toStringAsFixed(1)}%",
                      style: TextStyle(
                        color: info.usagePercentage > 0.9
                            ? AppColors.error
                            : AppColors.neonTeal,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              if (!info.isUnlimited)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: info.usagePercentage,
                    backgroundColor: Colors.white.withOpacity(0.1),
                    valueColor: AlwaysStoppedAnimation(
                      info.usagePercentage > 0.9
                          ? AppColors.error
                          : AppColors.neonTeal,
                    ),
                    minHeight: 6,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Download/Upload Row
          Row(
            children: [
              Expanded(
                child: _buildTrafficInfo(
                  icon: Icons.arrow_downward,
                  label: "Downloaded",
                  value: info.formattedDownloaded,
                  color: Colors.greenAccent,
                ),
              ),
              Expanded(
                child: _buildTrafficInfo(
                  icon: Icons.arrow_upward,
                  label: "Uploaded",
                  value: info.formattedUploaded,
                  color: Colors.orangeAccent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      color: Colors.white.withOpacity(0.5), fontSize: 9)),
              Text(value,
                  style: TextStyle(
                      color: color, fontSize: 11, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrafficInfo({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Row(
      children: [
        Icon(icon, color: color, size: 12),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(
                    color: Colors.white.withOpacity(0.4), fontSize: 8)),
            Text(value,
                style: TextStyle(
                    color: Colors.white.withOpacity(0.8), fontSize: 10)),
          ],
        ),
      ],
    );
  }

  Color _getProtocolColor(String protocol) {
    switch (protocol.toLowerCase()) {
      case 'vless':
        return AppColors.neonTeal;
      case 'vmess':
        return AppColors.neonPurple;
      case 'trojan':
        return Colors.orangeAccent;
      case 'shadowsocks':
        return Colors.blueAccent;
      case 'subscription':
        return Colors.pinkAccent;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Ambient Background Gradients
          Positioned(
            top: -100,
            right: -100,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.neonPurple.withOpacity(0.15),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            left: -50,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.neonTeal.withOpacity(0.1),
                ),
              ),
            ),
          ),

          // Main Content
          SafeArea(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Header
                  GlassContainer(
                    opacity: 0.05,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.bolt_rounded,
                                color: AppColors.neonTeal),
                            const SizedBox(width: 8),
                            Consumer<V2RayController>(
                              builder: (context, c, _) => SizedBox(
                                width: 150,
                                child: Text(
                                  c.serverName.toUpperCase(),
                                  style: GoogleFonts.montserrat(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 1.2,
                                    fontSize: 14,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Consumer<V2RayController>(
                          builder: (context, c, _) => InkWell(
                            onTap: () => c.refreshPing(),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.3),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white10),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.network_check_rounded,
                                      size: 14,
                                      color: c.state ==
                                              AppConnectionState.connected
                                          ? AppColors.neonTeal
                                          : Colors.grey),
                                  const SizedBox(width: 6),
                                  Text(
                                    c.ping,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (c.state ==
                                      AppConnectionState.connected) ...[
                                    const SizedBox(width: 4),
                                    const Icon(Icons.refresh_rounded,
                                        size: 12, color: Colors.white70),
                                  ]
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(),

                  // Big Connect Button
                  const Center(child: ConnectButton()),

                  const Spacer(),

                  // Stats Panel
                  Consumer<V2RayController>(
                    builder: (context, c, _) => AnimatedOpacity(
                      duration: const Duration(milliseconds: 500),
                      opacity:
                          c.state == AppConnectionState.connected ? 1.0 : 0.3,
                      child: GlassContainer(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildStatItem(Icons.arrow_downward_rounded,
                                "Download", c.download, AppColors.neonTeal),
                            Container(
                                width: 1, height: 40, color: Colors.white10),
                            _buildStatItem(Icons.arrow_upward_rounded, "Upload",
                                c.upload, AppColors.neonPurple),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Config Input
                  GlassContainer(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Row(
                      children: [
                        Icon(Icons.paste_rounded,
                            color: Colors.white.withOpacity(0.5), size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: configController,
                            onChanged: (val) =>
                                context.read<V2RayController>().setConfig(val),
                            style: GoogleFonts.poppins(
                                color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              hintText: "vmess://...  vless://...",
                              hintStyle: TextStyle(
                                  color: Colors.white.withOpacity(0.3)),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.content_paste_rounded,
                              color: AppColors.neonTeal),
                          onPressed: () async {
                            final data =
                                await Clipboard.getData(Clipboard.kTextPlain);
                            if (data != null && data.text != null) {
                              configController.text = data.text!;
                              context
                                  .read<V2RayController>()
                                  .setConfig(data.text!);
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded,
                              color: AppColors.neonTeal),
                          onPressed: () async {
                            final result = await Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) =>
                                      const QRScannerScreen()),
                            );
                            if (result != null && result is String) {
                              configController.text = result;
                              context.read<V2RayController>().setConfig(result);
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.save_rounded,
                              color: AppColors.neonPurple),
                          onPressed: () => _promptSave(context),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 10),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => _showSavedConfigs(context),
                      icon: const Icon(Icons.bookmarks_rounded,
                          size: 18, color: Colors.white70),
                      label: Text(
                        "Saved Configurations",
                        style: GoogleFonts.poppins(
                            color: Colors.white70, fontSize: 13),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        backgroundColor: Colors.white.withOpacity(0.05),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(
      IconData icon, String label, String value, Color color) {
    return Column(
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withOpacity(0.6),
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: GoogleFonts.montserrat(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

// --- QR Scanner Screen ---
class QRScannerScreen extends StatefulWidget {
  const QRScannerScreen({super.key});

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen>
    with WidgetsBindingObserver {
  MobileScannerController? _controller;
  bool _scanned = false;
  bool _isDisposed = false;
  bool _isCameraActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    if (_isDisposed) return;

    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      returnImage: false,
      autoStart: false, // Don't auto start - we control it manually
    );

    if (mounted && !_isDisposed) {
      setState(() {});
      // Start camera after controller is ready
      await _startCamera();
    }
  }

  Future<void> _startCamera() async {
    if (_controller == null || _isDisposed || _isCameraActive) return;
    try {
      await _controller!.start();
      _isCameraActive = true;
    } catch (_) {}
  }

  Future<void> _stopCamera() async {
    if (_controller == null || !_isCameraActive) return;
    try {
      await _controller!.stop();
      _isCameraActive = false;
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Handle app lifecycle - stop camera when app is paused/inactive
    if (_controller == null || _isDisposed) return;

    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        _stopCamera();
        break;
      case AppLifecycleState.resumed:
        if (!_scanned && !_isDisposed) {
          _startCamera();
        }
        break;
      default:
        break;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _fullCleanup();
    super.dispose();
  }

  Future<void> _fullCleanup() async {
    if (_controller != null) {
      try {
        if (_isCameraActive) {
          await _controller!.stop();
          _isCameraActive = false;
        }
        await _controller!.dispose();
      } catch (_) {}
      _controller = null;
    }
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    // Prevent multiple scans and processing after dispose
    if (_scanned || _isDisposed) return;

    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      if (barcode.rawValue != null && barcode.rawValue!.isNotEmpty) {
        _scanned = true;
        final scannedValue = barcode.rawValue!;

        await _stopCamera();

        if (mounted && !_isDisposed) {
          Navigator.pop(context, scannedValue);
        }
        return;
      }
    }
  }

  Future<void> _handleBack() async {
    if (_isDisposed) return;
    _scanned = true;
    await _stopCamera();
    if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text("Scan QR Code",
              style: GoogleFonts.montserrat(color: Colors.white)),
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _handleBack,
          ),
        ),
        backgroundColor: Colors.black,
        body: _controller != null
            ? MobileScanner(
                controller: _controller!,
                onDetect: _onDetect,
              )
            : const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
      ),
    );
  }
}
