@Tags(['backend'])
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/data/datasources/diario_database.dart';
import 'package:huellas/data/repositories/diario_repository_sqlite.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/domain/models/huella_compartida.dart';
import 'package:huellas/domain/reglas/reglas_negocio.dart';
import 'package:huellas/services/api_service.dart';
import 'package:huellas/services/bitacora_service.dart';
import 'package:huellas/services/media_service.dart';
import 'package:huellas/services/sync_service.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'helpers/dobles.dart';

/// Prueba de integración REAL con el servicio web (FastAPI + PostgreSQL).
///
/// A diferencia de las otras pruebas, aquí no hay un servidor falso: la app
/// (ApiServiceHttp + SyncServiceApi + SQLite + MediaService) habla por HTTP con
/// el backend de verdad. Por eso NO corre por omisión: hay que levantar el
/// backend y pasar su URL.
///
/// Cómo correrla:
///   1. En una terminal, desde backend/:
///        ~/.venvs/huellas-backend/bin/python -m uvicorn app.main:app --port 8010
///   2. Desde la raíz del proyecto:
///        flutter test --tags backend \
///          --dart-define=HUELLAS_BACKEND=http://127.0.0.1:8010 \
///          test/integracion_backend_test.dart
///
/// La prueba borra del servidor las huellas que crea. Los dos alias de prueba
/// se reutilizan en cada corrida (POST /usuarios devuelve el que ya existe).
const urlBackend = String.fromEnvironment('HUELLAS_BACKEND');

const aliasPrueba = 'prueba_integracion';
const aliasIntruso = 'prueba_intruso';
const nombreFoto = 'foto_grande.jpg';

void main() {
  if (urlBackend.isEmpty) {
    test(
      'integración con el backend real',
      () {},
      skip: 'Necesita el backend. Córrela con: flutter test --tags backend '
          '--dart-define=HUELLAS_BACKEND=http://127.0.0.1:8010 test/integracion_backend_test.dart',
    );
    return;
  }

  // El binding de pruebas hace falta para simular path_provider (abajo).
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory carpeta;
  late Directory documentos; // hace las veces de <Documentos> del iPhone
  late Directory temporal; // hace las veces de la carpeta temporal de iOS
  late DiarioDatabase fuente;
  late DiarioRepositorySqlite diario;
  late MediaServiceImagePicker media;
  late PreferenciasFalsas preferencias;
  late BitacoraServiceArchivo bitacora;
  late http.Client cliente;
  late ApiQueCuenta api;
  late SyncServiceApi sync;

  // Estado que pasa de una prueba a la siguiente (es un recorrido en orden).
  late Uint8List fotoOriginal;
  late EntradaDiario compartida;
  late HuellaCompartida enServidor;
  final remotasCreadas = <int>{}; // para dejar el servidor limpio al final

  setUpAll(() async {
    // El binding de pruebas responde 400 a cualquier petición HTTP para que
    // las pruebas no usen la red por accidente. Esta prueba sí la necesita.
    HttpOverrides.global = null;

    carpeta = await Directory.systemTemp.createTemp('huellas_backend');
    documentos = await Directory(p.join(carpeta.path, 'Documentos')).create();
    temporal = await Directory(p.join(carpeta.path, 'tmp')).create();

    // path_provider es un plugin de iOS: en la Mac se simula con carpetas
    // temporales para poder usar el MediaService real (reducción de la foto).
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (llamada) async => switch (llamada.method) {
        'getApplicationDocumentsDirectory' => documentos.path,
        'getTemporaryDirectory' => temporal.path,
        _ => null,
      },
    );

    fuente = baseDePrueba(carpeta);
    media = MediaServiceImagePicker();
    diario = DiarioRepositorySqlite(fuente, media);
    preferencias = PreferenciasFalsas(url: urlBackend, aliasGuardado: aliasPrueba);
    bitacora = BitacoraServiceArchivo(carpeta: () async => documentos);
    cliente = http.Client();
    api = ApiQueCuenta(ApiServiceHttp(cliente, preferencias));
    sync = SyncServiceApi(diario, api, preferencias, bitacora, media);
  });

  tearDownAll(() async {
    // Deja el servidor como estaba: borra las huellas que creó la prueba.
    final usuarioId = preferencias.id;
    preferencias.url = urlBackend;
    if (usuarioId != null) {
      for (final remota in remotasCreadas) {
        try {
          await api.borrarHuella(remota, usuarioId);
        } on AppException {
          // Si ya no existía, no hay nada que limpiar.
        }
      }
    }
    cliente.close();
    await fuente.cerrar();
    await carpeta.delete(recursive: true);
  });

  test('GET /salud: el servidor y la base de datos responden', () async {
    final salud = await api.salud();

    expect(salud.todoBien, isTrue);
    expect(salud.version, '1.0');
  });

  test('POST /usuarios: si el alias ya existe devuelve el mismo id; un alias inválido trae "detalle"',
      () async {
    final primero = await api.registrarUsuario(aliasPrueba);
    final segundo = await api.registrarUsuario('  $aliasPrueba  ');

    expect(segundo.id, primero.id);
    expect(segundo.alias, aliasPrueba);
    // 422: el mensaje en español del servidor llega tal cual para mostrarlo en Ajustes.
    await expectLater(
      api.registrarUsuario('con espacio'),
      throwsA(errorDelServidor(422, allOf(startsWith('Datos no válidos'), contains('alias')))),
    );
  });

  test(
    'compartir: registra el alias, envía la huella, reduce la foto de 4000x3000 (RN12) y la marca sincronizada',
    () async {
      // Foto "de cámara" de 4000x3000 que pesa más de 2 MB: el servidor la
      // rechazaría (413) si la app no la redujera antes de subirla.
      fotoOriginal = await Isolate.run(fotoGrandeJpeg);
      expect(fotoOriginal.length, greaterThan(bytesMaximosFotoServidor));
      await Directory(p.join(documentos.path, 'fotos')).create();
      await File(p.join(documentos.path, 'fotos', nombreFoto)).writeAsBytes(fotoOriginal);

      final entrada = await diario.guardar(entradaDePrueba(
        titulo: 'Integración: cenote en Homún, ñ y acentos',
        compartida: true,
        foto: nombreFoto,
        latitud: 21.04467,
        longitud: -89.64231,
        animo: EstadoAnimo.feliz,
      ));
      expect(preferencias.id, isNull); // todavía no hay usuario: compartir lo registra

      final reloj = Stopwatch()..start();
      final resultado = await sync.compartir(entrada);
      reloj.stop();
      remotasCreadas.add(resultado.remoteId!);
      // ignore: avoid_print
      print('compartir con foto de 4000x3000 tardó ${reloj.elapsedMilliseconds} ms');

      expect(preferencias.id, isNotNull);
      expect(resultado.estadoSync, EstadoSync.sincronizada);
      compartida = (await diario.obtenerPorId(entrada.id!))!;
      expect(compartida.estadoSync, EstadoSync.sincronizada);
      expect(compartida.remoteId, resultado.remoteId);
      expect(compartida.intentosSync, 0);
      expect(api.huellasEnviadas, 1);
      expect(api.fotosSubidas, 1);
      // La copia reducida era temporal y se borró después de subirla...
      expect(temporal.listSync(), isEmpty);
      // ...y la foto original del teléfono sigue intacta (RN05: lo exacto se queda aquí).
      expect(File(p.join(documentos.path, 'fotos', nombreFoto)).lengthSync(), fotoOriginal.length);
      // Bitácora real (RF12): una línea con el formato acordado.
      final linea = (await bitacora.leer()).first;
      expect(
        linea,
        matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} \| ENVIAR \| '
            '${compartida.uuid}'
            r' \| «Integración: cenote en Homún, ñ y acentos» \| OK id remoto \d+$')),
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('GET /huellas la regresa con coordenadas aproximadas (RN05) y una foto_url descargable', () async {
    final pagina = await api.listarHuellas(usuarioId: preferencias.id, limite: 50);
    enServidor = pagina.huellas.singleWhere((h) => h.uuidCliente == compartida.uuid);

    expect(enServidor.id, compartida.remoteId);
    expect(enServidor.alias, aliasPrueba);
    expect(enServidor.usuarioId, preferencias.id);
    expect(enServidor.titulo, compartida.titulo); // los acentos llegan bien (UTF-8)
    expect(enServidor.contenido, compartida.contenido);
    expect(enServidor.fecha, compartida.fecha);
    expect(enServidor.animo, EstadoAnimo.feliz);
    expect(enServidor.calificacion, compartida.calificacion);
    expect(enServidor.latitud, 21.045);
    expect(enServidor.longitud, -89.642);
    expect(enServidor.fotoUrl, startsWith('$urlBackend/fotos/'));

    // La foto se descarga como lo hace Image.network en Explorar.
    final respuesta =
        await cliente.get(Uri.parse(enServidor.fotoUrl!)).timeout(const Duration(seconds: 10));
    expect(respuesta.statusCode, 200);
    expect(respuesta.headers['content-type'], 'image/jpeg');
    expect(respuesta.bodyBytes.length, lessThanOrEqualTo(bytesMaximosFotoServidor));
    final imagen = img.decodeJpg(respuesta.bodyBytes)!;
    expect(imagen.width, 800); // RN12: 800 px de lado mayor, sin deformarse
    expect(imagen.height, 600);

    // GET /huellas/{id} (pantalla de detalle de Explorar) devuelve lo mismo.
    final detalle = await api.obtenerHuella(enServidor.id);
    expect(detalle.fotoUrl, enServidor.fotoUrl);
    expect(detalle.uuidCliente, compartida.uuid);
  });

  test('RN12 en el servidor: la foto sin reducir responde 413 y un archivo que no es imagen 415, con "detalle"',
      () async {
    final original = File(p.join(documentos.path, 'fotos', nombreFoto));
    await expectLater(
      api.subirFoto(compartida.remoteId!, original, preferencias.id!),
      throwsA(errorDelServidor(413, 'La foto no puede pesar más de 2 MB')),
    );

    final noEsFoto = File(p.join(carpeta.path, 'nota.jpg'))..writeAsStringSync('no soy una foto');
    await expectLater(
      api.subirFoto(compartida.remoteId!, noEsFoto, preferencias.id!),
      throwsA(errorDelServidor(415, contains('JPEG o PNG'))),
    );

    // La foto que ya estaba no se pierde por los intentos fallidos.
    expect((await api.obtenerHuella(compartida.remoteId!)).fotoUrl, enServidor.fotoUrl);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('RN13: reenviar el mismo uuid no duplica la huella ni vuelve a subir la foto', () async {
    final totalAntes = (await api.listarHuellas(usuarioId: preferencias.id)).total;

    // Directo al servicio web: responde la huella que ya existía.
    final repetida = await api.registrarHuella(compartida, preferencias.id!);
    expect(repetida.id, compartida.remoteId);

    // Como lo haría la app si la red se cortó justo después del POST: la
    // entrada vuelve a "pendiente" y el reenvío automático la manda otra vez.
    await diario.actualizarSync(compartida.id!, estado: EstadoSync.pendiente, intentos: 1);
    final fotosAntes = api.fotosSubidas;
    final resumen = await sync.reintentarPendientes();

    expect(resumen.enviadas, 1);
    expect(resumen.fallidas, 0);
    expect(api.fotosSubidas, fotosAntes); // el servidor ya tenía la foto
    final reenviada = (await diario.obtenerPorId(compartida.id!))!;
    expect(reenviada.estadoSync, EstadoSync.sincronizada);
    expect(reenviada.remoteId, compartida.remoteId);
    expect(reenviada.intentosSync, 0);
    expect((await api.listarHuellas(usuarioId: preferencias.id)).total, totalAntes);
  });

  test('RN08: otro usuario no puede borrar la huella (403 con "detalle")', () async {
    final intruso = await api.registrarUsuario(aliasIntruso);
    expect(intruso.id, isNot(preferencias.id));

    await expectLater(
      api.borrarHuella(compartida.remoteId!, intruso.id),
      throwsA(errorDelServidor(403, isNotEmpty)),
    );
    expect((await api.obtenerHuella(compartida.remoteId!)).id, compartida.remoteId);
  });

  test('RN07: al eliminar la entrada también se borra del servidor (huella y foto)', () async {
    expect(await sync.eliminarDelServidor(compartida), isTrue);
    await diario.eliminar(compartida);
    remotasCreadas.remove(compartida.remoteId);

    await expectLater(
      api.obtenerHuella(compartida.remoteId!),
      throwsA(errorDelServidor(404, 'No existe la huella ${compartida.remoteId}')),
    );
    final foto = await cliente.get(Uri.parse(enServidor.fotoUrl!));
    expect(foto.statusCode, 404);

    // Si se intenta otra vez (ya no existe: 404) cuenta como borrada.
    expect(await sync.eliminarDelServidor(compartida), isTrue);
    final lineas = await bitacora.leer();
    expect(lineas[0], contains('| BORRAR | ${compartida.uuid} |'));
    expect(lineas[0], contains('OK ya no existía en el servidor'));
    expect(lineas[1], contains('OK id remoto ${compartida.remoteId}'));
  });

  test('servidor apagado: mensaje claro, queda pendiente y tras 3 fallos pasa a "error" (RN06)', () async {
    preferencias.url = 'http://127.0.0.1:${await puertoSinServidor()}';
    final entrada = await diario.guardar(entradaDePrueba(titulo: 'Sin conexión', compartida: true));

    const esperados = [EstadoSync.pendiente, EstadoSync.pendiente, EstadoSync.error];
    for (var i = 0; i < esperados.length; i++) {
      final reloj = Stopwatch()..start();
      await expectLater(
        sync.compartir(entrada),
        throwsA(errorDelServidor(
            null, 'No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.')),
      );
      expect(reloj.elapsed, lessThan(const Duration(seconds: 10)));
      final guardada = (await diario.obtenerPorId(entrada.id!))!;
      expect(guardada.estadoSync, esperados[i]);
      expect(guardada.intentosSync, i + 1);
    }

    final lineas = await bitacora.leer(); // la más reciente primero
    expect(lineas[0], contains('| ENVIAR | ${entrada.uuid} | «Sin conexión» | ERROR intento 3 de 3: No hay conexión'));
    expect(lineas[1], contains('PENDIENTE intento 2 de 3'));
    expect(lineas[2], contains('PENDIENTE intento 1 de 3'));

    // RN07 sin servidor: una entrada que sí llegó al servidor (id remoto 1 en
    // la base) no se puede borrar allá; devuelve false y lo anota.
    // (eliminarDelServidor lee el id remoto de la base, no del objeto.)
    final yaEnviada = await diario.guardar(entradaDePrueba(
        titulo: 'Ya enviada', compartida: true, estadoSync: EstadoSync.sincronizada, remoteId: 1));
    expect(await sync.eliminarDelServidor(yaEnviada), isFalse);
    expect((await bitacora.leer()).first, contains('| BORRAR | ${yaEnviada.uuid} |'));
    expect((await bitacora.leer()).first, contains('ERROR No hay conexión'));

    // El reenvío automático no toca las que están en "error"...
    expect((await sync.reintentarPendientes()).huboEnvios, isFalse);
    // ...el botón "Reintentar envíos" sí, y con el servidor de vuelta se envía.
    preferencias.url = urlBackend;
    final resumen = await sync.reintentarPendientes(incluirErrores: true);
    expect(resumen.enviadas, 1);
    final enviada = (await diario.obtenerPorId(entrada.id!))!;
    remotasCreadas.add(enviada.remoteId!);
    expect(enviada.estadoSync, EstadoSync.sincronizada);
    expect(enviada.intentosSync, 0);
  });

  test('RNF04: si el servidor no contesta, la llamada se corta y avisa; la entrada queda pendiente', () async {
    // En la app el límite es de 10 s; aquí se usan 2 s para no esperar tanto.
    expect(ApiServiceHttp(cliente, preferencias).tiempoEspera, const Duration(seconds: 10));

    // Servidor que acepta la conexión y nunca responde.
    final mudo = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    mudo.listen((_) {});
    final clienteMudo = http.Client();
    addTearDown(() async {
      clienteMudo.close();
      await mudo.close(force: true);
    });
    final prefsMudo = PreferenciasFalsas(
        url: 'http://127.0.0.1:${mudo.port}', aliasGuardado: aliasPrueba, id: preferencias.id);
    final apiLenta = ApiServiceHttp(clienteMudo, prefsMudo, tiempoEspera: const Duration(seconds: 2));

    final reloj = Stopwatch()..start();
    await expectLater(
      apiLenta.salud(),
      throwsA(errorDelServidor(null, 'El servidor tardó más de 2 s en responder.')),
    );
    expect(reloj.elapsed, lessThan(const Duration(seconds: 4)));

    final syncLento = SyncServiceApi(diario, apiLenta, prefsMudo, bitacora, media);
    final entrada = await diario.guardar(entradaDePrueba(titulo: 'Servidor lento', compartida: true));
    await expectLater(syncLento.compartir(entrada), throwsA(errorDelServidor(null, contains('tardó'))));
    final guardada = (await diario.obtenerPorId(entrada.id!))!;
    expect(guardada.estadoSync, EstadoSync.pendiente);
    expect(guardada.intentosSync, 1);
    await diario.eliminar(guardada);
  });

  test('https:// para el backend (sólo habla HTTP): mensaje claro, cuenta el intento y '
      'queda en la bitácora (RN06, RF12)', () async {
    preferencias.url = urlBackend.replaceFirst('http://', 'https://');
    addTearDown(() => preferencias.url = urlBackend);
    final entrada = await diario.guardar(entradaDePrueba(titulo: 'Con https', compartida: true));

    await expectLater(
      sync.compartir(entrada),
      throwsA(errorDelServidor(null, contains('usa http://'))),
    );
    final guardada = (await diario.obtenerPorId(entrada.id!))!;
    expect(guardada.estadoSync, EstadoSync.pendiente);
    expect(guardada.intentosSync, 1);
    expect((await bitacora.leer()).first,
        contains('PENDIENTE intento 1 de 3: No se pudo hacer una conexión segura'));

    // Con la URL corregida en Ajustes, el reenvío sí funciona.
    preferencias.url = urlBackend;
    final enviada = await sync.compartir(guardada);
    remotasCreadas.add(enviada.remoteId!);
    expect(enviada.estadoSync, EstadoSync.sincronizada);
  });

  test('409: si la huella ya está en el servidor con otro alias, pasa a "error" de inmediato',
      () async {
    final entrada = await diario.guardar(entradaDePrueba(titulo: 'Alias anterior', compartida: true));
    final enviada = await sync.compartir(entrada);
    remotasCreadas.add(enviada.remoteId!);
    // Como si la subida de la foto se hubiera cortado: vuelve a "pendiente"...
    await diario.actualizarSync(entrada.id!, estado: EstadoSync.pendiente, intentos: 0);
    // ...y el usuario cambia su alias en Ajustes (en el servidor es otro usuario).
    final idOriginal = preferencias.id;
    final aliasOriginal = preferencias.aliasGuardado;
    preferencias
      ..aliasGuardado = aliasIntruso
      ..id = null;
    addTearDown(() => preferencias
      ..aliasGuardado = aliasOriginal
      ..id = idOriginal);

    await expectLater(
      sync.compartir(entrada),
      throwsA(errorDelServidor(409, contains('vuelve a ponerlo en Ajustes'))),
    );
    final guardada = (await diario.obtenerPorId(entrada.id!))!;
    expect(guardada.estadoSync, EstadoSync.error); // Sin gastar 3 intentos inútiles.
    expect(guardada.intentosSync, 1);
  });

  test('RN01: un título de 2 emojis lo rechazan igual la app y el servidor', () async {
    expect(validarTitulo('😄😄'), isNotNull);
    await expectLater(
      api.registrarHuella(entradaDePrueba(titulo: '😄😄', compartida: true), preferencias.id!),
      throwsA(errorDelServidor(422, contains('titulo'))),
    );
    // Y uno de 3 emojis lo aceptan los dos.
    expect(validarTitulo('😄😄😄'), isNull);
    final huella =
        await api.registrarHuella(entradaDePrueba(titulo: '😄😄😄', compartida: true), preferencias.id!);
    remotasCreadas.add(huella.id);
  });
}

// ---------------------------------------------------------------------------
// Ayudantes
// ---------------------------------------------------------------------------

/// Espera una [ServidorException] con ese código HTTP (null = sin respuesta) y
/// ese mensaje (el "detalle" que se muestra al usuario).
Matcher errorDelServidor(int? codigo, Object mensaje) => isA<ServidorException>()
    .having((e) => e.codigoHttp, 'codigoHttp', codigo)
    .having((e) => e.mensaje, 'mensaje', mensaje);

/// JPEG de 4000x3000 con degradado y "ruido" para que pese varios MB, como
/// una foto de cámara. Se llama dentro de Isolate.run porque tarda.
Uint8List fotoGrandeJpeg() {
  final imagen = img.Image(width: 4000, height: 3000);
  final azar = Random(7);
  for (final pixel in imagen) {
    final ruido = azar.nextInt(80);
    pixel
      ..r = min(255, pixel.x * 200 ~/ 4000 + ruido)
      ..g = min(255, pixel.y * 200 ~/ 3000 + ruido)
      ..b = min(255, 100 + ruido);
  }
  return img.encodeJpg(imagen, quality: 95);
}

/// Un puerto de la Mac en el que no escucha nadie (simula el servidor apagado).
Future<int> puertoSinServidor() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final puerto = socket.port;
  await socket.close();
  return puerto;
}

/// ApiService real que además cuenta cuántas huellas y fotos se enviaron.
class ApiQueCuenta implements ApiService {
  ApiQueCuenta(this._real);

  final ApiService _real;
  int huellasEnviadas = 0;
  int fotosSubidas = 0;

  @override
  Future<SaludServidor> salud({String? url}) => _real.salud(url: url);

  @override
  Future<({int id, String alias})> registrarUsuario(String alias) => _real.registrarUsuario(alias);

  @override
  Future<HuellaCompartida> registrarHuella(EntradaDiario entrada, int usuarioId) async {
    final huella = await _real.registrarHuella(entrada, usuarioId);
    huellasEnviadas++;
    return huella;
  }

  @override
  Future<HuellaCompartida> subirFoto(int remoteId, File foto, int usuarioId) async {
    final huella = await _real.subirFoto(remoteId, foto, usuarioId);
    fotosSubidas++;
    return huella;
  }

  @override
  Future<PaginaHuellas> listarHuellas({
    int limite = 20,
    int desplazamiento = 0,
    EstadoAnimo? animo,
    int? usuarioId,
  }) =>
      _real.listarHuellas(
          limite: limite, desplazamiento: desplazamiento, animo: animo, usuarioId: usuarioId);

  @override
  Future<HuellaCompartida> obtenerHuella(int id) => _real.obtenerHuella(id);

  @override
  Future<void> borrarHuella(int id, int usuarioId) => _real.borrarHuella(id, usuarioId);
}
