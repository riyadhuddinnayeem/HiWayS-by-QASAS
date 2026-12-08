import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:image_picker/image_picker.dart';

/// Driver Vehicle Profile & Mandatory KYC Verification Gate screen.
/// Enables Android `FLAG_SECURE` while mounted to prevent screenshot leaks of NID/Licence docs.
class DriverVehicleKycScreen extends StatefulWidget {
  const DriverVehicleKycScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<DriverVehicleKycScreen> createState() => _DriverVehicleKycScreenState();
}

class _DriverVehicleKycScreenState extends State<DriverVehicleKycScreen> {
  final _picker = ImagePicker();

  // Vehicle fields
  String _category = 'sedan';
  final _plateCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  int _seats = 4;

  // KYC fields
  final _licenseCtrl = TextEditingController();
  final _expiryCtrl = TextEditingController();
  final _nidCtrl = TextEditingController();
  String? _licenseDocName;
  String? _licenseDocData;
  String? _vehicleDocName;
  String? _vehicleDocData;

  Map<String, dynamic>? _verification;
  bool _loading = true;
  bool _savingVehicle = false;
  bool _submittingKyc = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ScreenSecurity.setSecure(true);
    _load();
  }

  @override
  void dispose() {
    ScreenSecurity.setSecure(false);
    _plateCtrl.dispose();
    _modelCtrl.dispose();
    _licenseCtrl.dispose();
    _expiryCtrl.dispose();
    _nidCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.getMyVehicle(),
        widget.api.getMyVerification(),
      ]);
      if (!mounted) return;
      final v = results[0];
      final kyc = results[1];
      if (v != null) {
        _category = (v['category'] ?? 'sedan').toString();
        _plateCtrl.text = (v['plate'] ?? '').toString();
        _modelCtrl.text = (v['model'] ?? '').toString();
        _seats = (v['seats'] as num?)?.toInt() ??
            BdGeo.vehicleByKey(_category).seatsMax;
      }
      if (kyc != null) {
        _verification = kyc;
        _licenseCtrl.text = (kyc['license_number'] ?? '').toString();
        _expiryCtrl.text = (kyc['license_expiry'] ?? '').toString();
        _nidCtrl.text = (kyc['nid_number'] ?? '').toString();
        _licenseDocName = kyc['license_doc_name']?.toString();
        _vehicleDocName = kyc['vehicle_doc_name']?.toString();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDocument({required bool isLicense}) async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1280,
      imageQuality: 72,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 620 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Document exceeds 600 KB limit. Choose a smaller scan.'),
          ),
        );
      }
      return;
    }
    final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    setState(() {
      if (isLicense) {
        _licenseDocName = file.name;
        _licenseDocData = dataUrl;
      } else {
        _vehicleDocName = file.name;
        _vehicleDocData = dataUrl;
      }
    });
  }

  Future<void> _saveVehicle() async {
    if (_plateCtrl.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid Bangladesh vehicle plate.')),
      );
      return;
    }
    setState(() => _savingVehicle = true);
    try {
      await widget.api.saveMyVehicle(
        category: _category,
        plate: _plateCtrl.text.trim(),
        model: _modelCtrl.text.trim(),
        seats: _seats,
      );
      HiwaysMotion.confirmImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Vehicle profile saved.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _savingVehicle = false);
    }
  }

  Future<void> _submitKyc() async {
    if (_licenseCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter your BRTA driving licence number (min 4 chars).'),
        ),
      );
      return;
    }
    setState(() => _submittingKyc = true);
    try {
      final res = await widget.api.submitVerification({
        'license_number': _licenseCtrl.text.trim(),
        if (_expiryCtrl.text.trim().isNotEmpty)
          'license_expiry': _expiryCtrl.text.trim(),
        if (_nidCtrl.text.trim().isNotEmpty) 'nid_number': _nidCtrl.text.trim(),
        if (_licenseDocName != null) 'license_doc_name': _licenseDocName,
        if (_licenseDocData != null) 'license_doc_data': _licenseDocData,
        if (_vehicleDocName != null) 'vehicle_doc_name': _vehicleDocName,
        if (_vehicleDocData != null) 'vehicle_doc_data': _vehicleDocData,
      });
      HiwaysMotion.confirmImpact();
      if (mounted) {
        setState(() => _verification = res);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verification submitted for Admin approval.'),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _submittingKyc = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = BdGeo.vehicleByKey(_category);
    final status = (_verification?['status'] ?? 'unsubmitted').toString();
    final badgeTone = switch (status) {
      'approved' => HiwaysBadgeTone.moss,
      'pending' => HiwaysBadgeTone.sand,
      'rejected' => HiwaysBadgeTone.clay,
      _ => HiwaysBadgeTone.neutral,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Vehicle & Driver Verification')),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 3)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Verification Status Card
                    HiwaysCard(
                      color: status == 'approved'
                          ? HiwaysColors.moss100.withValues(alpha: 0.6)
                          : HiwaysColors.sand100,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified_user_rounded,
                                  color: HiwaysColors.moss900),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'KYC Verification Status',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              HiwaysBadge(
                                label: status.toUpperCase(),
                                tone: badgeTone,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            status == 'approved'
                                ? 'Verified! You can accept pool offers, counter-bid, and claim Rent-a-Car bookings.'
                                : 'Upload BRTA Driving Licence, NID, and Vehicle Registration (<= 600 KB). Screenshots are protected.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (_verification?['admin_note'] != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Admin Note: ${_verification!['admin_note']}',
                              style: const TextStyle(
                                color: HiwaysColors.clay500,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Vehicle Profile Form
                    HiwaysCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            widget.i18n.t('driver.vehicle'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue: _category,
                            decoration: const InputDecoration(
                              labelText: 'Vehicle Class',
                            ),
                            items: [
                              for (final c in BdGeo.vehicleClasses)
                                DropdownMenuItem(
                                  value: c.key,
                                  child: Text('${c.label} (${c.examples})'),
                                ),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              final next = BdGeo.vehicleByKey(v);
                              setState(() {
                                _category = v;
                                _seats = next.seatsMax;
                              });
                            },
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _plateCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Number Plate (e.g. DHAKA METRO-GA 32-1109)',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _modelCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Vehicle Model (e.g. Toyota Axio 2019)',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Passenger Seats: $_seats (allowed ${spec.seatsMin}–${spec.seatsMax})',
                                ),
                              ),
                              IconButton.outlined(
                                onPressed: _seats > spec.seatsMin
                                    ? () => setState(() => _seats--)
                                    : null,
                                icon: const Icon(Icons.remove_rounded),
                              ),
                              const SizedBox(width: 6),
                              IconButton.outlined(
                                onPressed: _seats < spec.seatsMax
                                    ? () => setState(() => _seats++)
                                    : null,
                                icon: const Icon(Icons.add_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          HiwaysPrimaryButton(
                            label: 'Save Vehicle',
                            loading: _savingVehicle,
                            onPressed: _saveVehicle,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // KYC Submission Form
                    HiwaysCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'NID, Licence & Registration Documents',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _licenseCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'BRTA Driving Licence Number',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _expiryCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Licence Expiry (YYYY-MM-DD)',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _nidCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Bangladesh NID Number',
                            ),
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: () => _pickDocument(isLicense: true),
                            icon: const Icon(Icons.upload_file_rounded),
                            label: Text(
                              _licenseDocName != null
                                  ? 'Licence Scan: $_licenseDocName'
                                  : 'Upload Driving Licence Scan (JPEG/PNG)',
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _pickDocument(isLicense: false),
                            icon: const Icon(Icons.directions_car_outlined),
                            label: Text(
                              _vehicleDocName != null
                                  ? 'Registration Scan: $_vehicleDocName'
                                  : 'Upload Vehicle Registration / NID Scan',
                            ),
                          ),
                          const SizedBox(height: 16),
                          HiwaysPrimaryButton(
                            label: 'Submit for Verification',
                            loading: _submittingKyc,
                            onPressed: _submitKyc,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}
