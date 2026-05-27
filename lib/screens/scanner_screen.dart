import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/firestore_service.dart';
import '../services/scanner_service.dart';

class ScannerArguments {
  const ScannerArguments({required this.familyId});

  final String familyId;
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key, required this.args});

  static const routeName = '/scanner';
  final ScannerArguments? args;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final ScannerService _scannerService = ScannerService();
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _mockBarcodeController = TextEditingController();
  final MobileScannerController _mobileScannerController =
      MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
  );
  bool _processing = false;

  @override
  void dispose() {
    _mobileScannerController.dispose();
    _mockBarcodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final familyId = widget.args?.familyId;
    return Scaffold(
      appBar: AppBar(title: const Text('Сканер штрихкода')),
      body: familyId == null
          ? const Center(child: Text('Не передан familyId'))
          : kIsWeb
              ? _buildWebMock(familyId)
              : _buildMobileScanner(familyId),
    );
  }

  Widget _buildMobileScanner(String familyId) {
    return Stack(
      children: [
        MobileScanner(
          controller: _mobileScannerController,
          onDetect: (capture) async {
            if (_processing) {
              return;
            }
            if (capture.barcodes.isEmpty) {
              return;
            }
            final barcode = capture.barcodes.first.rawValue?.trim();
            if (barcode == null || barcode.isEmpty) {
              return;
            }
            await _handleDetect(familyId, barcode);
          },
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: Center(
              child: Container(
                width: 260,
                height: 170,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 3,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ),
        if (_processing)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x66000000),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }

  Widget _buildWebMock(String familyId) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Сканер штрихкода',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text('Введите штрихкод и добавьте продукт в холодильник'),
          const SizedBox(height: 16),
          TextField(
            controller: _mockBarcodeController,
            decoration: const InputDecoration(
              labelText: 'Штрихкод',
              hintText: 'Введите штрихкод вручную',
            ),
            onSubmitted: (_) => _submitMockBarcode(familyId),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _processing ? null : () => _submitMockBarcode(familyId),
            icon: _processing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add_box_outlined),
            label: const Text('Добавить в холодильник'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitMockBarcode(String familyId) async {
    final barcode = _mockBarcodeController.text.trim();
    if (barcode.isEmpty) {
      return;
    }
    await _handleDetect(familyId, barcode);
  }

  Future<void> _handleDetect(String familyId, String barcode) async {
    if (_processing) {
      return;
    }
    setState(() {
      _processing = true;
    });
    try {
      final product = _scannerService.mapBarcodeToProduct(barcode);
      await _firestoreService.addProduct(familyId, product);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('«${product.name}» добавлен в холодильник')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка добавления: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _processing = false;
        });
      }
    }
  }
}
