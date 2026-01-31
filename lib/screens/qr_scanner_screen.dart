import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:google_fonts/google_fonts.dart';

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
