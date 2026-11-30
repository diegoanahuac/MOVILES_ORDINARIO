// Pruebas de los servicios locales: reducir la foto antes de subirla (RN12) y PreferenciasService.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/domain/reglas/reglas_negocio.dart';
import 'package:huellas/services/media_service.dart';
import 'package:huellas/services/preferencias_service.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('RN12: reducir la foto antes de subirla', () {
    test('reduce a 800 px de lado mayor y respeta 2 MB', () {
      final grande = img.Image(width: 2400, height: 1200);
      img.fill(grande, color: img.ColorRgb8(184, 92, 56));
      final original = img.encodeJpg(grande, quality: 95);

      final reducida = reducirFotoParaServidor(original);

      final resultado = img.decodeJpg(reducida)!;
      expect(resultado.width, ladoMaximoFotoServidor);
      expect(resultado.height, 400);
      expect(reducida.length, lessThanOrEqualTo(bytesMaximosFotoServidor));
    });

    test('una foto vertical se limita por su alto y una pequeña no se agranda', () {
      final vertical = img.encodeJpg(img.Image(width: 900, height: 1800));
      final r1 = img.decodeJpg(reducirFotoParaServidor(vertical))!;
      expect(r1.height, 800);
      expect(r1.width, 400);

      final pequena = img.encodePng(img.Image(width: 300, height: 200));
      final r2 = img.decodeJpg(reducirFotoParaServidor(pequena))!;
      expect(r2.width, 300);
      expect(r2.height, 200);
    });

    test('lanza FormatException si los bytes no son una imagen', () {
      expect(() => reducirFotoParaServidor(Uint8List.fromList([1, 2, 3, 4])),
          throwsA(isA<FormatException>()));
    });
  });

  group('PreferenciasService', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('URL por omisión y sin "/" final', () async {
      final prefs = PreferenciasServiceLocal();
      expect(await prefs.urlServidor(), 'http://127.0.0.1:8000');
      await prefs.guardarUrlServidor(' http://192.168.1.10:8000/ ');
      expect(await prefs.urlServidor(), 'http://192.168.1.10:8000');
      expect(normalizarUrlServidor('http://x:8000///'), 'http://x:8000');
    });

    test('cambiar de alias o de servidor olvida el id de usuario', () async {
      final prefs = PreferenciasServiceLocal();
      await prefs.guardarAlias('diego');
      await prefs.guardarUsuarioId(7);
      await prefs.guardarAlias('diego');
      expect(await prefs.usuarioId(), 7);

      await prefs.guardarAlias('enrique');
      expect(await prefs.alias(), 'enrique');
      expect(await prefs.usuarioId(), isNull);

      await prefs.guardarUsuarioId(8);
      await prefs.guardarUrlServidor('http://10.0.0.5:8000');
      expect(await prefs.usuarioId(), isNull);
    });
  });
}
