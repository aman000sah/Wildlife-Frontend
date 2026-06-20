import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import '../services/api_service.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _latController          = TextEditingController();
  final _lngController          = TextEditingController();
  final _observationsController = TextEditingController();

  // ── Species dropdown ────────────────────────────────────────────────────────
  // NOTE: disabled whenever a photo is attached — see _pickedImage check
  // in the dropdown widget below. When a photo is present, the backend's
  // ML detection is the sole source of truth for species_reported, so the
  // dropdown's value is irrelevant and locked to avoid confusing the user
  // into thinking their manual pick will be used.
  String? _selectedSpecies;
  final List<String> _speciesList = [
    'Tiger',
    'Lion',
    'Elephant',
    'Wolf',
    'Leopard',
    'Dog',
  ];

  // ── Photo attachment (REAL — picked file + preview) ─────────────────────────
  final ImagePicker _picker = ImagePicker();
  XFile? _pickedImage;
  bool _isPickingImage = false;

  // ── ML species detection (from picked photo) ─────────────────────────────────
  // Populated automatically after a photo is picked, via /api/detect.
  // This is shown to the user as a preview of what the backend will store,
  // but the backend re-runs detection itself and is the actual authority —
  // this value is informational only, not submitted directly.
  String? _detectedSpecies;
  double? _detectedConfidence;
  bool _isDetecting = false;

  String _condition   = 'normal';
  bool _isLoading     = false;
  bool _isLocating    = false;
  String? _message;
  bool _success       = false;
  bool _locationSet   = false;

  double? _latitude;
  double? _longitude;

  final List<Map<String, dynamic>> _conditions = [
    {
      'value': 'normal',
      'label': 'Normal',
      'icon': Icons.check_circle_outline,
      'color': const Color(0xFF2D6A4F),
    },
    {
      'value': 'injured',
      'label': 'Injured',
      'icon': Icons.medical_services_outlined,
      'color': const Color(0xFFB05E2D),
    },
    {
      'value': 'rage',
      'label': 'Rage',
      'icon': Icons.warning_amber_rounded,
      'color': const Color(0xFFCC3333),
    },
    {
      'value': 'poached',
      'label': 'Suspicious',
      'icon': Icons.visibility_outlined,
      'color': const Color(0xFF2D6A8F),
    },
  ];

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  @override
  void dispose() {
    _latController.dispose();
    _lngController.dispose();
    _observationsController.dispose();
    super.dispose();
  }

  // ── GPS location fetch ──────────────────────────────────────────────────────
  Future<void> _getCurrentLocation() async {
    setState(() => _isLocating = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) setState(() { _isLocating = false; _message = 'Location services are disabled.'; });
        return;
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) setState(() { _isLocating = false; _message = 'Permission denied.'; });
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) setState(() { _isLocating = false; _message = 'Permission permanently denied.'; });
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 10), onTimeout: () => throw Exception('Location timed out'));
      if (mounted) {
        setState(() {
          _latitude  = position.latitude;
          _longitude = position.longitude;
          _latController.text = position.latitude.toStringAsFixed(6);
          _lngController.text = position.longitude.toStringAsFixed(6);
          _locationSet = true;
          _isLocating  = false;
          _message     = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _isLocating = false; _message = 'GPS error. Enter manually.'; });
    }
  }

  void _applyManualLocation() {
    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());
    if (lat == null || lng == null) { setState(() => _message = 'Enter valid coordinates.'); return; }
    setState(() { _latitude = lat; _longitude = lng; _locationSet = true; _message = null; });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('✅ Location set'), backgroundColor: Color(0xFF2D6A4F), behavior: SnackBarBehavior.floating),
    );
  }

  // ── Real image picking ───────────────────────────────────────────────────────
  Future<void> _pickImage(ImageSource source) async {
    setState(() => _isPickingImage = true);
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file != null && mounted) {
        setState(() {
          _pickedImage = file;
          _detectedSpecies = null;
          _detectedConfidence = null;
          _message = null;
        });
        // Auto-identify species from the photo (preview only — backend
        // re-runs detection itself and is the actual source of truth).
        await _detectSpeciesFromImage(file);
      }
    } catch (e) {
      if (mounted) setState(() => _message = 'Could not access camera/gallery: $e');
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  // ── ML species detection ─────────────────────────────────────────────────────
  Future<void> _detectSpeciesFromImage(XFile file) async {
    // ApiService.detectSpecies() takes a dart:io File, which needs a real
    // filesystem path. On Flutter Web, XFile.path is a blob: URL, so
    // detection preview isn't run there — submission still works fine
    // since the backend runs its own detection regardless.
    if (kIsWeb) return;

    setState(() => _isDetecting = true);
    try {
      final result = await ApiService.detectSpecies(File(file.path));
      if (result['error'] != null) {
        if (mounted) {
          setState(() => _message = 'Could not preview species — backend will still analyze the photo on submit.');
        }
        return;
      }
      final species = result['species_detected'] ?? result['species'];
      final confidence = result['confidence'];
      if (mounted && species != null) {
        setState(() {
          _detectedSpecies = species as String;
          _detectedConfidence = confidence != null ? (confidence as num).toDouble() : null;
        });
      } else if (mounted) {
        setState(() => _message = 'Could not preview species — backend will still analyze the photo on submit.');
      }
    } catch (e) {
      if (mounted) setState(() => _message = 'Species preview failed — backend will still analyze the photo on submit.');
    } finally {
      if (mounted) setState(() => _isDetecting = false);
    }
  }

  void _removeImage() {
    setState(() {
      _pickedImage = null;
      _detectedSpecies = null;
      _detectedConfidence = null;
    });
  }

  Future<void> _submitReport() async {
    // ✅ Dropdown is only meaningful when no photo is attached — the
    // backend overrides species_reported with its own ML detection
    // whenever an image is present, so we just need *some* value here
    // to satisfy the required form field in that case.
    final hasImage = _pickedImage != null;
    final speciesToSubmit = hasImage ? (_detectedSpecies ?? 'unknown') : _selectedSpecies;

    if (!hasImage && speciesToSubmit == null) {
      setState(() => _message = 'Select a species, or attach a photo for detection.');
      return;
    }
    if (_latitude == null || _longitude == null) { setState(() => _message = 'Set location.'); return; }
    setState(() { _isLoading = true; _message = null; });
    try {
      final result = await ApiService.submitReport(
        species:      speciesToSubmit!,
        condition:    _condition,
        latitude:     _latitude!,
        longitude:    _longitude!,
        observations: _observationsController.text.trim().isEmpty ? null : _observationsController.text.trim(),
        image: _pickedImage,
      );
      if (result['report_id'] != null) {
        setState(() { _success = true; _message = 'Report submitted!'; });
        Future.delayed(const Duration(seconds: 2), () { if (mounted) Navigator.pop(context); });
      } else {
        setState(() { _message = result['detail'] ?? result['error'] ?? 'Submission failed'; });
      }
    } catch (e) {
      setState(() => _message = 'Error: Check connection.');
    }
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final bool dropdownLocked = _pickedImage != null;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F4F3),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Color(0xFF1B1B1B)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            const Icon(Icons.pets, color: Color(0xFF2D6A4F), size: 18),
            const SizedBox(width: 8),
            Text(
              "WILD'S & SAFETY",
              style: TextStyle(
                color: const Color(0xFF2D6A4F),
                fontWeight: FontWeight.bold,
                fontSize: 14,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'New Field Report',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1B1B1B),
              ),
            ),
            const SizedBox(height: 20),

            if (_message != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: _success ? Colors.green.shade50 : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _success ? Colors.green.shade200 : Colors.orange.shade200),
                ),
                child: Text(
                  _message!,
                  style: TextStyle(color: _success ? Colors.green.shade800 : Colors.orange.shade800, fontSize: 12),
                ),
              ),
            ],

            _sectionLabel('WILDLIFE IDENTITY'),
            const SizedBox(height: 8),

            Row(
              children: [
                Expanded(
                  child: Opacity(
                    opacity: dropdownLocked ? 0.5 : 1.0,
                    child: Container(
                      height: 50,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: dropdownLocked ? const Color(0xFFF3F4F3) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFDDE2DF)),
                      ),
                      child: IgnorePointer(
                        ignoring: dropdownLocked,
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedSpecies,
                            hint: Text(
                              dropdownLocked ? 'Auto-detected from photo' : 'Select Species',
                              style: const TextStyle(color: Color(0xFF9E9E9E), fontSize: 13),
                            ),
                            isExpanded: true,
                            // null onChanged also visually/functionally disables
                            // the dropdown — IgnorePointer above is the backstop.
                            items: _speciesList.map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 13)))).toList(),
                            onChanged: dropdownLocked ? null : (val) => setState(() => _selectedSpecies = val),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: _isPickingImage ? null : () => _showPhotoBottomSheet(),
                  child: Container(
                    width: 50, height: 50,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2D6A4F),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _isPickingImage
                        ? const Center(
                      child: SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                    )
                        : (_pickedImage == null
                        ? const Icon(Icons.camera_alt_outlined, color: Colors.white, size: 22)
                        : (kIsWeb
                        ? Image.network(_pickedImage!.path, fit: BoxFit.cover)
                        : Image.file(File(_pickedImage!.path), fit: BoxFit.cover))),
                  ),
                ),
              ],
            ),

            if (dropdownLocked) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.lock_outline, size: 12, color: Colors.grey.shade500),
                  const SizedBox(width: 4),
                  Text(
                    'Species locked — remove photo to choose manually',
                    style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500),
                  ),
                ],
              ),
            ],

            if (_pickedImage != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.check_circle, color: Color(0xFF2D6A4F), size: 14),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _pickedImage!.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF7A8C82)),
                    ),
                  ),
                  GestureDetector(
                    onTap: _removeImage,
                    child: const Text('Remove', style: TextStyle(fontSize: 11, color: Color(0xFFCC3333), fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_isDetecting)
                Row(
                  children: const [
                    SizedBox(
                      width: 12, height: 12,
                      child: CircularProgressIndicator(strokeWidth: 1.8, color: Color(0xFF2D6A4F)),
                    ),
                    SizedBox(width: 8),
                    Text('Identifying species…', style: TextStyle(fontSize: 11, color: Color(0xFF7A8C82))),
                  ],
                )
              else if (_detectedSpecies != null)
                Text(
                  _detectedConfidence != null
                      ? 'Detected: $_detectedSpecies  •  ${(_detectedConfidence! * 100).round()}% confidence'
                      : 'Detected: $_detectedSpecies',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2D6A4F),
                  ),
                ),
            ],

            const SizedBox(height: 24),

            _sectionLabel('BIOLOGICAL STATE'),
            const SizedBox(height: 8),

            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 2.6, // Smaller buttons
              children: _conditions.map((c) {
                final selected = _condition == c['value'];
                final color = c['color'] as Color;
                return GestureDetector(
                  onTap: () => setState(() => _condition = c['value'] as String),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      color: selected ? color.withOpacity(0.1) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: selected ? color : const Color(0xFFE0E5E2), width: selected ? 1.5 : 1),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(c['icon'] as IconData, color: selected ? color : Colors.grey, size: 18),
                        const SizedBox(width: 8),
                        Text((c['label'] as String).toUpperCase(),
                            style: TextStyle(color: selected ? color : Colors.grey, fontWeight: FontWeight.bold, fontSize: 10)),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 24),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _sectionLabel('LOCATION'),
                if (_locationSet)
                  const Icon(Icons.check_circle, color: Color(0xFF2D6A4F), size: 14),
              ],
            ),
            const SizedBox(height: 8),

            // Map-style location tile (Reduced height)
            Container(
              width: double.infinity,
              height: 90,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: const Color(0xFFD4B896),
              ),
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: _TopoPainter())),
                  if (_locationSet)
                    Center(child: Icon(Icons.location_on, color: const Color(0xFF2D6A4F), size: 24)),
                  if (!_locationSet && _isLocating) const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  Positioned.fill(child: Material(color: Colors.transparent, child: InkWell(onTap: _getCurrentLocation))),
                  if (_locationSet)
                    Positioned(
                      right: 8, bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                        child: Text('LAT: ${_latitude!.toStringAsFixed(3)} / LNG: ${_longitude!.toStringAsFixed(3)}',
                            style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold)),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(child: _coordField(controller: _latController, label: 'Lat', hint: '27.7', prefix: Icons.south)),
                const SizedBox(width: 6),
                Expanded(child: _coordField(controller: _lngController, label: 'Lng', hint: '85.3', prefix: Icons.east)),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: _applyManualLocation,
                  child: Container(
                    height: 40, width: 40,
                    decoration: BoxDecoration(color: const Color(0xFF2D6A4F), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.check, color: Colors.white, size: 18),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            _sectionLabel('ADDITIONAL OBSERVATIONS'),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDDE2DF)),
              ),
              child: TextField(
                controller: _observationsController,
                maxLines: 2,
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'Group size, direction, etc.',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.all(12),
                ),
              ),
            ),

            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submitReport,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2D6A4F),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Submit Report', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF7A8C82), letterSpacing: 1));

  Widget _coordField({required TextEditingController controller, required String label, required String hint, required IconData prefix}) {
    return Container(
      height: 40,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFDDE2DF))),
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        style: const TextStyle(fontSize: 12),
        decoration: InputDecoration(
          labelText: label, hintText: hint, prefixIcon: Icon(prefix, size: 14),
          border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          labelStyle: const TextStyle(fontSize: 10),
          floatingLabelBehavior: FloatingLabelBehavior.never,
        ),
      ),
    );
  }

  void _showPhotoBottomSheet() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Container(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Take Photo'),
                onTap: () { Navigator.pop(context); _pickImage(ImageSource.camera); },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Upload Photo'),
                onTap: () { Navigator.pop(context); _pickImage(ImageSource.gallery); },
              ),
              if (_pickedImage != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text('Remove Photo', style: TextStyle(color: Colors.red)),
                  onTap: () { Navigator.pop(context); _removeImage(); },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFAA8C6A).withOpacity(0.3)..strokeWidth = 1.0..style = PaintingStyle.stroke;
    for (int i = 0; i < 4; i++) {
      final path = Path();
      final y = size.height * (i + 1) / 5;
      path.moveTo(0, y);
      path.quadraticBezierTo(size.width / 2, y + (i.isEven ? 8 : -8), size.width, y);
      canvas.drawPath(path, paint);
    }
  }
  @override bool shouldRepaint(_TopoPainter oldDelegate) => false;
}