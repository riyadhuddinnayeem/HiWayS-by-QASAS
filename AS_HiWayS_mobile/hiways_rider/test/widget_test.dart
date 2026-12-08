import 'package:flutter_test/flutter_test.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:hiways_rider/main.dart';

void main() {
  setUp(() => AppI18n.setMockInitialValues());

  testWidgets('HiwaysRiderApp renders auth screen & switches EN/BN cleanly',
      (tester) async {
    await tester.pumpWidget(
      HiwaysRiderApp(
        tokenStoreOverride: InMemoryTokenStore(),
        apiBaseUrlOverride: 'https://api.hiways.test',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HiWayS Rider'), findsOneWidget);
    expect(find.text('Phone OTP'), findsOneWidget);
    expect(find.text('Email / Username'), findsOneWidget);

    await tester.tap(find.text('বাংলা'));
    await tester.pumpAndSettle();
    expect(find.text('ফোন ওটিপি'), findsOneWidget);
  });
}
