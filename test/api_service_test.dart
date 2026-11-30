import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/services/api_service.dart';

import 'helpers/dobles.dart';

/// JSON de una huella tal como lo devuelve el servidor (HuellaSalida).
Map<String, Object?> huellaJson({int id = 12, String? fotoUrl}) => {
      'id': id,
      'uuid_cliente': '6f1c2b3a-1111-4222-8333-444455556666',
      'usuario_id': 7,
      'alias': 'diego',
      'titulo': 'Atardecer en Progreso',
      'contenido': 'Caminamos por el malecón.',
      'fecha': '2026-11-20T18:30:00',
      'latitud': 21.285,
      'longitud': -89.665,
      'animo': 'feliz',
      'calificacion': 9,
      'creado_en': '2026-11-29T10:00:00',
      'foto_url': fotoUrl,
    };

/// Respuesta JSON en UTF-8 (como FastAPI).
http.Response json(Object cuerpo, int codigo) => http.Response.bytes(
    utf8.encode(jsonEncode(cuerpo)), codigo,
    headers: {'content-type': 'application/json'});

void main() {
  late PreferenciasFalsas preferencias;

  setUp(() => preferencias = PreferenciasFalsas(url: 'http://192.168.1.10:8000/'));

  ApiServiceHttp api(MockClientHandler manejador, {Duration? espera}) => ApiServiceHttp(
        MockClient(manejador),
        preferencias,
        tiempoEspera: espera ?? const Duration(seconds: 10),
      );

  group('Respuestas correctas', () {
    test('salud usa la URL de Ajustes sin "/" final', () async {
      late Uri pedida;
      final servicio = api((r) async {
        pedida = r.url;
        return json({'estado': 'ok', 'base_de_datos': 'ok', 'version': '1.0'}, 200);
      });

      final salud = await servicio.salud();
      expect(pedida.toString(), 'http://192.168.1.10:8000/salud');
      expect(salud.todoBien, isTrue);
      expect(salud.version, '1.0');
    });

    test('registrarUsuario manda el alias y devuelve el id', () async {
      final servicio = api((r) async {
        expect(r.method, 'POST');
        expect(jsonDecode(r.body), {'alias': 'diego_99'});
        return json({'id': 7, 'alias': 'diego_99', 'creado_en': '2026-11-29T10:00:00'}, 201);
      });
      final usuario = await servicio.registrarUsuario(' diego_99 ');
      expect(usuario.id, 7);
      expect(usuario.alias, 'diego_99');
    });

    test('registrarHuella manda el cuerpo del contrato y convierte la respuesta', () async {
      late Map<String, dynamic> cuerpo;
      final servicio = api((r) async {
        expect(r.url.path, '/huellas');
        cuerpo = jsonDecode(r.body) as Map<String, dynamic>;
        return json(huellaJson(), 201);
      });
      final entrada = entradaDePrueba(latitud: 21.285, longitud: -89.665, compartida: true);

      final huella = await servicio.registrarHuella(entrada, 7);

      expect(cuerpo['uuid_cliente'], entrada.uuid);
      expect(cuerpo['usuario_id'], 7);
      expect(cuerpo['fecha'], '2026-11-20T18:30:00.000');
      expect(cuerpo['animo'], 'neutral');
      expect(cuerpo['calificacion'], 8);
      expect(cuerpo['latitud'], 21.285);
      expect(huella.id, 12);
      expect(huella.alias, 'diego');
      expect(huella.animo, EstadoAnimo.feliz);
      expect(huella.tieneFoto, isFalse);
    });

    test('listarHuellas manda la paginación y el filtro y decodifica acentos', () async {
      late Uri pedida;
      final servicio = api((r) async {
        pedida = r.url;
        return json({
          'total': 21,
          'limite': 20,
          'desplazamiento': 0,
          'huellas': [huellaJson(fotoUrl: 'http://192.168.1.10:8000/fotos/a.jpg')],
        }, 200);
      });

      final pagina = await servicio.listarHuellas(animo: EstadoAnimo.tranquilo);

      expect(pedida.queryParameters,
          {'limite': '20', 'desplazamiento': '0', 'animo': 'tranquilo'});
      expect(pagina.total, 21);
      expect(pagina.hayMas, isTrue);
      expect(pagina.huellas.single.contenido, 'Caminamos por el malecón.');
      expect(pagina.huellas.single.tieneFoto, isTrue);
    });

    test('subirFoto manda multipart con el campo "archivo"', () async {
      final carpeta = await Directory.systemTemp.createTemp('huellas_api');
      final foto = File('${carpeta.path}/foto.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF]);
      late http.Request recibida;
      final servicio = api((r) async {
        recibida = r;
        return json(huellaJson(fotoUrl: 'http://x/fotos/a.jpg'), 201);
      });

      final huella = await servicio.subirFoto(12, foto, 7);

      expect(recibida.url.path, '/huellas/12/foto');
      expect(recibida.url.queryParameters['usuario_id'], '7');
      expect(recibida.headers['content-type'], startsWith('multipart/form-data'));
      // El cuerpo trae bytes de imagen: se lee como latin1 para buscar el campo.
      expect(latin1.decode(recibida.bodyBytes), contains('name="archivo"'));
      expect(huella.tieneFoto, isTrue);
      await carpeta.delete(recursive: true);
    });

    test('borrarHuella acepta 204 sin cuerpo', () async {
      final servicio = api((r) async {
        expect(r.method, 'DELETE');
        expect(r.url.queryParameters['usuario_id'], '7');
        return http.Response('', 204);
      });
      await servicio.borrarHuella(12, 7);
    });
  });

  group('Errores traducidos a AppException', () {
    test('4xx muestra el "detalle" del servidor y guarda el código', () async {
      final servicio = api((r) async =>
          json({'detalle': 'Sólo el autor puede borrar esta huella'}, 403));

      await expectLater(
        servicio.borrarHuella(12, 8),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', 'Sólo el autor puede borrar esta huella')
            .having((e) => e.codigoHttp, 'codigoHttp', 403)),
      );
    });

    test('422 también usa el detalle', () async {
      final servicio = api((r) async => json({
            'detalle': 'Datos no válidos: titulo debe tener al menos 3 caracteres',
            'errores': [
              {'campo': 'titulo', 'mensaje': 'debe tener al menos 3 caracteres'},
            ],
          }, 422));
      await expectLater(
        servicio.registrarHuella(entradaDePrueba(compartida: true), 7),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', contains('al menos 3'))),
      );
    });

    test('5xx sin JSON da un mensaje genérico con el código', () async {
      final servicio = api((r) async => http.Response('Bad gateway', 502));
      await expectLater(
        servicio.salud(),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', contains('502'))
            .having((e) => e.codigoHttp, 'codigoHttp', 502)),
      );
    });

    test('tiempo agotado', () async {
      final servicio = api(
        (r) => Completer<http.Response>().future, // nunca responde
        espera: const Duration(milliseconds: 50),
      );
      await expectLater(
        servicio.salud(),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', contains('tardó'))
            .having((e) => e.sinRespuesta, 'sinRespuesta', isTrue)),
      );
    });

    test('sin conexión (SocketException o ClientException)', () async {
      final sinRed = api((r) async => throw const SocketException('Connection refused'));
      await expectLater(
        sinRed.salud(),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', contains('No hay conexión'))),
      );

      final clienteFallido = api((r) async => throw http.ClientException('Failed host lookup'));
      await expectLater(
        clienteFallido.listarHuellas(),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', contains('Revisa tu Wi-Fi'))),
      );
    });

    test('HTTPS que falla (TLS) se traduce y explica que se use http://', () async {
      final servicio = api((r) async => throw const HandshakeException('WRONG_VERSION_NUMBER'));
      await expectLater(
        servicio.salud(),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', contains('http://'))
            .having((e) => e.sinRespuesta, 'sinRespuesta', isTrue)),
      );
    });

    test('cualquier otro error de red (IOException) también se traduce', () async {
      final servicio = api((r) async => throw const HttpException('Connection closed'));
      await expectLater(
        servicio.listarHuellas(),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', contains('No hay conexión'))),
      );
    });

    test('caso real: https:// contra un servidor que sólo habla HTTP', () async {
      // Un servidor HTTP de verdad en la Mac (como el backend en el puerto 8010).
      final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      servidor.listen((peticion) => peticion.response
        ..write('{"estado":"ok","base_de_datos":"ok","version":"1.0"}')
        ..close());
      addTearDown(() => servidor.close(force: true));
      final cliente = http.Client();
      addTearDown(cliente.close);
      preferencias.url = 'https://127.0.0.1:${servidor.port}';
      final servicio = ApiServiceHttp(cliente, preferencias,
          tiempoEspera: const Duration(seconds: 5));

      await expectLater(
        servicio.salud(),
        throwsA(isA<ServidorException>()
            .having((e) => e.mensaje, 'mensaje', contains('conexión segura'))),
      );
    });

    test('JSON inválido o con otra forma', () async {
      final roto = api((r) async => http.Response('{no es json', 200));
      await expectLater(roto.salud(), throwsA(isA<ServidorException>()
          .having((e) => e.mensaje, 'mensaje', contains('no es válida'))));

      final otraForma = api((r) async => json({'id': 'doce'}, 200));
      await expectLater(otraForma.obtenerHuella(12), throwsA(isA<ServidorException>()
          .having((e) => e.mensaje, 'mensaje', contains('no es válida'))));
    });

    test('URL mal escrita en Ajustes', () async {
      preferencias.url = '192.168.1.10:8000';
      final servicio = api((r) async => json({}, 200));
      await expectLater(servicio.salud(), throwsA(isA<ServidorException>()
          .having((e) => e.mensaje, 'mensaje', contains('URL'))));
    });
  });
}
