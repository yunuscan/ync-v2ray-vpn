import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/v2ray_controller.dart';
import '../constants/app_colors.dart';
import '../widgets/glass_container.dart';
import '../widgets/connect_button.dart';
import 'qr_scanner_screen.dart';
import '../services/subscription_service.dart';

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
                            if (data != null &&
                                data.text != null &&
                                context.mounted) {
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
                            if (result != null &&
                                result is String &&
                                context.mounted) {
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
