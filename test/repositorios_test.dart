import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/data/datasources/diario_database.dart';
import 'package:huellas/data/repositories/album_repository_sqlite.dart';
import 'package:huellas/data/repositories/diario_repository_sqlite.dart';
import 'package:huellas/data/repositories/etiqueta_repository_sqlite.dart';
import 'package:huellas/domain/models/entrada_diario.dart';

import 'helpers/dobles.dart';

void main() {
  late Directory carpeta;
  late DiarioDatabase fuente;
  late MediaFalsa media;
  late DiarioRepositorySqlite diario;
  late AlbumRepositorySqlite albumes;
  late EtiquetaRepositorySqlite etiquetas;

  setUp(() async {
    carpeta = await Directory.systemTemp.createTemp('huellas_repos');
    fuente = baseDePrueba(carpeta);
    media = MediaFalsa();
    diario = DiarioRepositorySqlite(fuente, media);
    albumes = AlbumRepositorySqlite(fuente);
    etiquetas = EtiquetaRepositorySqlite(fuente);
  });

  tearDown(() async {
    await fuente.cerrar();
    await carpeta.delete(recursive: true);
  });

  group('Entradas', () {
    test('guardar inserta y devuelve la entrada con id', () async {
      final guardada = await diario.guardar(entradaDePrueba(titulo: 'Bacalar'));
      expect(guardada.id, isNotNull);
      final leida = await diario.obtenerPorId(guardada.id!);
      expect(leida!.titulo, 'Bacalar');
      expect(leida.uuid, guardada.uuid);
      expect(leida.calificacion, 8);
    });

    test('obtenerTodas ordena por fecha y filtra por ánimo y por álbum', () async {
      final viaje = await albumes.crear('Viaje');
      await diario.guardar(entradaDePrueba(
          titulo: 'Vieja', fecha: DateTime(2026, 1, 1), animo: EstadoAnimo.feliz));
      await diario.guardar(entradaDePrueba(
          titulo: 'Nueva', fecha: DateTime(2026, 11, 1), albumId: viaje.id));

      expect((await diario.obtenerTodas()).map((e) => e.titulo), ['Nueva', 'Vieja']);
      expect((await diario.obtenerTodas(animo: EstadoAnimo.feliz)).single.titulo, 'Vieja');
      expect((await diario.obtenerTodas(albumId: viaje.id)).single.titulo, 'Nueva');
    });

    test('eliminar borra la entrada y su foto', () async {
      final e = await diario.guardar(entradaDePrueba(foto: 'foto_9.jpg'));
      await diario.eliminar(e);
      expect(await diario.obtenerPorId(e.id!), isNull);
      expect(media.borradas, ['foto_9.jpg']);
    });

    test('pendientesDeSincronizar sólo trae compartidas pendientes (y errores si se piden)', () async {
      await diario.guardar(entradaDePrueba(titulo: 'Privada'));
      await diario.guardar(entradaDePrueba(titulo: 'Pendiente', compartida: true));
      await diario.guardar(entradaDePrueba(
          titulo: 'Con error', compartida: true, estadoSync: EstadoSync.error));
      await diario.guardar(entradaDePrueba(
          titulo: 'Enviada', compartida: true, estadoSync: EstadoSync.sincronizada));

      expect((await diario.pendientesDeSincronizar()).map((e) => e.titulo), ['Pendiente']);
      expect((await diario.pendientesDeSincronizar(incluirErrores: true)).map((e) => e.titulo),
          unorderedEquals(['Pendiente', 'Con error']));
    });

    test('actualizarSync cambia el estado y conserva el id remoto si no llega otro', () async {
      final e = await diario.guardar(entradaDePrueba(compartida: true));
      await diario.actualizarSync(e.id!,
          estado: EstadoSync.sincronizada, remoteId: 55, intentos: 0);
      await diario.actualizarSync(e.id!, estado: EstadoSync.pendiente, intentos: 1);

      final leida = (await diario.obtenerPorId(e.id!))!;
      expect(leida.estadoSync, EstadoSync.pendiente);
      expect(leida.intentosSync, 1);
      expect(leida.remoteId, 55);
    });

    test('dejarDeCompartir deja privada la entrada de ese uuid y conserva sus etiquetas', () async {
      final viaje = await etiquetas.crearOObtener('viaje');
      final compartida = await diario.guardar(
          entradaDePrueba(compartida: true, estadoSync: EstadoSync.sincronizada, remoteId: 9),
          etiquetaIds: [viaje.id!]);
      final otra = await diario.guardar(
          entradaDePrueba(compartida: true, estadoSync: EstadoSync.sincronizada, remoteId: 10));

      await diario.dejarDeCompartir(compartida.uuid);

      final leida = (await diario.obtenerPorId(compartida.id!))!;
      expect(leida.compartida, isFalse);
      expect(leida.estadoSync, EstadoSync.local);
      expect(leida.remoteId, isNull);
      expect(leida.intentosSync, 0);
      expect(leida.etiquetas.single.nombre, 'viaje');
      // Las demás entradas no cambian.
      expect((await diario.obtenerPorId(otra.id!))!.remoteId, 10);
      // Un uuid que no existe en el teléfono no es un error.
      await diario.dejarDeCompartir('no-existe');
    });
  });

  group('Etiquetas (RN10)', () {
    test('crearOObtener no duplica sin distinguir mayúsculas (también con Ñ y acentos)', () async {
      final a = await etiquetas.crearOObtener('Viaje');
      final b = await etiquetas.crearOObtener('  VIAJE ');
      final c = await etiquetas.crearOObtener('Ñandú');
      final d = await etiquetas.crearOObtener('ñandú');

      expect(b.id, a.id);
      expect(d.id, c.id);
      expect((await etiquetas.obtenerTodas()).map((e) => e.nombre),
          unorderedEquals(['Viaje', 'Ñandú']));
    });

    test('crearOObtener rechaza un nombre vacío', () async {
      expect(() => etiquetas.crearOObtener('   '), throwsA(isA<AppException>()));
    });

    test('guardar asigna etiquetas y obtenerPorId/obtenerTodas las regresan', () async {
      final playa = await etiquetas.crearOObtener('playa');
      final amigos = await etiquetas.crearOObtener('amigos');
      final e = await diario.guardar(entradaDePrueba(),
          etiquetaIds: [playa.id!, amigos.id!, playa.id!]); // la repetida se ignora

      expect(e.etiquetas.map((t) => t.nombre), ['amigos', 'playa']);
      expect((await diario.obtenerTodas()).single.etiquetas, hasLength(2));
    });

    test('una entrada lleva máximo 5 etiquetas', () async {
      final ids = [
        for (final n in ['a', 'b', 'c', 'd', 'e', 'f']) (await etiquetas.crearOObtener(n)).id!,
      ];
      expect(() => diario.guardar(entradaDePrueba(), etiquetaIds: ids),
          throwsA(isA<AppException>()));
      expect(await diario.obtenerTodas(), isEmpty);
    });

    test('la entrada y sus etiquetas se guardan en una transacción', () async {
      // La etiqueta 999 no existe: falla la llave foránea y no se guarda nada.
      await expectLater(diario.guardar(entradaDePrueba(), etiquetaIds: [999]),
          throwsA(isA<AppException>()));
      expect(await diario.obtenerTodas(), isEmpty);
    });

    test('al actualizar se reemplazan las etiquetas y al borrar la entrada se borra la relación', () async {
      final playa = await etiquetas.crearOObtener('playa');
      final familia = await etiquetas.crearOObtener('familia');
      final e = await diario.guardar(entradaDePrueba(), etiquetaIds: [playa.id!]);

      final actualizada = await diario.guardar(e, etiquetaIds: [familia.id!]);
      expect(actualizada.etiquetas.map((t) => t.nombre), ['familia']);

      await diario.eliminar(actualizada);
      final db = await fuente.database;
      expect(await db.query(DiarioDatabase.tablaEntradaEtiquetas), isEmpty);
      // La etiqueta sigue existiendo para otras entradas.
      expect(await etiquetas.obtenerTodas(), hasLength(2));
    });

    test('al actualizar sin pasar etiquetas se conservan las que tenía', () async {
      final playa = await etiquetas.crearOObtener('playa');
      final viaje = await albumes.crear('Viaje');
      final e = await diario.guardar(entradaDePrueba(), etiquetaIds: [playa.id!]);

      // Por ejemplo, "mover a un álbum": sólo cambia album_id.
      final movida = await diario.guardar(e.copyWith(albumId: viaje.id));

      expect(movida.albumId, viaje.id);
      expect(movida.etiquetas.map((t) => t.nombre), ['playa']);
    });
  });

  test('no se guarda una entrada sin uuid (RN13)', () async {
    final sinUuid = EntradaDiario(
      uuid: '  ',
      titulo: 'Sin uuid',
      contenido: 'x',
      fecha: DateTime(2026, 11, 20),
    );
    await expectLater(diario.guardar(sinUuid), throwsA(isA<AppException>()));
    expect(await diario.obtenerTodas(), isEmpty);
  });

  group('Álbumes', () {
    test('el nombre es único sin distinguir mayúsculas', () async {
      await albumes.crear('Viaje a Bacalar', descripcion: 'Semana Santa');
      expect(() => albumes.crear('viaje a bacalar'), throwsA(isA<AppException>()));
      expect(() => albumes.crear('  '), throwsA(isA<AppException>()));
      final todos = await albumes.obtenerTodos();
      expect(todos.single.descripcion, 'Semana Santa');
    });

    test('obtenerResumenes cuenta entradas y usa la foto más reciente de portada', () async {
      final viaje = await albumes.crear('Viaje');
      await albumes.crear('Vacío');
      await diario.guardar(entradaDePrueba(
          albumId: viaje.id, foto: 'vieja.jpg', fecha: DateTime(2026, 1, 1)));
      await diario.guardar(entradaDePrueba(
          albumId: viaje.id, foto: 'nueva.jpg', fecha: DateTime(2026, 6, 1)));
      await diario.guardar(entradaDePrueba(albumId: viaje.id, fecha: DateTime(2026, 9, 1)));

      final resumenes = await albumes.obtenerResumenes();
      expect(resumenes.map((r) => r.album.nombre), ['Vacío', 'Viaje']);
      expect(resumenes[0].cantidad, 0);
      expect(resumenes[0].fotoPortada, isNull);
      expect(resumenes[1].cantidad, 3);
      expect(resumenes[1].fotoPortada, 'nueva.jpg');

      final fotos = await diario.entradasConFotoDeAlbum(viaje.id!);
      expect(fotos.map((e) => e.foto), ['nueva.jpg', 'vieja.jpg']);
    });

    test('RN11: al eliminar un álbum sus entradas quedan sin álbum', () async {
      final viaje = await albumes.crear('Viaje');
      final a = await diario.guardar(entradaDePrueba(titulo: 'Uno', albumId: viaje.id));
      final b = await diario.guardar(entradaDePrueba(titulo: 'Dos', albumId: viaje.id));

      await albumes.eliminar(viaje.id!);

      expect(await albumes.obtenerTodos(), isEmpty);
      final entradas = await diario.obtenerTodas();
      expect(entradas, hasLength(2));
      expect(entradas.every((e) => e.albumId == null), isTrue);
      expect((await diario.obtenerPorId(a.id!))!.titulo, 'Uno');
      expect((await diario.obtenerPorId(b.id!))!.titulo, 'Dos');
    });
  });
}
