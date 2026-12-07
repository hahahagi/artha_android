import 'package:artha_android/app.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ArthaApp smoke test merender halaman awal', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async => await db.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const ArthaApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Halo, Artha'), findsOneWidget);
  });
}
