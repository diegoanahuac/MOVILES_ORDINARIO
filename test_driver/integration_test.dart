// Driver de las pruebas de integración: guarda cada captura de pantalla en docs/capturas_v2.
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() => integrationDriver(
      onScreenshot: (nombre, bytes, [args]) async {
        final f = File('docs/capturas_v2/$nombre.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(bytes);
        return true;
      },
    );
