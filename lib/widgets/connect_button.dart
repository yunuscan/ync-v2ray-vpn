import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/v2ray_controller.dart';
import '../constants/app_colors.dart';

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
