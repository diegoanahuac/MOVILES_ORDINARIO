import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/domain/reglas/reglas_negocio.dart';

void main() {
  group('RN01 título y texto', () {
    test('el título lleva de 3 a 60 caracteres sin contar espacios de los extremos', () {
      expect(validarTitulo(null), isNotNull);
      expect(validarTitulo('   '), isNotNull);
      expect(validarTitulo('ab'), contains('al menos 3'));
      expect(validarTitulo('  ab  '), contains('al menos 3'));
      expect(validarTitulo('abc'), isNull);
      expect(validarTitulo('a' * 60), isNull);
      expect(validarTitulo('a' * 61), contains('60'));
    });

    test('cuenta los emojis como un carácter, igual que el servidor', () {
      // '😄😄' mide 4 en UTF-16 (String.length) pero son 2 caracteres: el
      // servidor lo rechaza con 422, así que la app también debe rechazarlo.
      expect(validarTitulo('😄😄'), contains('al menos 3'));
      expect(validarTitulo('a😀'), contains('al menos 3'));
      expect(validarTitulo('😄😄😄'), isNull);
      // 60 emojis caben (el servidor también los acepta); 61 no.
      expect(validarTitulo('😀' * 60), isNull);
      expect(validarTitulo('😀' * 61), contains('60'));
    });

    test('el texto no puede ir vacío', () {
      expect(validarContenido(null), isNotNull);
      expect(validarContenido(' \n '), isNotNull);
      expect(validarContenido('Hoy llovió.'), isNull);
    });
  });

  group('RN02 calificación', () {
    test('acepta enteros de 1 a 10 escritos en el campo', () {
      expect(validarCalificacion('1'), isNull);
      expect(validarCalificacion(' 10 '), isNull);
      expect(validarCalificacion('7'), isNull);
    });

    test('rechaza vacío, decimales, texto y fuera de rango', () {
      expect(validarCalificacion(null), isNotNull);
      expect(validarCalificacion(''), isNotNull);
      expect(validarCalificacion('7.5'), contains('entero'));
      expect(validarCalificacion('siete'), contains('entero'));
      expect(validarCalificacion('0'), contains('del 1 al 10'));
      expect(validarCalificacion('11'), contains('del 1 al 10'));
      expect(validarCalificacion('-3'), contains('del 1 al 10'));
    });

    test('esCalificacionValida revisa el rango', () {
      expect(esCalificacionValida(1), isTrue);
      expect(esCalificacionValida(10), isTrue);
      expect(esCalificacionValida(0), isFalse);
      expect(esCalificacionValida(11), isFalse);
    });
  });

  group('RN03 fecha', () {
    final hoy = DateTime(2026, 11, 29, 9, 0);

    test('acepta hoy (a cualquier hora) y días anteriores', () {
      expect(validarFecha(DateTime(2026, 11, 29, 23, 59), hoy: hoy), isNull);
      expect(validarFecha(DateTime(2025, 1, 1), hoy: hoy), isNull);
    });

    test('rechaza mañana o una fecha vacía', () {
      expect(validarFecha(DateTime(2026, 11, 30), hoy: hoy), contains('posterior'));
      expect(validarFecha(null, hoy: hoy), isNotNull);
    });
  });

  group('RN05 coordenadas', () {
    test('redondea a 3 decimales', () {
      expect(redondearCoordenada(21.04467), 21.045);
      expect(redondearCoordenada(-89.64231), -89.642);
      expect(redondearCoordenada(20.0), 20.0);
      expect(redondearCoordenada(null), isNull);
    });
  });

  group('RN09 alias', () {
    test('de 3 a 20 caracteres: letras (sin acentos), números o guion bajo', () {
      expect(validarAlias('diego_99'), isNull);
      expect(validarAlias('  Abc  '), isNull);
      expect(validarAlias('a' * 20), isNull);
    });

    test('rechaza cortos, largos, espacios, acentos y símbolos', () {
      expect(validarAlias(''), isNotNull);
      expect(validarAlias('ab'), isNotNull);
      expect(validarAlias('a' * 21), isNotNull);
      expect(validarAlias('diego olea'), isNotNull);
      expect(validarAlias('señor'), isNotNull);
      expect(validarAlias('hola!'), isNotNull);
    });
  });

  group('RN10 etiquetas', () {
    test('máximo 5 por entrada', () {
      expect(validarEtiquetas(['a', 'b', 'c', 'd', 'e']), isNull);
      expect(validarEtiquetas(['a', 'b', 'c', 'd', 'e', 'f']), contains('5'));
    });

    test('no se repiten sin distinguir mayúsculas', () {
      expect(validarEtiquetas(['Viaje', 'viaje']), contains('repetida'));
      expect(validarEtiquetas(['Ñandú', 'ñandú ']), contains('repetida'));
      expect(validarEtiquetas(['viaje', 'playa']), isNull);
    });

    test('validarNuevaEtiqueta revisa la nueva contra las que ya tiene la entrada', () {
      expect(validarNuevaEtiqueta('PLAYA', ['playa']), contains('repetida'));
      expect(validarNuevaEtiqueta('  ', []), isNotNull);
      expect(validarNuevaEtiqueta('f', ['a', 'b', 'c', 'd', 'e']), contains('5'));
      expect(validarNuevaEtiqueta('x' * 31, []), contains('30'));
      expect(validarNuevaEtiqueta('familia', ['playa']), isNull);
    });
  });

  group('Validaciones de apoyo', () {
    test('URL del servidor con http o https', () {
      expect(validarUrlServidor('http://127.0.0.1:8000'), isNull);
      expect(validarUrlServidor('https://huellas.example.com'), isNull);
      expect(validarUrlServidor(''), isNotNull);
      expect(validarUrlServidor('127.0.0.1:8000'), isNotNull);
      expect(validarUrlServidor('ftp://servidor'), isNotNull);
      expect(validarUrlServidor('http://'), isNotNull);
    });

    test('nombre del álbum obligatorio y de máximo 40 caracteres', () {
      expect(validarNombreAlbum('Viaje a Bacalar'), isNull);
      expect(validarNombreAlbum('  '), isNotNull);
      expect(validarNombreAlbum('a' * 41), contains('40'));
    });

    test('constantes de las reglas', () {
      expect(maxEtiquetasPorEntrada, 5);
      expect(maxIntentosSync, 3);
      expect(ladoMaximoFotoServidor, 800);
      expect(bytesMaximosFotoServidor, 2 * 1024 * 1024);
    });
  });
}
