import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:image_picker/image_picker.dart';

class DriverAccountScreen extends StatefulWidget {
  const DriverAccountScreen({
    super.key,
    required this.auth,
    required this.api,
    required this.i18n,
  });

  final AuthController auth;
  final HiwaysApiClient api;
  final HiwaysI18n i18n;

  @override
  State<DriverAccountScreen> createState() => _DriverAccountScreenState();
}

class _DriverAccountScreenState extends State<DriverAccountScreen> {
  final _licCtrl = TextEditingController();
  final _nidCtrl = TextEditingController();
  final _plateCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  String _category = 'sedan';
  String? _licBase64;
  String? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ScreenPrivacy.setSecure(true);
    _load();
  }

  @override
  void dispose() {
    ScreenPrivacy.setSecure(false);
    _licCtrl.dispose();
    _nidCtrl.dispose();
    _plateCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final v = await widget.api.get('/api/drivers/me/vehicle');
      if (v is Map<String, dynamic> && mounted) {
        setState(() {
          _category = v['category']?.toString() ?? 'sedan';
          _plateCtrl.text = v['plate']?.toString() ?? '';
          _modelCtrl.text = v['model']?.toString() ?? '';
        });
      }
    } catch (_) {}
    try {
      final dv = await widget.api.get('/api/drivers/me/verification');
      if (dv is Map<String, dynamic> && mounted) {
        setState(() {
          _status = dv['status']?.toString();
          _licCtrl.text = dv['license_number']?.toString() ?? '';
          _nidCtrl.text = dv['nid_number']?.toString() ?? '';
        });
      }
    } catch (_) {}
  }

  Future<void> _pickLicenseDoc() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 75);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _licBase64 = 'data:image/jpeg;base64,${base64Encode(bytes)}');
  }

  Future<void> _saveVehicle() async {
    setState(() => _busy = true);
    try {
      await widget.api.put('/api/drivers/me/vehicle', body: {
        'category': _category,
        'plate': _plateCtrl.text.trim(),
        'model': _modelCtrl.text.trim(),
        'seats': _category == 'sedan' ? 4 : 7,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vehicle saved.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitVerification() async {
    setState(() => _busy = true);
    try {
      await widget.api.put('/api/drivers/me/verification', body: {
        'license_number': _licCtrl.text.trim(),
        'nid_number': _nidCtrl.text.trim(),
        if (_licBase64 != null) 'license_doc_name': 'license.jpg',
        if (_licBase64 != null) 'license_doc_data': _licBase64,
      });
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verification submitted for Admin review.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.i18n.t;
    final u = widget.auth.user;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: HiwaysColors.moss900,
              child: Icon(Icons.directions_car, color: Colors.white),
            ),
            title: Text(u?['full_name']?.toString() ?? 'Driver', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('Verification: ${_status ?? 'not submitted'}'),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('My Vehicle', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 10),
                TextField(controller: _plateCtrl, decoration: const InputDecoration(labelText: 'Plate Number')),
                const SizedBox(height: 8),
                TextField(controller: _modelCtrl, decoration: const InputDecoration(labelText: 'Vehicle Model')),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _busy ? null : _saveVehicle,
                    child: const Text('Save Vehicle'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Driver Verification (Protected)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 10),
                TextField(controller: _licCtrl, decoration: const InputDecoration(labelText: 'Driving Licence Number')),
                const SizedBox(height: 8),
                TextField(controller: _nidCtrl, decoration: const InputDecoration(labelText: 'NID Number')),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _pickLicenseDoc,
                  icon: const Icon(Icons.upload_file),
                  label: Text(_licBase64 != null ? 'Licence Scan Attached' : 'Attach Licence Photo'),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _busy ? null : _submitVerification,
                    child: const Text('Submit Verification'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: Text(t('biometric_lock')),
                value: widget.auth.biometricEnabled,
                onChanged: (v) => widget.auth.setBiometricEnabled(v),
              ),
              const Divider(height: 1),
              ListTile(
                title: Text(t('language')),
                trailing: Text(widget.i18n.isBn ? 'বাংলা' : 'English', style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: () => widget.auth.setLanguage(widget.i18n.isBn ? 'en' : 'bn'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: HiwaysColors.clay500,
            side: const BorderSide(color: HiwaysColors.clay500),
          ),
          onPressed: () => widget.auth.logout(),
          icon: const Icon(Icons.logout),
          label: Text(t('logout')),
        ),
      ],
    );
  }
}
