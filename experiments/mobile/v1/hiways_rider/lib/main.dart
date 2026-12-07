import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

import 'screens/account_screen.dart';
import 'screens/active_screen.dart';
import 'screens/book_screen.dart';
import 'screens/history_screen.dart';
import 'screens/rentals_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HiwaysRiderApp());
}

class HiwaysRiderApp extends StatefulWidget {
  const HiwaysRiderApp({super.key, this.tokenStore, this.apiBaseUrl});

  final TokenStore? tokenStore;
  final String? apiBaseUrl;

  @override
  State<HiwaysRiderApp> createState() => _HiwaysRiderAppState();
}

class _HiwaysRiderAppState extends State<HiwaysRiderApp> {
  late final TokenStore _store;
  late final HiwaysI18n _i18n;
  late final HiwaysApiClient _api;
  late final RealtimeService _realtime;
  late final AuthController _auth;

  @override
  void initState() {
    super.initState();
    _store = widget.tokenStore ?? SecureTokenStore();
    _i18n = HiwaysI18n();
    _api = HiwaysApiClient(tokenStore: _store, baseUrl: widget.apiBaseUrl);
    _realtime = RealtimeService(api: _api);
    _auth = AuthController(
      requiredRole: AppRole.rider,
      tokenStore: _store,
      api: _api,
      realtime: _realtime,
      i18n: _i18n,
    );
    _auth.bootstrap();
  }

  @override
  void dispose() {
    _realtime.dispose();
    _api.dispose();
    _auth.dispose();
    _i18n.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HiWayS Rider',
      debugShowCheckedModeBanner: false,
      theme: buildHiwaysTheme(),
      home: HiwaysAuthGate(
        auth: _auth,
        i18n: _i18n,
        appTitle: _i18n.t('app_rider'),
        authenticatedBuilder: (_) => _RiderShell(
          auth: _auth,
          api: _api,
          realtime: _realtime,
          i18n: _i18n,
        ),
      ),
    );
  }
}

class _RiderShell extends StatefulWidget {
  const _RiderShell({
    required this.auth,
    required this.api,
    required this.realtime,
    required this.i18n,
  });

  final AuthController auth;
  final HiwaysApiClient api;
  final RealtimeService realtime;
  final HiwaysI18n i18n;

  @override
  State<_RiderShell> createState() => _RiderShellState();
}

class _RiderShellState extends State<_RiderShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.i18n, widget.realtime]),
      builder: (context, _) {
        final t = widget.i18n.t;
        final online = widget.realtime.status == RealtimeStatus.online;
        final screens = [
          RiderBookScreen(
            api: widget.api,
            i18n: widget.i18n,
            onRequestCreated: () => setState(() => _index = 1),
          ),
          RiderActiveScreen(
            auth: widget.auth,
            api: widget.api,
            realtime: widget.realtime,
            i18n: widget.i18n,
          ),
          RiderRentalsScreen(api: widget.api, i18n: widget.i18n),
          RiderHistoryScreen(api: widget.api, i18n: widget.i18n),
          RiderAccountScreen(
            auth: widget.auth,
            api: widget.api,
            i18n: widget.i18n,
          ),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Text(t('app_rider')),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: online ? HiwaysColors.moss600 : HiwaysColors.sand500,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      online ? t('live') : t('offline'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
          body: IndexedStack(index: _index, children: screens),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: [
              NavigationDestination(icon: const Icon(Icons.map_outlined), selectedIcon: const Icon(Icons.map), label: t('book')),
              NavigationDestination(icon: const Icon(Icons.directions_car_outlined), selectedIcon: const Icon(Icons.directions_car), label: t('active')),
              NavigationDestination(icon: const Icon(Icons.car_rental_outlined), selectedIcon: const Icon(Icons.car_rental), label: t('rent')),
              NavigationDestination(icon: const Icon(Icons.receipt_long_outlined), selectedIcon: const Icon(Icons.receipt_long), label: t('history')),
              NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t('account')),
            ],
          ),
        );
      },
    );
  }
}
