import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/errors/app_exception.dart';
import '../domain/reglas/reglas_negocio.dart';

enum OrigenFoto { camara, galeria }

/// Gadget multimedia: cámara y galería.
abstract interface class MediaService {
  /// Abre la cámara o la galería y copia la imagen a la carpeta de la app.
  /// Devuelve el nombre del archivo guardado, o null si el usuario canceló.
  Future<String?> tomarFoto(OrigenFoto origen);

  /// Convierte el nombre guardado en un [File] utilizable por la UI.
  Future<File> archivoDe(String nombre);

  Future<void> borrarFoto(String nombre);

  /// Prepara una copia de la foto para subirla al servidor: reducida a 800 px
  /// de lado mayor y en JPEG de máximo 2 MB (RN12). Devuelve un archivo
  /// temporal que se puede borrar después de subirlo.
  Future<File> prepararParaSubir(String nombre);
}

class MediaServiceImagePicker implements MediaService {
  MediaServiceImagePicker({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  Future<Directory> _carpetaFotos() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'fotos'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<String?> tomarFoto(OrigenFoto origen) async {
    try {
      final xfile = await _picker.pickImage(
        source: origen == OrigenFoto.camara ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (xfile == null) return null; // El usuario canceló.

      // La imagen de image_picker vive en una carpeta temporal: se copia a
      // Documentos para que siga existiendo cuando se reabra la app.
      final destino = await _carpetaFotos();
      final nombre =
          'foto_${DateTime.now().millisecondsSinceEpoch}${p.extension(xfile.path)}';
      await File(xfile.path).copy(p.join(destino.path, nombre));
      return nombre;
    } on PlatformException catch (e) {
      if (e.code.contains('access_denied')) {
        throw PermisoDenegadoException(
            origen == OrigenFoto.camara
                ? 'Permite el acceso a la cámara en Ajustes > Huellas.'
                : 'Permite el acceso a tus fotos en Ajustes > Huellas.',
            e);
      }
      throw AppException(
          origen == OrigenFoto.camara
              ? 'No se pudo usar la cámara en este dispositivo.'
              : 'No se pudo abrir la galería.',
          e);
    } on FileSystemException catch (e) {
      throw AppException('No se pudo guardar la foto.', e);
    }
  }

  @override
  Future<File> archivoDe(String nombre) async =>
      File(p.join((await _carpetaFotos()).path, nombre));

  @override
  Future<void> borrarFoto(String nombre) async {
    try {
      final f = await archivoDe(nombre);
      if (await f.exists()) await f.delete();
    } on FileSystemException {
      // Si la foto ya no existe no es un error para el usuario.
    }
  }

  @override
  Future<File> prepararParaSubir(String nombre) async {
    try {
      final original = await archivoDe(nombre);
      if (!await original.exists()) {
        throw const AppException('No se encontró la foto de esta entrada en el teléfono.');
      }
      final bytes = await original.readAsBytes();
      // Reducir una foto tarda: se hace en otro Isolate (otro hilo) para que la
      // interfaz no se congele mientras tanto.
      final reducida = await Isolate.run(() => reducirFotoParaServidor(bytes));
      final temporal = await getTemporaryDirectory();
      final destino = File(p.join(temporal.path, 'subir_${p.basenameWithoutExtension(nombre)}.jpg'));
      return await destino.writeAsBytes(reducida, flush: true);
    } on AppException {
      rethrow;
    } on FileSystemException catch (e) {
      throw AppException('No se pudo preparar la foto para enviarla.', e);
    } on FormatException catch (e) {
      throw AppException('La foto no tiene un formato de imagen válido.', e);
    }
  }
}

/// RN12: reduce la foto a [ladoMaximo] px de lado mayor y la guarda en JPEG,
/// bajando la calidad hasta que pese [bytesMaximos] o menos.
///
/// Es una función pura (sin plugins) para poder ejecutarla en un Isolate y
/// probarla en la Mac. Lanza [FormatException] si los bytes no son una imagen.
Uint8List reducirFotoParaServidor(
  Uint8List original, {
  int ladoMaximo = ladoMaximoFotoServidor,
  int bytesMaximos = bytesMaximosFotoServidor,
}) {
  final decodificada = img.decodeImage(original);
  if (decodificada == null) {
    throw const FormatException('Los datos no son una imagen JPEG o PNG');
  }
  // El iPhone guarda algunas fotos "acostadas" con una etiqueta de orientación:
  // se aplica la rotación antes de reducir.
  var imagen = img.bakeOrientation(decodificada);

  // Sólo se reduce; si ya es pequeña se deja igual.
  if (imagen.width > ladoMaximo || imagen.height > ladoMaximo) {
    final horizontal = imagen.width >= imagen.height;
    imagen = img.copyResize(
      imagen,
      width: horizontal ? ladoMaximo : null,
      height: horizontal ? null : ladoMaximo,
      interpolation: img.Interpolation.average,
    );
  }

  // Se quitan los metadatos EXIF: incluyen las coordenadas GPS exactas.
  imagen.exif = img.ExifData();

  var calidad = 85;
  var jpeg = img.encodeJpg(imagen, quality: calidad);
  while (jpeg.length > bytesMaximos && calidad > 25) {
    calidad -= 15;
    jpeg = img.encodeJpg(imagen, quality: calidad);
  }
  return jpeg;
}
