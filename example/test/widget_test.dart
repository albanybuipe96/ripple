import 'package:flutter_test/flutter_test.dart';
import 'package:ripple_example/main.dart';

void main() {
  testWidgets('the example app builds', (tester) async {
    await tester.pumpWidget(const ExampleApp());
    expect(find.text('ripple'), findsOneWidget);
  });
}
