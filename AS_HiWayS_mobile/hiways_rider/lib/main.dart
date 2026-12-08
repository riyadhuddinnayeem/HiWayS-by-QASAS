import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hiways_core/hiways_core.dart';

import 'screens/account_screen.dart';
import 'screens/active_screen.dart';
import 'screens/book_screen.dart';
import 'screens/history_screen.dart';
import 'screens/rentals_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HiwaysDisplayMode.enableHighRefreshRate();
  runApp(const HiwaysRiderApp());
}

class HiwaysRiderApp extends StatefulWidget {
  const HiwaysRiderApp({
    super.key,
    this.tokenStoreOverride,
    this.apiBaseUrlOverride,
  });

  final TokenStorage? tokenStoreOverride;
  final String? apiBaseUrlOverride;

  @override
  State<HiwaysRiderApp> createState() => _HiwaysRiderAppState();
}

class _HiwaysRiderAppState extends State<HiwaysRiderApp> {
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
      requiredRole: AppRole.rider,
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
          title: 'HiWayS Rider',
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
    return _RiderShell(
      api: _api,
      auth: _auth,
      realtime: _realtime,
      i18n: _i18n,
      offlineQueue: _offlineQueue,
    );
  }
}

class _RiderShell extends StatefulWidget {
  const _RiderShell({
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
  State<_RiderShell> createState() => _RiderShellState();
}

class _RiderShellState extends State<_RiderShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          RiderBookScreen(
            api: widget.api,
            auth: widget.auth,
            i18n: i18n,
            onRequestPosted: () => setState(() => _tab = 1),
          ),
          RiderActiveScreen(
            api: widget.api,
            auth: widget.auth,
            realtime: widget.realtime,
            i18n: i18n,
            offlineQueue: widget.offlineQueue,
            onGoBook: () => setState(() => _tab = 0),
          ),
          RiderRentalsScreen(api: widget.api, i18n: i18n),
          RiderHistoryScreen(api: widget.api, i18n: i18n),
          RiderAccountScreen(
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
            icon: const Icon(Icons.route_outlined),
            selectedIcon: const Icon(Icons.route_rounded),
            label: i18n.t('tab.book'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.near_me_outlined),
            selectedIcon: const Icon(Icons.near_me_rounded),
            label: i18n.t('tab.active'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.car_rental_outlined),
            selectedIcon: const Icon(Icons.car_rental_rounded),
            label: i18n.t('tab.rentals'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_rounded),
            selectedIcon: const Icon(Icons.history_rounded),
            label: i18n.t('tab.history'),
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
