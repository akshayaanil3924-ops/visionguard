import 'package:flutter_test/flutter_test.dart';
import 'package:visionguard_app/main.dart';

void main() {
  testWidgets('VisionGuard app launches successfully', (WidgetTester tester) async {
    await tester.pumpWidget(const VisionGuardApp());

    expect(find.text('VISIONGUARD'), findsOneWidget);

    // Advance past the 3-second splash timer.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('Admin Login'), findsOneWidget);
  });
}
