import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

class RiderAccountScreen extends StatefulWidget {
  const RiderAccountScreen({
    super.key,
    required this.auth,
    required this.api,
    required this.i18n,
  });

  final AuthController auth;
  final HiwaysApiClient api;
  final HiwaysI18n i18n;

  @override
  State<RiderAccountScreen> createState() => _RiderAccountScreenState();
}

class _RiderAccountScreenState extends State<RiderAccountScreen> {
  Map<String, dynamic>? _wallet;
  List<Map<String, dynamic>> _places = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final w = await widget.api.get('/api/wallet/rider');
      final p = await widget.api.get('/api/places/saved');
      if (mounted) {
        setState(() {
          _wallet = w is Map<String, dynamic> ? w : null;
          _places = (p is List ? p : []).whereType<Map<String, dynamic>>().toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.i18n.t;
    final u = widget.auth.user;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: HiwaysColors.moss900,
                child: Icon(Icons.person, color: Colors.white),
              ),
              title: Text(u?['full_name']?.toString() ?? 'Rider', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(u?['email']?.toString() ?? u?['phone']?.toString() ?? ''),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: HiwaysColors.moss900,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('wallet'), style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 4),
                  Text(
                    _loading ? '...' : formatBdt(_wallet?['balance'] as num? ?? 0),
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                  ),
                  const Text(
                    'Shared-ride savings are credited here automatically.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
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
                  subtitle: const Text('Require FaceID / Fingerprint on app launch'),
                  value: widget.auth.biometricEnabled,
                  onChanged: (v) => widget.auth.setBiometricEnabled(v),
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(t('language')),
                  trailing: Text(widget.i18n.isBn ? 'বাংলা' : 'English', style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => widget.auth.setLanguage(widget.i18n.isBn ? 'en' : 'bn'),
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text('Saved Places (${_places.length})'),
                  subtitle: Text(_places.isEmpty ? 'None saved yet' : _places.map((p) => p['label']).join(', ')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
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
      ),
    );
  }
}
