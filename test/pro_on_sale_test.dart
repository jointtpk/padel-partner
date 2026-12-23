import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart' show ProductDetails;
import 'package:padel_partner/core/services/billing_service.dart';
import 'package:padel_partner/core/services/plan_service.dart';
import 'package:padel_partner/core/widgets/plan_limit_sheet.dart';

void main() {
  tearDown(() => BillingService.instance.products.clear());

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    showPlanLimitSheet(LimitedAction.host);
    await tester.pumpAndSettle();
  }

  testWidgets('a used-up limit does not offer Pro before it is on sale', (tester) async {
    await openSheet(tester);
    expect(find.textContaining('resets on the 1st'), findsOneWidget);
    expect(find.textContaining('Pro'), findsNothing);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('OK'), findsNothing);
  });

  testWidgets('a used-up limit offers Pro once the store sells it', (tester) async {
    BillingService.instance.products['padel_pro_monthly'] = ProductDetails(
        id: 'padel_pro_monthly', title: '', description: '', price: 'Rs 100',
        rawPrice: 100, currencyCode: 'PKR');
    await openSheet(tester);
    expect(find.text('See Pro'), findsOneWidget);
  });
}
