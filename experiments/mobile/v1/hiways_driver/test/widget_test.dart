import 'package:flutter_test/flutter_test.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:hiways_driver/main.dart';

void main() {
  testWidgets('HiwaysDriverApp renders Hybrid Auth screen cleanly', (tester) async {
    await tester.pumpWidget(
      HiwaysDriverApp(
        tokenStore: MemoryTokenStore(),
        apiBaseUrl: 'http://127.0.0.1:8001',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HiWayS Driver'), findsOneWidget);
    expect(find.text('Sign In'), findsWidgets);
  });
}
