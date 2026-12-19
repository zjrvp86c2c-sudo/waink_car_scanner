import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const WainkApp());
}

class WainkApp extends StatelessWidget {
  const WainkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WAINK Car Scanner',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF05070E),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00F0FF),
          secondary: Color(0xFFFF2A85),
        ),
      ),
      home: const ScannerHomeScreen(),
    );
  }
}

class ScannerHomeScreen extends StatefulWidget {
  const ScannerHomeScreen({super.key});

  @override
  State<ScannerHomeScreen> createState() => _ScannerHomeScreenState();
}

class _ScannerHomeScreenState extends State<ScannerHomeScreen> {
  final ImagePicker _picker = ImagePicker();
  File? _image;
  bool _isScanning = false;
  Map<String, dynamic>? _carData;
  List> _garage = [];
  String _apiKey = '';
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _apiKey = prefs.getString('gemini_api_key') ?? '';
      final savedGarage = prefs.getString('garage_list');
      if (savedGarage != null) {
        final decoded = jsonDecode(savedGarage) as List<dynamic>;
        _garage = decoded
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    });
  }

  Future<void> _saveApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gemini_api_key', key.trim());
    setState(() => _apiKey = key.trim());
  }

  Future<void> _saveToGarage(Map<String, dynamic> car) async {
    setState(() => _garage.insert(0, car));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('garage_list', jsonEncode(_garage));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF00F0FF),
          content: Text(
            'تمت إضافة ${car['name']} إلى الكراج! (+100 XP)',
            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
        ),
      );
    }
  }

  Future<void> _pickAndScanImage(ImageSource source) async {
    if (_apiKey.isEmpty) {
      _showApiKeyDialog();
      return;
    }

    final XFile? pickedFile = await _picker.pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 1024,
    );

    if (pickedFile == null) return;

    setState(() {
      _image = File(pickedFile.path);
      _isScanning = true;
      _carData = null;
    });

    await _analyzeCarWithGemini(_image!);
  }

  Future<void> _analyzeCarWithGemini(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);

      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$_apiKey',
      );

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {
                  'text':
                      'Identify the car in this image. Return ONLY valid JSON (no markdown, no backticks) with these exact keys: '
                      '"name" (brand, model, approx year), '
                      '"gta_name" (GTA equivalent or fictional Vice City style name), '
                      '"price" (estimated market price in USD string like "\$45,000"), '
                      '"engine" (engine spec), '
                      '"horsepower" (hp), '
                      '"top_speed" (km/h), '
                      '"drivetrain" (AWD/RWD/FWD), '
                      '"rarity" (Common, Uncommon, Rare, Legendary).'
                },
                {
                  'inline_data': {
                    'mime_type': 'image/jpeg',
                    'data': base64Image,
                  }
                }
              ]
            }
          ]
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final candidates = data['candidates'] as List<dynamic>;
        final content = candidates[0]['content'] as Map<String, dynamic>;
        final parts = content['parts'] as List<dynamic>;
        String text = parts[0]['text'] as String;
        text = text.replaceAll('```json', '').replaceAll('```', '').trim();
        final parsed = Map<String, dynamic>.from(jsonDecode(text) as Map);

        setState(() {
          _carData = parsed;
          _isScanning = false;
        });
      } else {
        throw Exception('API Error: ${response.statusCode}');
      }
    } catch (e) {
      setState(() => _isScanning = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFFF2A85),
            content: Text('فشل الفحص: تأكد من مفتاح API أو الصورة ($e)'),
          ),
        );
      }
    }
  }

  void _showApiKeyDialog() {
    final controller = TextEditingController(text: _apiKey);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF0E1324),
        title: const Text('إعداد مفتاح Gemini API', style: TextStyle(color: Color(0xFF00F0FF))),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'ألصق مفتاح API هنا...',
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF00F0FF))),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF2A85)),
            onPressed: () {
              _saveApiKey(controller.text);
              Navigator.pop(context);
            },
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF090D1A),
        title: const Text(
          'WAINK • CAR SCANNER',
          style: TextStyle(
            color: Color(0xFF00F0FF),
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Color(0xFFFF2A85)),
            onPressed: _showApiKeyDialog,
            tooltip: 'API Key Settings',
          ),
        ],
      ),
      body: _selectedIndex == 0 ? _buildScannerTab() : _buildGarageTab(),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF090D1A),
        selectedItemColor: const Color(0xFF00F0FF),
        unselectedItemColor: Colors.grey,
        currentIndex: _selectedIndex,
        onTap: (idx) => setState(() => _selectedIndex = idx),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.camera_alt), label: 'SCAN'),
          BottomNavigationBarItem(icon: Icon(Icons.directions_car), label: 'GARAGE'),
        ],
      ),
    );
  }

  Widget _buildScannerTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            height: 260,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFF0E1324),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF00F0FF).withValues(alpha: 0.5),
                width: 2,
              ),
            ),
            child: _image != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.file(_image!, fit: BoxFit.cover),
                  )
                : const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.qr_code_scanner, size: 70, color: Color(0xFF00F0FF)),
                      SizedBox(height: 12),
                      Text('وجّه الكاميرا نحو سيارة للفحص', style: TextStyle(color: Colors.white70)),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF2A85),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _isScanning ? null : () => _pickAndScanImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt, color: Colors.white),
                  label: const Text('فتح الكاميرا', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF00F0FF)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _isScanning ? null : () => _pickAndScanImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library, color: Color(0xFF00F0FF)),
                  label: const Text('من المعرض', style: TextStyle(color: Color(0xFF00F0FF))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_isScanning)
            const Column(
              children: [
                LinearProgressIndicator(color: Color(0xFF00F0FF), backgroundColor: Color(0xFF1A2238)),
                SizedBox(height: 10),
                Text('WAINKING IT... جاري تحليل المركبة', style: TextStyle(color: Color(0xFF00F0FF))),
              ],
            ),
          if (_carData != null && !_isScanning) _buildResultCard(_carData!),
        ],
      ),
    );
  }

  Widget _buildResultCard(Map<String, dynamic> car) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1324),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFF2A85), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            car['name']?.toString() ?? 'Unknown Vehicle',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          Text(
            'GTA Equivalent: ${car['gta_name'] ?? 'N/A'}',
            style: const TextStyle(color: Color(0xFF00F0FF), fontSize: 14),
          ),
          const Divider(color: Colors.white24, height: 24),
          Text(
            'EST. VALUE: ${car['price'] ?? 'N/A'}',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF00FF9C)),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _specChip('Engine', car['engine']),
              _specChip('HP', car['horsepower']),
              _specChip('Top Speed', car['top_speed']),
              _specChip('Drivetrain', car['drivetrain']),
              _specChip('Rarity', car['rarity']),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00F0FF)),
              onPressed: () => _saveToGarage(car),
              icon: const Icon(Icons.add_circle, color: Colors.black),
              label: const Text(
                'ADD TO MY GARAGE (+100 XP)',
                style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _specChip(String label, dynamic value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2238),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('$label: ${value ?? 'N/A'}', style: const TextStyle(fontSize: 12, color: Colors.white)),
    );
  }

  Widget _buildGarageTab() {
    if (_garage.isEmpty) {
      return const Center(
        child: Text('الكراج فارغ! افحص سيارة وأضفها هنا.', style: TextStyle(color: Colors.white70)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _garage.length,
      itemBuilder: (context, index) {
        final car = _garage[index];
        return Card(
          color: const Color(0xFF0E1324),
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: const Icon(Icons.directions_car, color: Color(0xFF00F0FF), size: 32),
            title: Text(car['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${car['gta_name'] ?? ''} • ${car['price'] ?? ''}'),
            trailing: Text(car['rarity']?.toString() ?? '', style: const TextStyle(color: Color(0xFFFF2A85))),
          ),
        );
      },
    );
  }
}
