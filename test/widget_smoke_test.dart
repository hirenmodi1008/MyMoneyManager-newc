import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/app/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  testWidgets('renders the dashboard foundation', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MyMoneyManagerApp()));
    await tester.pumpAndSettle();
    expect(find.text('My Money Manager'), findsOneWidget);
    expect(
        find.text('Unlock to open your financial workspace.'), findsOneWidget);
    expect(find.text('Use master password'), findsOneWidget);
  });
}
