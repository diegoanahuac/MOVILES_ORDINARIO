import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/data/datasources/diario_database.dart';
import 'package:huellas/data/repositories/diario_repository_sqlite.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/services/bitacora_service.dart';
import 'package:huellas/services/sync_service.dart';

import 'helpers/dobles.dart';

/// Pruebas de "Compartir huella". El servidor, los ajustes, la bitácora y la
/// cámara son dobles de prueba; las entradas se guardan en una base SQLite
/// temporal para revisar cómo quedan las columnas de sincronización.
void main() {
  late Directory carpeta;
  late DiarioDatabase fuente;
  late DiarioRepositorySqlite diario;
  late ApiFalsa api;
  late PreferenciasFalsas preferencias;
  late BitacoraFalsa bitacora;
  late MediaFalsa media;
  late SyncServiceApi sync;

  const sinConexion = ServidorException(
      'No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.');

  setUp(() async {
    carpeta = await Directory.systemTemp.createTemp('huellas_sync');
    fuente = baseDePrueba(carpeta);
    media = MediaFalsa()..carpetaTemporal = carpeta;
    diario = DiarioRepositorySqlite(fuente, media);
    api = ApiFalsa();
    preferencias = PreferenciasFalsas(aliasGuardado: 'diego');
    bitacora = BitacoraFalsa();
    sync = SyncServiceApi(diario, api, preferencias, bitacora, media);
  });

  tearDown(() async {
    await fuente.cerrar();
    await carpeta.delete(recursive: true);
  });

  test('envía la huella, registra el alias, sube la foto y la marca sincronizada', () async {
    final entrada = await diario.guardar(entradaDePrueba(
        compartida: true, foto: 'foto_1.jpg', latitud: 21.04467, longitud: -89.64231));

    final resultado = await sync.compartir(entrada);

    expect(api.aliasRegistrados, ['diego']);
    expect(preferencias.id, 7);
    expect(media.preparadas, ['foto_1.jpg']); // RN12: se reduce antes de subir
    expect(api.fotosSubidas, [100]);
    expect(resultado.estadoSync, EstadoSync.sincronizada);
    final guardada = (await diario.obtenerPorId(entrada.id!))!;
    expect(guardada.estadoSync, EstadoSync.sincronizada);
    expect(guardada.remoteId, 100);
    expect(guardada.intentosSync, 0);
    expect(bitacora.anotaciones.single.resultado, ResultadoBitacora.ok);
    expect(bitacora.anotaciones.single.uuid, entrada.uuid);
  });

  test('RN05: las coordenadas viajan redondeadas a 3 decimales; en el teléfono no cambian', () async {
    final entrada = await diario.guardar(
        entradaDePrueba(compartida: true, latitud: 21.04467, longitud: -89.64231));

    await sync.compartir(entrada);

    final enviada = api.huellasRegistradas.single;
    expect(enviada.latitud, 21.045);
    expect(enviada.longitud, -89.642);
    final local = (await diario.obtenerPorId(entrada.id!))!;
    expect(local.latitud, 21.04467);
  });

  test('RN04: una entrada privada nunca sale del teléfono', () async {
    final privada = await diario.guardar(entradaDePrueba(compartida: false));

    await expectLater(sync.compartir(privada), throwsA(isA<AppException>()));
    final resumen = await sync.reintentarPendientes(incluirErrores: true);

    expect(api.huellasRegistradas, isEmpty);
    expect(resumen.huboEnvios, isFalse);
    expect((await diario.obtenerPorId(privada.id!))!.estadoSync, EstadoSync.local);
  });

  test('RN04: si la entrada ya es privada en la base (se borró desde Explorar), no se envía', () async {
    final entrada = await diario.guardar(entradaDePrueba(compartida: true));
    await diario.dejarDeCompartir(entrada.uuid);

    // El objeto que se pasa todavía dice compartida = true, pero manda la base.
    await expectLater(sync.compartir(entrada), throwsA(isA<AppException>()));
    expect(api.huellasRegistradas, isEmpty);
  });

  test('RN06: tras 3 fallos la entrada queda en "error" hasta que el usuario reintente', () async {
    preferencias.id = 7;
    api.fallarCon = sinConexion;
    final entrada = await diario.guardar(entradaDePrueba(compartida: true));

    for (final esperado in [EstadoSync.pendiente, EstadoSync.pendiente, EstadoSync.error]) {
      await expectLater(sync.compartir(entrada), throwsA(isA<AppException>()));
      expect((await diario.obtenerPorId(entrada.id!))!.estadoSync, esperado);
    }
    expect((await diario.obtenerPorId(entrada.id!))!.intentosSync, 3);
    expect(bitacora.anotaciones.map((a) => a.resultado), [
      ResultadoBitacora.pendiente,
      ResultadoBitacora.pendiente,
      ResultadoBitacora.error,
    ]);
    expect(bitacora.anotaciones.last.detalle, contains('intento 3 de 3'));

    // El reintento automático no toca las que están en error...
    api.fallarCon = null;
    expect((await sync.reintentarPendientes()).huboEnvios, isFalse);
    // ...pero el botón "Reintentar" sí.
    final resumen = await sync.reintentarPendientes(incluirErrores: true);
    expect(resumen.enviadas, 1);
    expect((await diario.obtenerPorId(entrada.id!))!.estadoSync, EstadoSync.sincronizada);
  });

  test('reintentarPendientes resume enviadas, fallidas y el último error', () async {
    preferencias.id = 7;
    api.fallarCon = sinConexion;
    await diario.guardar(entradaDePrueba(titulo: 'Uno', compartida: true));
    await diario.guardar(entradaDePrueba(titulo: 'Dos', compartida: true));

    final resumen = await sync.reintentarPendientes();

    expect(resumen.enviadas, 0);
    expect(resumen.fallidas, 2);
    expect(resumen.ultimoError, contains('No hay conexión'));
  });

  test('sin alias avisa y no cuenta como intento fallido', () async {
    preferencias.aliasGuardado = null;
    final entrada = await diario.guardar(entradaDePrueba(compartida: true));

    await expectLater(
      sync.compartir(entrada),
      throwsA(isA<AppException>().having((e) => e.mensaje, 'mensaje', contains('alias'))),
    );
    final guardada = (await diario.obtenerPorId(entrada.id!))!;
    expect(guardada.estadoSync, EstadoSync.pendiente);
    expect(guardada.intentosSync, 0);
    expect(api.huellasRegistradas, isEmpty);
  });

  test('si el servidor ya no conoce al usuario (404) registra el alias otra vez', () async {
    preferencias.id = 3; // id viejo
    api.fallarRegistroUnaVez =
        const ServidorException('No existe el usuario 3', codigoHttp: 404);
    final entrada = await diario.guardar(entradaDePrueba(compartida: true));

    await sync.compartir(entrada);

    expect(api.aliasRegistrados, ['diego']);
    expect(preferencias.id, 7);
    expect((await diario.obtenerPorId(entrada.id!))!.estadoSync, EstadoSync.sincronizada);
  });

  test('un error inesperado (no AppException) también cuenta como intento y va a la bitácora',
      () async {
    preferencias.id = 7;
    final revienta = SyncServiceApi(diario, ApiQueRevienta(), preferencias, bitacora, media);
    final entrada = await diario.guardar(entradaDePrueba(compartida: true));

    await expectLater(revienta.compartir(entrada), throwsA(isA<AppException>()));

    final guardada = (await diario.obtenerPorId(entrada.id!))!;
    expect(guardada.estadoSync, EstadoSync.pendiente);
    expect(guardada.intentosSync, 1);
    expect(bitacora.anotaciones.single.resultado, ResultadoBitacora.pendiente);
  });

  test('reintentarPendientes no se corta con un error inesperado: intenta todas', () async {
    preferencias.id = 7;
    final revienta = SyncServiceApi(diario, ApiQueRevienta(), preferencias, bitacora, media);
    await diario.guardar(entradaDePrueba(titulo: 'Uno', compartida: true));
    await diario.guardar(entradaDePrueba(titulo: 'Dos', compartida: true));

    final resumen = await revienta.reintentarPendientes();

    expect(resumen.fallidas, 2);
    expect(bitacora.anotaciones, hasLength(2));
  });

  test('una entrada que se borró del teléfono ya no se envía (RN07) ni cuenta intento', () async {
    preferencias.id = 7;
    final entrada = await diario.guardar(entradaDePrueba(titulo: 'La borré', compartida: true));
    // "Reintentar envíos" leyó la lista antes de que el usuario la borrara.
    final instantanea = await diario.pendientesDeSincronizar();
    await diario.eliminar(entrada);

    await expectLater(sync.compartir(instantanea.single), throwsA(isA<AppException>()));

    expect(api.huellasRegistradas, isEmpty);
    expect(bitacora.anotaciones, isEmpty);
  });

  test('409 (la huella es de otro alias) pasa a "error" de inmediato y explica qué hacer',
      () async {
    preferencias.id = 7;
    api.fallarRegistroUnaVez = const ServidorException(
        'Ese identificador (UUID) ya pertenece a una huella de otro usuario',
        codigoHttp: 409);
    final entrada = await diario.guardar(entradaDePrueba(compartida: true));

    await expectLater(
      sync.compartir(entrada),
      throwsA(isA<ServidorException>()
          .having((e) => e.mensaje, 'mensaje', contains('otro alias'))),
    );

    final guardada = (await diario.obtenerPorId(entrada.id!))!;
    expect(guardada.estadoSync, EstadoSync.error); // Sin esperar 3 intentos.
    expect(guardada.intentosSync, 1);
    // El reenvío automático ya no la vuelve a intentar.
    expect((await sync.reintentarPendientes()).huboEnvios, isFalse);
  });

  test('422 (datos no válidos) también pasa a "error" de inmediato', () async {
    preferencias.id = 7;
    api.fallarRegistroUnaVez = const ServidorException(
        'Datos no válidos: titulo debe tener al menos 3 caracteres',
        codigoHttp: 422);
    final entrada = await diario.guardar(entradaDePrueba(compartida: true));

    await expectLater(sync.compartir(entrada), throwsA(isA<ServidorException>()));
    expect((await diario.obtenerPorId(entrada.id!))!.estadoSync, EstadoSync.error);
  });

  group('RN07: borrar del servidor', () {
    test('usa el id remoto de la base aunque la pantalla tenga la entrada vieja', () async {
      preferencias.id = 7;
      final guardada = await diario.guardar(entradaDePrueba(compartida: true));
      // El detalle cargó la entrada antes de que terminara el envío...
      final enPantalla = (await diario.obtenerPorId(guardada.id!))!;
      expect(enPantalla.remoteId, isNull);
      // ...y mientras estaba abierto, el envío terminó.
      await sync.compartir(guardada);

      expect(await sync.eliminarDelServidor(enPantalla), isTrue);
      expect(api.borradas, [100]); // Sí se mandó el DELETE.
    });

    test('403 (se compartió con otro alias) devuelve false y lo explica en la bitácora',
        () async {
      preferencias.id = 8;
      api.fallarCon = const ServidorException('Sólo el autor puede borrar esta huella',
          codigoHttp: 403);
      final e = entradaDePrueba(compartida: true, remoteId: 55);

      expect(await sync.eliminarDelServidor(e), isFalse);
      expect(bitacora.anotaciones.single.resultado, ResultadoBitacora.error);
      expect(bitacora.anotaciones.single.detalle, contains('otro alias'));
    });

    test('si nunca se envió no hay nada que borrar', () async {
      final e = entradaDePrueba(compartida: true);
      expect(await sync.eliminarDelServidor(e), isTrue);
      expect(api.borradas, isEmpty);
    });

    test('borra con el id remoto y lo anota en la bitácora', () async {
      preferencias.id = 7;
      final e = entradaDePrueba(compartida: true, remoteId: 55);

      expect(await sync.eliminarDelServidor(e), isTrue);
      expect(api.borradas, [55]);
      expect(bitacora.anotaciones.single.accion, AccionBitacora.borrar);
      expect(bitacora.anotaciones.single.resultado, ResultadoBitacora.ok);
    });

    test('sin conexión devuelve false y deja el intento en la bitácora', () async {
      preferencias.id = 7;
      api.fallarCon = sinConexion;
      final e = entradaDePrueba(compartida: true, remoteId: 55);

      expect(await sync.eliminarDelServidor(e), isFalse);
      expect(bitacora.anotaciones.single.resultado, ResultadoBitacora.error);
      expect(bitacora.anotaciones.single.detalle, contains('No hay conexión'));
    });

    test('si el servidor ya no la tenía (404) cuenta como borrada', () async {
      preferencias.id = 7;
      api.fallarCon = const ServidorException('No existe la huella 55', codigoHttp: 404);
      final e = entradaDePrueba(compartida: true, remoteId: 55);

      expect(await sync.eliminarDelServidor(e), isTrue);
    });
  });
}
