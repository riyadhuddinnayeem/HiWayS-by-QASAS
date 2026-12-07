import 'package:flutter_test/flutter_test.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:hiways_rider/main.dart';

void main() {
  testWidgets('HiwaysRiderApp renders Hybrid Auth screen cleanly', (tester) async {
    await tester.pumpWidget(
      HiwaysRiderApp(
        tokenStore: MemoryTokenStore(),
        apiBaseUrl: 'http://127.0.0.1:8001',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HiWayS Rider'), findsOneWidget);
    expect(find.text('Sign In'), findsWidgets);
  });
}
