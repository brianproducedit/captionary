import 'dart:convert';

import 'package:captionary/data/services/entitlement_service.dart';
import 'package:captionary/providers/engagement_provider.dart';
import 'package:captionary/providers/subscription_provider.dart';
import 'package:captionary/providers/url_open_provider.dart';
import 'package:captionary/screens/upgrade_pro_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'captionary_anonymous_device_id': 'test-uuid-1234-5678-90ab',
    });
    prefs = await SharedPreferences.getInstance();
  });

  Widget buildTestableWidget({
    Uri? Function(Uri)? onOpenUrl,
    EntitlementService? entitlementService,
    bool? isPlayDistributionOverride,
    String? initialSyncCode,
  }) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        if (onOpenUrl != null)
          urlOpenHandlerProvider.overrideWithValue((uri) async {
            onOpenUrl(uri);
            return true;
          }),
        if (entitlementService != null)
          entitlementServiceProvider.overrideWithValue(entitlementService),
      ],
      child: MaterialApp(
        home: UpgradeProScreen(
          isPlayDistributionOverride: isPlayDistributionOverride,
          initialSyncCode: initialSyncCode,
        ),
      ),
    );
  }

  testWidgets('UpgradeProScreen displays all tiers and device id', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(buildTestableWidget());
    await tester.pumpAndSettle();

    expect(find.text('Supercharge Your Videos'), findsOneWidget);
    expect(find.text('Choose Your Plan'), findsOneWidget);
    expect(find.text('365-Day Cloud Pro'), findsOneWidget);
    expect(find.text('\$19.99'), findsOneWidget);
    expect(find.text('30-Day Creator Pass'), findsOneWidget);
    expect(find.text('\$3.99'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('24-Hour Pass'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('24-Hour Pass'), findsOneWidget);
    expect(find.text('\$0.99'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('test-uuid-1234-5678-90ab'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('test-uuid-1234-5678-90ab'), findsOneWidget);
  });

  testWidgets(
    'Direct channel Unlock 365-Day Cloud Pro opens external upgrade portal with deviceId',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      Uri? openedUri;
      await tester.pumpWidget(
        buildTestableWidget(
          isPlayDistributionOverride: false,
          onOpenUrl: (uri) => openedUri = uri,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Unlock 365-Day Cloud Pro'));
      await tester.pumpAndSettle();

      expect(openedUri?.toString(), contains('/upgrade'));
      expect(openedUri?.queryParameters['tier'], 'pass365d');
      expect(
        openedUri?.queryParameters['deviceId'],
        'test-uuid-1234-5678-90ab',
      );
    },
  );

  testWidgets(
    'Play channel hides external checkout link and activates via Sync Code dialog',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      Uri? openedUri;
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _StubAdapter((_) async {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': true,
            'entitlement': {
              'v': 1,
              'entitlementId': 'ent_play_1',
              'deviceId': 'test-uuid-1234-5678-90ab',
              'tier': 'pass365d',
              'issuedAt': 1700000000000,
              'expiresAt': DateTime.now()
                  .add(const Duration(days: 365))
                  .millisecondsSinceEpoch,
            },
            'token': 'signed.token',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final mockService = EntitlementService(
        dio: dio,
        apiBaseUrl: 'https://api.captionary.co.zw',
      );

      await tester.pumpWidget(
        buildTestableWidget(
          isPlayDistributionOverride: true,
          onOpenUrl: (uri) => openedUri = uri,
          entitlementService: mockService,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unlock 365-Day Cloud Pro'), findsNothing);
      await tester.tap(find.text('Activate with Sync Code'));
      await tester.pumpAndSettle();

      expect(openedUri, isNull);
      expect(find.text('Enter Sync Code'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'CAP-TEST-1234');
      await tester.tap(find.text('Activate').last);
      await tester.pumpAndSettle();

      expect(find.text('Active Plan'), findsOneWidget);
    },
  );
}
