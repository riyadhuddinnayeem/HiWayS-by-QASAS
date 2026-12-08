import 'package:flutter_test/flutter_test.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:hiways_driver/main.dart';

void main() {
  setUp(() => AppI18n.setMockInitialValues());

  testWidgets('HiwaysDriverApp renders auth screen & switches EN/BN cleanly',
      (tester) async {
    await tester.pumpWidget(
      HiwaysDriverApp(
        tokenStoreOverride: InMemoryTokenStore(),
        apiBaseUrlOverride: 'https://api.hiways.test',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HiWayS Driver'), findsOneWidget);
    expect(find.text('Phone OTP'), findsOneWidget);
    expect(find.text('Email / Username'), findsOneWidget);

    await tester.tap(find.text('বাংলা'));
    await tester.pumpAndSettle();
    expect(find.text('ফোন ওটিপি'), findsOneWidget);
  });
}
