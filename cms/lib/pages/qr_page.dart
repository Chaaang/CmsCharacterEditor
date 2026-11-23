import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cms/state/models.dart';
import 'package:cms/state/printer_state.dart';
import 'package:cms/widgets/my_loading.dart';
import 'package:cms/widgets/my_message.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:niimbot_label_printer/niimbot_label_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../widgets/gradient_header.dart';

class QRPage extends StatefulWidget {
  const QRPage({super.key, required this.url, required this.characterDesign});
  static const String routeName = '/qr';

  final String url;
  final CharacterDesign characterDesign;

  @override
  State<QRPage> createState() => _QRPageState();
}

class _QRPageState extends State<QRPage> {
  // Password to access home - you can change this
  static const String _password = '8833';

  static const double _printerDpi = 203;
  static const double _millimetersPerInch = 25.4;
  // The B3S printhead is 72 mm (576 dots) wide; wider labels are clipped to it.
  static const int _maxPrintWidthDots = 576;
  static const double _contentGap = 8;
  static const double _minimumEdgePadding = 8;
  static const double _minimumFontSizeDots = 16;
  static const double _capitalHeightRatio = 0.7;
  static const double _defaultFontSizeMm = 2.5;
  // Defaults match the physical labels loaded in the B3S.
  static const double _defaultPaperWidthMm = 50;
  static const double _defaultPaperHeightMm = 80;
  static const double _defaultQrSizeMm = 40;

  final NiimbotLabelPrinter _niimbotLabelPrinterPlugin = NiimbotLabelPrinter();
  final TextEditingController _paperWidthController = TextEditingController(
    text: '$_defaultPaperWidthMm',
  );
  final TextEditingController _paperHeightController = TextEditingController(
    text: '$_defaultPaperHeightMm',
  );
  final TextEditingController _qrSizeController = TextEditingController(
    text: '$_defaultQrSizeMm',
  );

  List<BluetoothDevice> _devices = [];
  String macConnection = '';
  String deviceName = '';
  bool connecting = false;
  bool _isPrinting = false;
  bool rotate = false;
  bool invertColor = false;
  int density = 5;
  int labelType = 1;

  int _millimetersToDots(double millimeters) {
    return ((millimeters / _millimetersPerInch) * _printerDpi).round();
  }

  double _dotsToMillimeters(int dots) {
    return dots / _printerDpi * _millimetersPerInch;
  }

  @override
  void initState() {
    super.initState();
    macConnection = PrinterState.connectedMacAddress ?? '';
    deviceName = PrinterState.connectedPrinterName ?? 'Not Connected';
  }

  @override
  void dispose() {
    _paperWidthController.dispose();
    _paperHeightController.dispose();
    _qrSizeController.dispose();
    super.dispose();
  }

  ({double widthMm, double heightMm, double qrSizeMm}) _readPaperSettings() {
    final widthMm =
        double.tryParse(_paperWidthController.text.trim()) ??
        _defaultPaperWidthMm;
    final heightMm =
        double.tryParse(_paperHeightController.text.trim()) ??
        _defaultPaperHeightMm;
    final qrSizeMm =
        double.tryParse(_qrSizeController.text.trim()) ?? _defaultQrSizeMm;

    if (widthMm <= 0 || heightMm <= 0 || qrSizeMm <= 0) {
      throw StateError('Paper width, height and QR size must be greater than 0.');
    }
    if (widthMm > 72) {
      throw StateError(
        'Paper width cannot exceed 72 mm (B3S printhead maximum).',
      );
    }

    return (widthMm: widthMm, heightMm: heightMm, qrSizeMm: qrSizeMm);
  }

  // Load the last connected printer from paired devices
  // Future<void> _loadLastConnectedPrinter() async {
  //   try {
  //     // Check if currently connected - if so, we can try to identify the device later
  //     final bool isConnected = await _niimbotLabelPrinterPlugin.isConnected();
  //     if (isConnected) {
  //       // Printer is already connected, we'll try to reconnect to any available device if it disconnects
  //     }
  //   } catch (e) {
  //     debugPrint('Error loading last connected printer: $e');
  //   }
  // }

  // Show printer selection dialog (similar to name_page.dart)
  // Future<bool> _showPrinterSelectionDialog() async {
  //   try {
  //     final bool permissionIsGranted =
  //         await _niimbotLabelPrinterPlugin.requestPermissionGrant();

  //     if (!permissionIsGranted) {
  //       MessageUtils.showErrorMessage(
  //         context,
  //         'Bluetooth permission is required to connect to printer.',
  //       );
  //       return false;
  //     }

  //     final bool isBluetoothEnabled =
  //         await _niimbotLabelPrinterPlugin.bluetoothIsEnabled();
  //     if (!isBluetoothEnabled) {
  //       MessageUtils.showErrorMessage(context, 'Please turn on your Bluetooth');
  //       return false;
  //     }

  //     // Fetch paired devices
  //     final List<BluetoothDevice> devices =
  //         await _niimbotLabelPrinterPlugin.getPairedDevices();

  //     if (devices.isEmpty) {
  //       MessageUtils.showErrorMessage(
  //         context,
  //         'No paired devices found. Please pair a printer first.',
  //       );
  //       return false;
  //     }

  //     // Check current connection
  //     bool isCurrentlyConnected =
  //         await _niimbotLabelPrinterPlugin.isConnected();
  //     String? currentMacAddress;

  //     // First check shared state from name_page
  //     if (PrinterState.connectedMacAddress != null) {
  //       currentMacAddress = PrinterState.connectedMacAddress;
  //       // Try to find the device in the list to update _lastConnectedPrinter
  //       try {
  //         final matchedDevice = devices.firstWhere(
  //           (d) => d.address == PrinterState.connectedMacAddress,
  //         );
  //         _lastConnectedPrinter = matchedDevice;
  //       } catch (e) {
  //         // Device not found in list, but we have the MAC address
  //       }
  //     } else if (isCurrentlyConnected && _lastConnectedPrinter != null) {
  //       currentMacAddress = _lastConnectedPrinter!.address;
  //     }

  //     // Show dialog
  //     final bool? connected = await showDialog<bool>(
  //       context: context,
  //       builder: (BuildContext context) {
  //         return AlertDialog(
  //           title: const Center(child: Text('Select Bluetooth Printer')),
  //           content: SizedBox(
  //             width: double.maxFinite,
  //             child: ListView.builder(
  //               shrinkWrap: true,
  //               itemCount: devices.length,
  //               itemBuilder: (BuildContext context, int index) {
  //                 BluetoothDevice device = devices[index];
  //                 final isSelected = device.address == currentMacAddress;
  //                 return ListTile(
  //                   selected: isSelected,
  //                   title: Text(
  //                     device.name.isNotEmpty ? device.name : 'Unnamed',
  //                   ),
  //                   subtitle: Text(device.address),
  //                   trailing:
  //                       isSelected
  //                           ? const Text(
  //                             'Disconnect',
  //                             style: TextStyle(color: Colors.red),
  //                           )
  //                           : const Text(
  //                             'Connect',
  //                             style: TextStyle(color: Colors.blue),
  //                           ),
  //                   onTap: () async {
  //                     if (isSelected) {
  //                       // Already connected - disconnect it
  //                       LoadingDialog.show(context);
  //                       await _niimbotLabelPrinterPlugin.disconnect();
  //                       LoadingDialog.hide(context);

  //                       setState(() {
  //                         _lastConnectedPrinter = null;
  //                       });

  //                       // Clear shared state
  //                       PrinterState.clearConnection();

  //                       Navigator.of(context).pop(false);
  //                       return;
  //                     }

  //                     // Try to connect
  //                     LoadingDialog.show(context);
  //                     bool result = await _niimbotLabelPrinterPlugin.connect(
  //                       device,
  //                     );
  //                     LoadingDialog.hide(context);

  //                     if (result) {
  //                       _lastConnectedPrinter =
  //                           device; // Store for future reference
  //                       // Update shared state
  //                       PrinterState.setConnected(device.address, device.name);
  //                       Navigator.of(context).pop(true);
  //                     } else {
  //                       MessageUtils.showErrorMessage(
  //                         context,
  //                         'Failed to connect to printer',
  //                       );
  //                       Navigator.of(context).pop(false);
  //                     }
  //                   },
  //                 );
  //               },
  //             ),
  //           ),
  //           actions: [
  //             TextButton(
  //               onPressed: () {
  //                 Navigator.of(context).pop(false);
  //               },
  //               child: const Text('Cancel'),
  //             ),
  //           ],
  //         );
  //       },
  //     );

  //     return connected ?? false;
  //   } catch (e) {
  //     MessageUtils.showErrorMessage(
  //       context,
  //       'Error showing printer selection: ${e.toString()}',
  //     );
  //     return false;
  //   }
  // }

  Future<bool> selectPrinter() async {
    final bool permissionIsGranted =
        await _niimbotLabelPrinterPlugin.requestPermissionGrant();

    if (!permissionIsGranted) {
      MessageUtils.showErrorMessage(
        context,
        'Bluetooth permission is required to connect to printer.',
      );
      return false;
    }

    final bool isBluetoothEnabled =
        await _niimbotLabelPrinterPlugin.bluetoothIsEnabled();
    if (!isBluetoothEnabled) {
      MessageUtils.showErrorMessage(context, 'Please Turn on your Bluetooth');
      return false;
    }

    // Fetch paired devices
    final List<BluetoothDevice> result =
        await _niimbotLabelPrinterPlugin.getPairedDevices();
    _devices = result;

    if (_devices.isEmpty) {
      MessageUtils.showErrorMessage(
        context,
        'No paired devices found. Please pair a printer first.',
      );
      return false;
    }

    // Show dialog and wait for result
    final bool? connected = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Center(child: Text('Select Bluetooth Printer')),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _devices.length,
              itemBuilder: (BuildContext context, int index) {
                BluetoothDevice device = _devices[index];
                return ListTile(
                  selected: device.address == macConnection,
                  title: Text(device.name.isNotEmpty ? device.name : 'Unnamed'),
                  subtitle: Text(device.address),
                  trailing:
                      macConnection != device.address
                          ? const Text(
                            'Connect',
                            style: TextStyle(color: Colors.blue),
                          )
                          : const Text(
                            'Disconnect',
                            style: TextStyle(color: Colors.blue),
                          ),
                  onTap: () async {
                    if (connecting) return;
                    setState(() {
                      connecting = true;
                    });

                    // Check if already connected
                    if (macConnection == device.address) {
                      // If already connected, try to disconnect
                      await _niimbotLabelPrinterPlugin.disconnect();
                      setState(() {
                        macConnection =
                            ""; // Clear macConnection when disconnected
                        deviceName = 'Not Connected';
                        connecting = false;
                      });
                      // Clear connection from shared state
                      PrinterState.clearConnection();
                      Navigator.of(
                        context,
                      ).pop(false); // Return false (disconnected)
                      return;
                    }

                    // If not connected, try to connect
                    LoadingDialog.show(context);
                    bool result = await _niimbotLabelPrinterPlugin.connect(
                      device,
                    );
                    LoadingDialog.hide(context);

                    if (result) {
                      setState(() {
                        macConnection =
                            device.address; // Set macConnection on success
                        deviceName = device.name;
                        connecting = false;
                      });
                      // Store connection in shared state
                      PrinterState.setConnected(device.address, device.name);
                      Navigator.of(
                        context,
                      ).pop(true); // Return true (connected)
                    } else {
                      MessageUtils.showErrorMessage(
                        context,
                        'Error Connecting',
                      );
                      Navigator.of(
                        context,
                      ).pop(false); // Return false (connection failed)
                    }
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(false); // Return false (cancelled)
              },
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );

    return connected ?? false;
  }

  Future<void> _showPasswordDialog() async {
    final passwordController = TextEditingController();

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        String? errorMessage;

        return StatefulBuilder(
          builder:
              (context, setDialogState) => AlertDialog(
                title: const Text('Enter Password'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: passwordController,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        border: const OutlineInputBorder(),
                        errorText: errorMessage,
                      ),
                      onSubmitted: (value) {
                        _validatePassword(
                          value,
                          passwordController,
                          setDialogState,
                          (msg) {
                            errorMessage = msg;
                          },
                        );
                      },
                      autofocus: true,
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () {
                      _validatePassword(
                        passwordController.text,
                        passwordController,
                        setDialogState,
                        (msg) {
                          errorMessage = msg;
                        },
                      );
                    },
                    child: const Text('Submit'),
                  ),
                ],
              ),
        );
      },
    );
  }

  void _validatePassword(
    String enteredPassword,
    TextEditingController controller,
    StateSetter setDialogState,
    void Function(String?) setErrorMessage,
  ) {
    if (enteredPassword.isEmpty) {
      setDialogState(() {
        setErrorMessage('Password cannot be empty');
      });
      return;
    }

    if (enteredPassword == _password) {
      Navigator.pop(context); // Close password dialog
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      setDialogState(() {
        setErrorMessage('Incorrect password');
      });
      controller.clear();
      // Show error message
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Incorrect password. Please try again.'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _printQRCode() async {
    if (kIsWeb) {
      MessageUtils.showErrorMessage(
        context,
        'Printer is not available on web.',
      );
      return;
    }

    if (_isPrinting) return;
    setState(() => _isPrinting = true);
    var loadingIsVisible = false;

    try {
      final isConnected = await _niimbotLabelPrinterPlugin.isConnected();
      if (!isConnected) {
        throw StateError(
          'Printer is not connected. Use the printer icon to connect first.',
        );
      }
      if (!mounted) return;

      LoadingDialog.show(context);
      loadingIsVisible = true;
      await _printQrLabelInternal(widget.url);
      if (mounted) {
        LoadingDialog.hide(context);
        loadingIsVisible = false;
        MessageUtils.showSuccessMessage(
          context,
          'QR Code printed successfully!',
        );
      }
    } on StateError catch (error) {
      if (mounted) {
        if (loadingIsVisible) LoadingDialog.hide(context);
        MessageUtils.showErrorMessage(context, error.message);
      }
    } catch (error) {
      if (mounted) {
        if (loadingIsVisible) LoadingDialog.hide(context);
        MessageUtils.showErrorMessage(context, 'Printing failed: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      } else {
        _isPrinting = false;
      }
    }
  }

  Future<void> _printQrLabelInternal(String qrData) async {
    ui.Image? labelImage;
    ui.Image? blackAndWhiteImage;
    try {
      final settings = _readPaperSettings();
      final paperWidthDots = min(
        _millimetersToDots(settings.widthMm),
        _maxPrintWidthDots,
      );
      final paperHeightDots = _millimetersToDots(settings.heightMm);

      labelImage = await createLabelImage(
        qrData: qrData,
        paperWidth: paperWidthDots,
        paperHeight: paperHeightDots,
        qrSizeMm: settings.qrSizeMm,
      );
      blackAndWhiteImage = await convertToBlackAndWhite(labelImage);

      final byteData = await blackAndWhiteImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) {
        throw StateError('Could not create print data.');
      }

      final printData = PrintData(
        data: byteData.buffer.asUint8List().toList(),
        width: blackAndWhiteImage.width,
        height: blackAndWhiteImage.height,
        rotate: rotate,
        invertColor: invertColor,
        density: density,
        labelType: labelType,
      );

      debugPrint(
        'NIIMBOT SEND: '
        'paper=${settings.widthMm}x${settings.heightMm}mm, '
        'qr=${settings.qrSizeMm}mm, '
        'width=${printData.width}, '
        'height=${printData.height}, '
        'rotate=${printData.rotate}, '
        'invert=${printData.invertColor}, '
        'density=${printData.density}, '
        'labelType=${printData.labelType}, '
        'bytes=${printData.data.length}',
      );

      // This is the only send() call in the page's active print path.
      final printed = await _niimbotLabelPrinterPlugin
          .send(printData)
          .timeout(const Duration(seconds: 25));
      if (!printed) {
        throw StateError('The printer did not confirm the label.');
      }
    } on PlatformException catch (error) {
      switch (error.code) {
        case 'NO_PAPER':
          throw StateError('The printer has no paper.');
        case 'COVER_OPEN':
          throw StateError('The printer cover is open.');
        case 'PRINTER_BUSY':
          throw StateError('The printer is busy.');
        case 'PRINT_TIMEOUT':
          throw StateError('The printer did not finish the label.');
        case 'NOT_CONNECTED':
          throw StateError('The printer is not connected.');
        default:
          throw StateError(error.message ?? 'Printing failed: ${error.code}');
      }
    } on TimeoutException {
      throw StateError('The printer did not respond.');
    } finally {
      blackAndWhiteImage?.dispose();
      labelImage?.dispose();
    }
  }

  ui.Paragraph _buildParagraph(String text, ui.TextStyle style, int width) {
    final paragraphStyle = ui.ParagraphStyle(textAlign: TextAlign.center);
    final paragraphBuilder = ui.ParagraphBuilder(paragraphStyle)
      ..pushStyle(style)
      ..addText(text);
    final paragraph = paragraphBuilder.build();
    paragraph.layout(ui.ParagraphConstraints(width: width.toDouble()));
    return paragraph;
  }

  Future<ui.Image> generateQRCodeImage(String qrData, int size) async {
    final validation = QrValidator.validate(
      data: qrData,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.L,
    );
    if (validation.status != QrValidationStatus.valid) {
      throw StateError('Invalid QR data.');
    }

    final painter = QrPainter.withQr(
      qr: validation.qrCode!,
      gapless: true,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Colors.black,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Colors.black,
      ),
    );
    return painter.toImage(size.toDouble());
  }

  /// Builds a full-label bitmap like qrphoto: opaque white paper, QR + optional
  /// text centered as one content block (not each item separately).
  Future<ui.Image> createLabelImage({
    required String qrData,
    required int paperWidth,
    required int paperHeight,
    required double qrSizeMm,
  }) async {
    final availableWidth = max(
      1,
      (paperWidth - (_minimumEdgePadding * 2)).floor(),
    );
    final availableHeight = max(
      1,
      (paperHeight - (_minimumEdgePadding * 2)).floor(),
    );

    final fontSize = max(
      _minimumFontSizeDots,
      _millimetersToDots(_defaultFontSizeMm / _capitalHeightRatio).toDouble(),
    );
    final textStyle = ui.TextStyle(
      color: Colors.black,
      fontSize: fontSize,
      fontWeight: ui.FontWeight.w900,
    );
    final textOutlineStyle = ui.TextStyle(
      fontSize: fontSize,
      fontWeight: ui.FontWeight.w900,
      foreground: Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.5, fontSize / 14)
        ..strokeJoin = StrokeJoin.round,
    );

    final texts = <String>[
      if (widget.characterDesign.characterName.trim().isNotEmpty)
        widget.characterDesign.characterName.trim(),
      if (widget.characterDesign.userName.trim().isNotEmpty)
        widget.characterDesign.userName.trim(),
    ];
    final paragraphs = [
      for (final text in texts)
        _buildParagraph(text, textStyle, availableWidth),
    ];
    final outlineParagraphs = [
      for (final text in texts)
        _buildParagraph(text, textOutlineStyle, availableWidth),
    ];

    final qrSize = _millimetersToDots(qrSizeMm);
    final maxQrDots = min(availableWidth, availableHeight);
    if (qrSize > maxQrDots) {
      final maxQrMm = max(0, _dotsToMillimeters(maxQrDots).floor());
      throw StateError(
        'The QR size is ${qrSizeMm.toStringAsFixed(0)} mm, but the biggest QR '
        'that fits on this label is $maxQrMm mm.',
      );
    }

    var textBlockHeight = 0.0;
    var visibleLineCount = 0;
    for (final paragraph in paragraphs) {
      final nextHeight = textBlockHeight + _contentGap + paragraph.height;
      if (qrSize + nextHeight > availableHeight) break;
      textBlockHeight = nextHeight;
      visibleLineCount++;
    }

    final qrImage = await generateQRCodeImage(qrData, qrSize);
    final totalContentHeight = qrSize + textBlockHeight;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, paperWidth.toDouble(), paperHeight.toDouble()),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, paperWidth.toDouble(), paperHeight.toDouble()),
      Paint()..color = Colors.white,
    );

    // Centre the complete visible content block, matching qrphoto.
    var currentY = ((paperHeight - totalContentHeight) / 2).floorToDouble();

    canvas.drawImage(
      qrImage,
      Offset(
        ((paperWidth - qrSize) / 2).floorToDouble(),
        currentY.floorToDouble(),
      ),
      Paint()..filterQuality = FilterQuality.none,
    );
    currentY += qrSize;

    final textX = (paperWidth - availableWidth) / 2;
    for (var i = 0; i < visibleLineCount; i++) {
      currentY += _contentGap;
      canvas.drawParagraph(outlineParagraphs[i], Offset(textX, currentY));
      canvas.drawParagraph(paragraphs[i], Offset(textX, currentY));
      currentY += paragraphs[i].height;
    }

    final picture = recorder.endRecording();
    try {
      return await picture.toImage(paperWidth, paperHeight);
    } finally {
      picture.dispose();
      qrImage.dispose();
    }
  }

  Future<ui.Image> convertToBlackAndWhite(ui.Image image) async {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) {
      throw StateError('Could not read label pixels.');
    }
    final Uint8List pixels = byteData.buffer.asUint8List();

    for (int i = 0; i < pixels.length; i += 4) {
      final r = pixels[i];
      final g = pixels[i + 1];
      final b = pixels[i + 2];

      final gray = (r + g + b) ~/ 3;
      final bw = gray < 160 ? 0 : 255;

      pixels[i] = bw; // R
      pixels[i + 1] = bw; // G
      pixels[i + 2] = bw; // B
      pixels[i + 3] = 255;
    }

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      image.width,
      image.height,
      ui.PixelFormat.rgba8888,
      (ui.Image img) => completer.complete(img),
    );
    return completer.future;
  }

  Widget _buildMmField({
    required TextEditingController controller,
    required String label,
  }) {
    return TextField(
      controller: controller,
      enabled: !_isPrinting,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: '$label (mm)',
        labelStyle: const TextStyle(color: Colors.white70),
        filled: true,
        fillColor: Colors.white.withOpacity(0.08),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.white24),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.white),
        ),
      ),
    );
  }

  Future<bool> _onWillPop() async {
    // Show exit confirmation dialog
    final shouldExit = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Exit?'),
            content: const Text('Are you sure you want to exit?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('Exit'),
              ),
            ],
          ),
    );

    return shouldExit ?? false;
  }

  Future<bool> requestNearbyDevicesPermission(BuildContext context) async {
    var scanStatus = await Permission.bluetoothScan.status;
    var connectStatus = await Permission.bluetoothConnect.status;

    // Already granted
    if (scanStatus.isGranted && connectStatus.isGranted) {
      return true;
    }

    // Permanently denied → go to settings
    if (scanStatus.isPermanentlyDenied || connectStatus.isPermanentlyDenied) {
      await openAppSettings();
      return false;
    }

    // Show explanation dialog first
    bool proceed = await showPermissionExplanationDialog(context);
    if (!proceed) return false;

    // Request permissions
    scanStatus = await Permission.bluetoothScan.request();
    connectStatus = await Permission.bluetoothConnect.request();

    // Return true only if both granted
    return scanStatus.isGranted && connectStatus.isGranted;
  }

  Future<bool> showPermissionExplanationDialog(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder:
              (context) => AlertDialog(
                title: const Text("Bluetooth Permission Needed"),
                content: const Text(
                  "This app needs Bluetooth access to connect and print to your device. "
                  "Please allow the permission when prompted.",
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text("Cancel"),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text("Continue"),
                  ),
                ],
              ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (!didPop) {
          final shouldExit = await _onWillPop();
          if (shouldExit && mounted) {
            Navigator.of(context).pop();
          }
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF5522A3),
        appBar: AppBar(
          backgroundColor: const Color(0xFF5522A3),
          actions: [
            IconButton(
              onPressed: () async {
                bool granted = await requestNearbyDevicesPermission(context);
                if (granted) {
                  await selectPrinter();
                }
              },
              icon: const Icon(Icons.print_outlined, color: Colors.white),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              const GradientHeader(text: 'Your Design is Ready!', fontSize: 30),
              const SizedBox(height: 8),
              const Center(
                child: Text(
                  'Scan the QR code to view your creation',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ),
              const SizedBox(height: 40),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.2),
                                  blurRadius: 20,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: QrImageView(
                              data: widget.url,
                              version: QrVersions.auto,
                              size: 280.0,
                              backgroundColor: Colors.white,
                              errorCorrectionLevel: QrErrorCorrectLevel.M,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Label size (mm)',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  deviceName.isEmpty
                                      ? 'Not Connected'
                                      : deviceName,
                                  style: TextStyle(
                                    color:
                                        macConnection.isEmpty
                                            ? Colors.orangeAccent
                                            : Colors.lightGreenAccent,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildMmField(
                                        controller: _paperWidthController,
                                        label: 'Width',
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildMmField(
                                        controller: _paperHeightController,
                                        label: 'Height',
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildMmField(
                                        controller: _qrSizeController,
                                        label: 'QR',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: SelectableText(
                              widget.url,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 32),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              ElevatedButton.icon(
                                onPressed: _isPrinting ? null : _printQRCode,
                                icon: const Icon(Icons.print),
                                label: Text(
                                  _isPrinting ? 'Printing...' : 'Print QR Code',
                                ),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 32,
                                    vertical: 16,
                                  ),
                                  backgroundColor: Colors.white,
                                  foregroundColor: const Color(0xFF5522A3),
                                  textStyle: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: _showPasswordDialog,
                                icon: const Icon(Icons.home),
                                label: const Text('Back to Home'),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 32,
                                    vertical: 16,
                                  ),
                                  backgroundColor: Colors.white,
                                  foregroundColor: const Color(0xFF5522A3),
                                  textStyle: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
