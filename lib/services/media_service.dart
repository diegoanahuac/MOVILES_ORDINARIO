// Gadget multimedia: toma fotos con la cámara o la galería y las reduce antes de subirlas.
// ignore_for_file: empty_catches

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

abstract interface class MediaService {
  Future<String?> tomarFoto(OrigenFoto origen);

  Future<File> archivoDe(String nombre);

  Future<void> borrarFoto(String nombre);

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
      if (xfile == null) return null;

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

Uint8List reducirFotoParaServidor(
  Uint8List original, {
  int ladoMaximo = ladoMaximoFotoServidor,
  int bytesMaximos = bytesMaximosFotoServidor,
}) {
  final decodificada = img.decodeImage(original);
  if (decodificada == null) {
    throw const FormatException('Los datos no son una imagen JPEG o PNG');
  }
  var imagen = img.bakeOrientation(decodificada);

  if (imagen.width > ladoMaximo || imagen.height > ladoMaximo) {
    final horizontal = imagen.width >= imagen.height;
    imagen = img.copyResize(
      imagen,
      width: horizontal ? ladoMaximo : null,
      height: horizontal ? null : ladoMaximo,
      interpolation: img.Interpolation.average,
    );
  }

  imagen.exif = img.ExifData();

  var calidad = 85;
  var jpeg = img.encodeJpg(imagen, quality: calidad);
  while (jpeg.length > bytesMaximos && calidad > 25) {
    calidad -= 15;
    jpeg = img.encodeJpg(imagen, quality: calidad);
  }
  return jpeg;
}
