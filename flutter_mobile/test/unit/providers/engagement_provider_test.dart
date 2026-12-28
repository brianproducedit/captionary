import 'package:captionary/providers/engagement_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sharedPreferencesProvider fails clearly when ProviderScope is missing an override', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      () => container.read(sharedPreferencesProvider),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('Missing SharedPreferences override'),
        ),
      ),
    );
  });
}
