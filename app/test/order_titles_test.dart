import 'dart:async';

import 'package:dona_galleta/core/locale.dart';
import 'package:dona_galleta/features/orders/my_orders_screen.dart';
import 'package:dona_galleta/models/order.dart';
import 'package:dona_galleta/repositories/order_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _order = Order.fromJson({
  'id': 'o1',
  'order_number': 1004,
  'status': 'received',
  'subtotal_cents': 2500,
  'shipping_cents': 500,
  'total_cents': 3000,
  'shipping_name': 'Lucía',
  'shipping_address': {'line1': 'Calle Mayor 1'},
  'created_at': '2026-12-01T10:00:00Z',
});

void main() {
  /// The browser tab titles, in order.
  late List<String> titles;

  /// When set, the order waits for it, like a slow connection.
  Completer<Order?>? loading;

  Future<void> pump(WidgetTester tester, Widget screen) async {
    titles = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setApplicationSwitcherDescription') {
          titles.add((call.arguments as Map)['label'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          myOrdersProvider.overrideWith((ref) async => [_order]),
          orderProvider.overrideWith(
            (ref, id) => loading?.future ?? Future.value(_order),
          ),
        ],
        child: MaterialApp(
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: Scaffold(body: SingleChildScrollView(child: screen)),
        ),
      ),
    );
  }

  setUp(() => loading = null);

  testWidgets('the order list is «Mis pedidos» in the tab', (tester) async {
    await pump(tester, const MyOrdersScreen());
    await tester.pumpAndSettle();
    expect(titles.last, 'Mis pedidos · Doña Galleta');
  });

  testWidgets('an order is named as on its page, «Pedido #1004»', (
    tester,
  ) async {
    loading = Completer();
    await pump(tester, const OrderDetailScreen(orderId: 'o1'));
    await tester.pump();
    expect(titles.last, 'Mis pedidos · Doña Galleta'); // While it loads.

    loading!.complete(_order);
    await tester.pumpAndSettle();
    expect(find.text('Pedido #1004'), findsOneWidget);
    expect(titles.last, 'Pedido #1004 · Doña Galleta');
  });
}
