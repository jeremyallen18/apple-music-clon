import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/widgets/playlist_dialogs.dart';

void main() {
  Future<List<String?>> openDialog(WidgetTester tester) async {
    final results = <String?>[];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(await askPlaylistName(context)),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('cancelar cierra el diálogo sin errores', (tester) async {
    final results = await openDialog(tester);
    await tester.enterText(find.byType(TextField), 'Algo');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle(); // Termina la animación de salida.
    expect(results, [null]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('crear devuelve el nombre sin espacios', (tester) async {
    final results = await openDialog(tester);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '  Viaje  ');
    await tester.pump();
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(results, ['Viaje']);
    expect(tester.takeException(), isNull);
  });
}
