import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/domain/models/album.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/domain/models/etiqueta.dart';
import 'package:huellas/services/bitacora_service.dart';
import 'package:huellas/services/export_service.dart';

void main() {
  late Directory carpeta;

  setUp(() async => carpeta = await Directory.systemTemp.createTemp('huellas_archivos'));
  tearDown(() async => carpeta.delete(recursive: true));

  final album = Album(id: 3, nombre: 'Viaje, 2026', creadoEn: DateTime(2026, 1, 1));
  final entradas = [
    EntradaDiario(
      id: 1,
      uuid: 'uuid-1',
      titulo: 'Dijo "hola", y se fue',
      contenido: 'Primera línea\nSegunda línea',
      fecha: DateTime(2026, 11, 20, 18, 30),
      latitud: 21.0446,
      longitud: -89.6427,
      animo: EstadoAnimo.feliz,
      calificacion: 9,
      albumId: 3,
      etiquetas: const [Etiqueta(id: 1, nombre: 'playa'), Etiqueta(id: 2, nombre: 'amigos')],
    ),
    EntradaDiario(
      id: 2,
      uuid: 'uuid-2',
      titulo: 'Mañana tranquila',
      contenido: 'Café',
      fecha: DateTime(2026, 11, 21, 8, 0),
    ),
  ];

  group('ExportService (RF11)', () {
    test('campoCsv escapa comas, comillas y saltos de línea', () {
      expect(ExportServiceArchivos.campoCsv('simple'), 'simple');
      expect(ExportServiceArchivos.campoCsv('a,b'), '"a,b"');
      expect(ExportServiceArchivos.campoCsv('dijo "hola"'), '"dijo ""hola"""');
      expect(ExportServiceArchivos.campoCsv('dos\nlíneas'), '"dos\nlíneas"');
    });

    test('exportarCsv escribe huellas_AAAAMMDD.csv con BOM, encabezado y filas', () async {
      final servicio = ExportServiceArchivos(carpeta: () async => carpeta);

      final archivo = await servicio.exportarCsv(entradas, albumes: [album]);

      expect(archivo.path, matches(RegExp(r'exportaciones/huellas_\d{8}\.csv$')));
      final bytes = await archivo.readAsBytes();
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]); // BOM de UTF-8 para Excel
      final texto = utf8.decode(bytes.sublist(3));
      final lineas = texto.split('\r\n');
      expect(lineas.first, ExportServiceArchivos.encabezadosCsv.join(','));
      expect(texto, contains('"Dijo ""hola"", y se fue"'));
      expect(texto, contains('"Primera línea\nSegunda línea"'));
      expect(texto, contains('"Viaje, 2026"'));
      expect(texto, contains('playa; amigos'));
      expect(texto, contains('Mañana tranquila'));
      // Encabezado + 2 entradas + línea vacía final.
      expect(lineas, hasLength(4));
    });

    test('exportarJson escribe una lista legible con álbum y etiquetas', () async {
      final servicio = ExportServiceArchivos(carpeta: () async => carpeta);

      final archivo = await servicio.exportarJson(entradas, albumes: [album]);

      expect(archivo.path, matches(RegExp(r'exportaciones/huellas_\d{8}\.json$')));
      final texto = await archivo.readAsString();
      expect(texto, contains('\n  {')); // con sangría
      final lista = jsonDecode(texto) as List<dynamic>;
      expect(lista, hasLength(2));
      final primera = lista.first as Map<String, dynamic>;
      expect(primera['titulo'], 'Dijo "hola", y se fue');
      expect(primera['album'], 'Viaje, 2026');
      expect(primera['etiquetas'], ['playa', 'amigos']);
      expect(primera['calificacion'], 9);
      expect(primera['animo'], 'feliz');
      expect((lista[1] as Map<String, dynamic>)['album'], isNull);
    });
  });

  group('BitacoraService (RF12)', () {
    test('formatearLinea sigue el formato acordado', () {
      final linea = BitacoraServiceArchivo.formatearLinea(
        fecha: DateTime(2026, 11, 29, 9, 5, 3),
        accion: AccionBitacora.enviar,
        uuid: 'uuid-1',
        titulo: 'Día de\nplaya',
        resultado: ResultadoBitacora.pendiente,
        detalle: 'intento 1 de 3: No hay conexión',
      );
      expect(linea,
          '2026-11-29 09:05:03 | ENVIAR | uuid-1 | «Día de playa» | PENDIENTE intento 1 de 3: No hay conexión');
    });

    test('registrar agrega líneas, leer las da de la más reciente a la más antigua y limpiar las borra', () async {
      final bitacora = BitacoraServiceArchivo(carpeta: () async => carpeta);
      expect(await bitacora.leer(), isEmpty);

      await bitacora.registrar(
          accion: AccionBitacora.enviar, uuid: 'u1', titulo: 'Uno', resultado: ResultadoBitacora.ok);
      await bitacora.registrar(
          accion: AccionBitacora.borrar, uuid: 'u2', titulo: 'Dos', resultado: ResultadoBitacora.error,
          detalle: 'Sin conexión');

      final lineas = await bitacora.leer();
      expect(lineas, hasLength(2));
      expect(lineas.first, endsWith('| BORRAR | u2 | «Dos» | ERROR Sin conexión'));
      expect(lineas.last, endsWith('| ENVIAR | u1 | «Uno» | OK'));
      expect(File('${carpeta.path}/sync_log.txt').existsSync(), isTrue);

      await bitacora.limpiar();
      expect(await bitacora.leer(), isEmpty);
    });
  });
}
