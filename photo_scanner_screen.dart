import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'database_helper.dart';

class ScannedMatchBox {
  final String number;
  final Rect boundingBox;
  final bool isMatchedInDb;
  final String? dbHistory;

  ScannedMatchBox({
    required this.number,
    required this.boundingBox,
    required this.isMatchedInDb,
    this.dbHistory,
  });
}

class PhotoScannerScreen extends StatefulWidget {
  const PhotoScannerScreen({super.key});

  @override
  State<PhotoScannerScreen> createState() => _PhotoScannerScreenState();
}

class _PhotoScannerScreenState extends State<PhotoScannerScreen> {
  File? _selectedImage;
  ui.Image? _decodedImage;
  List<ScannedMatchBox> _scannedBoxes = [];
  bool _isScanning = false;

  final ImagePicker _picker = ImagePicker();
  final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

  @override
  void dispose() {
    _textRecognizer.close();
    super.dispose();
  }

  Future<void> _pickAndScanImage(ImageSource source) async {
    final XFile? pickedFile = await _picker.pickImage(source: source);
    if (pickedFile == null) return;

    setState(() {
      _isScanning = true;
      _selectedImage = File(pickedFile.path);
      _scannedBoxes = [];
    });

    final bytes = await _selectedImage!.readAsBytes();
    final decoded = await decodeImageFromList(bytes);

    final inputImage = InputImage.fromFile(_selectedImage!);
    final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);

    final RegExp fourDigitRegex = RegExp(r'\b\d{4}\b');
    final RegExp fullNumberRegex = RegExp(r'\b\d{2}[A-Z]\s?\d{5}\b');

    final List<Map<String, dynamic>> rawDetections = [];
    final Set<String> uniqueLast4Set = {};

    for (TextBlock block in recognizedText.blocks) {
      for (TextLine line in block.lines) {
        for (TextElement element in line.elements) {
          final text = element.text.trim();

          if (fourDigitRegex.hasMatch(text)) {
            uniqueLast4Set.add(text);
            rawDetections.add({
              'text': text,
              'last4': text,
              'rect': element.boundingBox,
            });
          } else if (RegExp(r'^\d{5}$').hasMatch(text)) {
            final last4 = text.substring(1);
            uniqueLast4Set.add(last4);
            rawDetections.add({
              'text': text,
              'last4': last4,
              'rect': element.boundingBox,
            });
          }
        }

        final fullMatch = fullNumberRegex.firstMatch(line.text);
        if (fullMatch != null) {
          final fullStr = fullMatch.group(0)!;
          final digitsOnly = fullStr.replaceAll(RegExp(r'[^0-9]'), '');
          if (digitsOnly.length >= 4) {
            final last4 = digitsOnly.substring(digitsOnly.length - 4);
            uniqueLast4Set.add(last4);
            rawDetections.add({
              'text': fullStr,
              'last4': last4,
              'rect': line.boundingBox,
            });
          }
        }
      }
    }

    final matchedHistoryMap = await DatabaseHelper.instance.getMatchedNumbersDetails(uniqueLast4Set.toList());

    final List<ScannedMatchBox> finalBoxes = rawDetections.map((item) {
      final last4 = item['last4'] as String;
      final isMatched = matchedHistoryMap.containsKey(last4);
      return ScannedMatchBox(
        number: item['text'] as String,
        boundingBox: item['rect'] as Rect,
        isMatchedInDb: isMatched,
        dbHistory: matchedHistoryMap[last4],
      );
    }).toList();

    setState(() {
      _decodedImage = decoded;
      _scannedBoxes = finalBoxes;
      _isScanning = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final matchedOnly = _scannedBoxes.where((b) => b.isMatchedInDb).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isScanning ? null : () => _pickAndScanImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Gallery থেকে ছবি'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isScanning ? null : () => _pickAndScanImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('Camera দিয়ে স্ক্যান'),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: _isScanning
              ? const Center(child: CircularProgressIndicator())
              : _selectedImage == null || _decodedImage == null
                  ? const Center(
                      child: Text(
                        'রেজাল্ট শিটের ছবি আপলোড করুন\nপুরোনো রেজাল্টের সাথে মিললে Highlight হবে',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : InteractiveViewer(
                      maxScale: 5.0,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: SizedBox(
                            width: _decodedImage!.width.toDouble(),
                            height: _decodedImage!.height.toDouble(),
                            child: Stack(
                              children: [
                                Image.file(_selectedImage!),
                                CustomPaint(
                                  size: Size(
                                    _decodedImage!.width.toDouble(),
                                    _decodedImage!.height.toDouble(),
                                  ),
                                  painter: HighlightPainter(_scannedBoxes),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
        ),
        if (_selectedImage != null && !_isScanning)
          Expanded(
            flex: 2,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                border: Border(top: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'মোট স্ক্যান: ${_scannedBoxes.length}টি | পুরোনো ডাটাবেসে মিলেছে: ${matchedOnly.length}টি',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: matchedOnly.isEmpty
                        ? const Center(child: Text('ছবির কোনো নম্বর পুরোনো ডাটাবেসে পাওয়া যায়নি।'))
                        : ListView.builder(
                            itemCount: matchedOnly.length,
                            itemBuilder: (context, index) {
                              final item = matchedOnly[index];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 6),
                                child: ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.check_circle, color: Colors.green),
                                  title: Text('নম্বর: ${item.number}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: Text(item.dbHistory ?? ''),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class HighlightPainter extends CustomPainter {
  final List<ScannedMatchBox> boxes;

  HighlightPainter(this.boxes);

  @override
  void paint(Canvas canvas, Size size) {
    final Paint matchedFill = Paint()
      ..color = Colors.greenAccent.withOpacity(0.35)
      ..style = PaintingStyle.fill;

    final Paint matchedBorder = Paint()
      ..color = Colors.green.shade800
      ..strokeWidth = 4.0
      ..style = PaintingStyle.stroke;

    final Paint scannedOnlyBorder = Paint()
      ..color = Colors.amber.withOpacity(0.5)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    for (var box in boxes) {
      if (box.isMatchedInDb) {
        canvas.drawRect(box.boundingBox, matchedFill);
        canvas.drawRect(box.boundingBox, matchedBorder);
      } else {
        canvas.drawRect(box.boundingBox, scannedOnlyBorder);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
