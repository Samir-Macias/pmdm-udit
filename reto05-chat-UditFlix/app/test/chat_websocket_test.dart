import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udit_chat/main.dart';

void main() {
  testWidgets('Intercambia mensajes y refleja la desconexión', (tester) async {
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);

    await tester.runAsync(() async {
      final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => servidor.close(force: true));
      final unido = Completer<Map<String, dynamic>>();
      final enviado = Completer<Map<String, dynamic>>();
      final conexion = Completer<WebSocket>();

      servidor.listen((peticion) async {
        final socket = await WebSocketTransformer.upgrade(peticion);
        conexion.complete(socket);
        socket.listen((dato) {
          final evento = jsonDecode(dato as String) as Map<String, dynamic>;
          if (evento['evento'] == 'UNIRSE') {
            unido.complete(evento);
            socket.add(jsonEncode({'evento': 'HISTORIAL', 'mensajes': []}));
          } else if (evento['evento'] == 'ENVIAR') {
            enviado.complete(evento);
            socket.add(
              jsonEncode({
                'evento': 'MENSAJE',
                'mensaje': {'emisorId': 'Ana', 'texto': evento['texto']},
              }),
            );
          }
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: PantallaChat(
            nombre: 'Ana',
            direccionServidor: 'ws://127.0.0.1:${servidor.port}',
          ),
        ),
      );
      expect(await unido.future.timeout(const Duration(seconds: 5)), {
        'evento': 'UNIRSE',
        'conversacionId': 'con-general',
        'usuarioId': 'Ana',
      });
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('Conectado'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Hola');
      await tester.tap(find.byTooltip('Enviar mensaje'));
      expect(await enviado.future.timeout(const Duration(seconds: 5)), {
        'evento': 'ENVIAR',
        'conversacionId': 'con-general',
        'texto': 'Hola',
      });
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('Hola'), findsOneWidget);

      final socket = await conexion.future;
      await socket.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('Desconectado'), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
    });
  });
}
