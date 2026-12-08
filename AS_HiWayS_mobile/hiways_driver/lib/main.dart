import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hiways_core/hiways_core.dart';

import 'screens/active_ride_screen.dart';
import 'screens/driver_account_screen.dart';
import 'screens/earnings_screen.dart';
import 'screens/home_screen.dart';
import 'screens/pool_screen.dart';
import 'screens/vehicle_kyc_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HiwaysDisplayMode.enableHighRefreshRate();
  runApp(const HiwaysDriverApp());
}

class HiwaysDriverApp extends StatefulWidget {
  const HiwaysDriverApp({
    super.key,
    this.tokenStoreOverride,
    this.apiBaseUrlOverride,
  });

  final TokenStorage? tokenStoreOverride;
  final String? apiBaseUrlOverride;

  @override
  State<HiwaysDriverApp> createState() => _HiwaysDriverAppState();
}

class _HiwaysDriverAppState extends State<HiwaysDriverApp> {
  late final TokenStorage _tokenStore;
  late final AppI18n _i18n;
  late final ApiClient _api;
  late final RealtimeService _realtime;
  late final AuthController _auth;
  late final GpsPingQueue _offlineQueue;

  @override
  void initState() {
    super.initState();
    _tokenStore = widget.tokenStoreOverride ?? SecureTokenStore();
    _i18n = AppI18n();
    _api = ApiClient(
      tokenStore: _tokenStore,
      baseUrl: widget.apiBaseUrlOverride,
      onSessionExpired: () => _auth.signOut(),
    );
    _realtime = RealtimeService(api: _api);
    _auth = AuthController(
      requiredRole: AppRole.driver,
      api: _api,
      tokenStore: _tokenStore,
      realtime: _realtime,
      i18n: _i18n,
    );
    _offlineQueue = GpsPingQueue();
    _auth.bootstrap();
  }

  @override
  void dispose() {
    _auth.dispose();
    _realtime.dispose();
    _api.dispose();
    _i18n.dispose();
    _offlineQueue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_i18n, _auth]),
      builder: (_, __) {
        return MaterialApp(
          title: 'HiWayS Driver',
          debugShowCheckedModeBanner: false,
          theme: HiwaysTheme.light(),
          scrollBehavior: const HiwaysScrollBehavior(),
          locale: _i18n.locale,
          supportedLocales: const [Locale('en'), Locale('bn')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: _buildHome(),
        );
      },
    );
  }

  Widget _buildHome() {
    if (_auth.isBootstrapping) {
      return const Scaffold(
        backgroundColor: HiwaysColors.moss50,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              HiwaysLogoMark(size: 56),
              SizedBox(height: 16),
              CircularProgressIndicator(strokeWidth: 2.5),
            ],
          ),
        ),
      );
    }
    if (!_auth.isAuthenticated) {
      return HiwaysAuthScreen(auth: _auth, i18n: _i18n);
    }
    if (_auth.isBiometricLocked) {
      return BiometricLockScreen(auth: _auth, i18n: _i18n);
    }
    return _DriverShell(
      api: _api,
      auth: _auth,
      realtime: _realtime,
      i18n: _i18n,
      offlineQueue: _offlineQueue,
    );
  }
}

class _DriverShell extends StatefulWidget {
  const _DriverShell({
    required this.api,
    required this.auth,
    required this.realtime,
    required this.i18n,
    required this.offlineQueue,
  });

  final ApiClient api;
  final AuthController auth;
  final RealtimeService realtime;
  final AppI18n i18n;
  final GpsPingQueue offlineQueue;

  @override
  State<_DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<_DriverShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          DriverHomeScreen(
            api: widget.api,
            auth: widget.auth,
            i18n: i18n,
            onGoPool: () => setState(() => _tab = 1),
            onGoActiveRide: () => setState(() => _tab = 2),
            onGoEarnings: () => setState(() => _tab = 3),
          ),
          DriverPoolScreen(
            api: widget.api,
            realtime: widget.realtime,
            i18n: i18n,
            onOpenVerification: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DriverVehicleKycScreen(
                    api: widget.api,
                    i18n: i18n,
                  ),
                ),
              );
            },
            onBookingConfirmed: () => setState(() => _tab = 2),
          ),
          DriverActiveRideScreen(
            api: widget.api,
            auth: widget.auth,
            realtime: widget.realtime,
            i18n: i18n,
            offlineQueue: widget.offlineQueue,
            onGoPool: () => setState(() => _tab = 1),
          ),
          DriverEarningsScreen(
            api: widget.api,
            auth: widget.auth,
            i18n: i18n,
          ),
          DriverAccountScreen(
            api: widget.api,
            auth: widget.auth,
            i18n: i18n,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (idx) {
          HiwaysMotion.tapSelection();
          setState(() => _tab = idx);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: i18n.t('tab.home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.radar_outlined),
            selectedIcon: const Icon(Icons.radar_rounded),
            label: i18n.t('tab.pool'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.navigation_outlined),
            selectedIcon: const Icon(Icons.navigation_rounded),
            label: i18n.t('tab.activeRide'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: const Icon(Icons.account_balance_wallet_rounded),
            label: i18n.t('tab.earnings'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded),
            selectedIcon: const Icon(Icons.person_rounded),
            label: i18n.t('tab.account'),
          ),
        ],
      ),
    );
  }
}
