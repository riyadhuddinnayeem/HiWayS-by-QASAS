import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

import 'screens/active_ride_screen.dart';
import 'screens/driver_account_screen.dart';
import 'screens/earnings_screen.dart';
import 'screens/home_screen.dart';
import 'screens/pool_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HiwaysDriverApp());
}

class HiwaysDriverApp extends StatefulWidget {
  const HiwaysDriverApp({super.key, this.tokenStore, this.apiBaseUrl});

  final TokenStore? tokenStore;
  final String? apiBaseUrl;

  @override
  State<HiwaysDriverApp> createState() => _HiwaysDriverAppState();
}

class _HiwaysDriverAppState extends State<HiwaysDriverApp> {
  late final TokenStore _store;
  late final HiwaysI18n _i18n;
  late final HiwaysApiClient _api;
  late final RealtimeService _realtime;
  late final OfflineGpsQueue _gpsQueue;
  late final AuthController _auth;

  @override
  void initState() {
    super.initState();
    _store = widget.tokenStore ?? SecureTokenStore();
    _i18n = HiwaysI18n();
    _api = HiwaysApiClient(tokenStore: _store, baseUrl: widget.apiBaseUrl);
    _realtime = RealtimeService(api: _api);
    _gpsQueue = OfflineGpsQueue()..load();
    _auth = AuthController(
      requiredRole: AppRole.driver,
      tokenStore: _store,
      api: _api,
      realtime: _realtime,
      i18n: _i18n,
    );
    _auth.bootstrap();
  }

  @override
  void dispose() {
    _gpsQueue.dispose();
    _realtime.dispose();
    _api.dispose();
    _auth.dispose();
    _i18n.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HiWayS Driver',
      debugShowCheckedModeBanner: false,
      theme: buildHiwaysTheme(),
      home: HiwaysAuthGate(
        auth: _auth,
        i18n: _i18n,
        appTitle: _i18n.t('app_driver'),
        authenticatedBuilder: (_) => _DriverShell(
          auth: _auth,
          api: _api,
          realtime: _realtime,
          gpsQueue: _gpsQueue,
          i18n: _i18n,
        ),
      ),
    );
  }
}

class _DriverShell extends StatefulWidget {
  const _DriverShell({
    required this.auth,
    required this.api,
    required this.realtime,
    required this.gpsQueue,
    required this.i18n,
  });

  final AuthController auth;
  final HiwaysApiClient api;
  final RealtimeService realtime;
  final OfflineGpsQueue gpsQueue;
  final HiwaysI18n i18n;

  @override
  State<_DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<_DriverShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.i18n, widget.realtime, widget.gpsQueue]),
      builder: (context, _) {
        final t = widget.i18n.t;
        final online = widget.realtime.status == RealtimeStatus.online;
        final queued = widget.gpsQueue.pendingCount;

        final screens = [
          DriverHomeScreen(
            auth: widget.auth,
            api: widget.api,
            i18n: widget.i18n,
            onNavigate: (tab) => setState(() => _index = tab),
          ),
          DriverPoolScreen(
            api: widget.api,
            realtime: widget.realtime,
            i18n: widget.i18n,
          ),
          DriverActiveRideScreen(
            auth: widget.auth,
            api: widget.api,
            realtime: widget.realtime,
            gpsQueue: widget.gpsQueue,
            i18n: widget.i18n,
          ),
          DriverEarningsScreen(api: widget.api, i18n: widget.i18n),
          DriverAccountScreen(
            auth: widget.auth,
            api: widget.api,
            i18n: widget.i18n,
          ),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Text(t('app_driver')),
            actions: [
              if (queued > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Chip(
                    label: Text('$queued GPS queued', style: const TextStyle(fontSize: 11)),
                    backgroundColor: HiwaysColors.sand100,
                  ),
                ),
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
              NavigationDestination(icon: const Icon(Icons.dashboard_outlined), selectedIcon: const Icon(Icons.dashboard), label: t('home')),
              NavigationDestination(icon: const Icon(Icons.explore_outlined), selectedIcon: const Icon(Icons.explore), label: t('pool')),
              NavigationDestination(icon: const Icon(Icons.navigation_outlined), selectedIcon: const Icon(Icons.navigation), label: t('ride')),
              NavigationDestination(icon: const Icon(Icons.account_balance_wallet_outlined), selectedIcon: const Icon(Icons.account_balance_wallet), label: t('earnings')),
              NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t('account')),
            ],
          ),
        );
      },
    );
  }
}
