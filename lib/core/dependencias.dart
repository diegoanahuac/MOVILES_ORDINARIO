// Contenedor de dependencias: crea los repositorios y servicios reales y los entrega a las pantallas.

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../data/datasources/diario_database.dart';
import '../data/repositories/album_repository_sqlite.dart';
import '../data/repositories/diario_repository_sqlite.dart';
import '../data/repositories/etiqueta_repository_sqlite.dart';
import '../domain/repositories/album_repository.dart';
import '../domain/repositories/diario_repository.dart';
import '../domain/repositories/etiqueta_repository.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/bitacora_service.dart';
import '../services/export_service.dart';
import '../services/location_service.dart';
import '../services/media_service.dart';
import '../services/preferencias_service.dart';
import '../services/speech_service.dart';
import '../services/sync_service.dart';

class Dependencias {
  final DiarioRepository diario;
  final AlbumRepository albumes;
  final EtiquetaRepository etiquetas;

  final MediaService media;
  final SpeechService voz;
  final LocationService ubicacion;
  final AuthService auth;

  final PreferenciasService preferencias;
  final ApiService api;
  final SyncService sync;
  final BitacoraService bitacora;
  final ExportService exportacion;

  const Dependencias({
    required this.diario,
    required this.albumes,
    required this.etiquetas,
    required this.media,
    required this.voz,
    required this.ubicacion,
    required this.auth,
    required this.preferencias,
    required this.api,
    required this.sync,
    required this.bitacora,
    required this.exportacion,
  });

  factory Dependencias.produccion() {
    final media = MediaServiceImagePicker();
    final baseDeDatos = DiarioDatabase();
    final diario = DiarioRepositorySqlite(baseDeDatos, media);
    final preferencias = PreferenciasServiceLocal();
    final api = ApiServiceHttp(http.Client(), preferencias);
    final bitacora = BitacoraServiceArchivo();
    return Dependencias(
      diario: diario,
      albumes: AlbumRepositorySqlite(baseDeDatos),
      etiquetas: EtiquetaRepositorySqlite(baseDeDatos),
      media: media,
      voz: SpeechServiceNativo(),
      ubicacion: LocationServiceGeolocator(),
      auth: AuthServiceLocal(),
      preferencias: preferencias,
      api: api,
      sync: SyncServiceApi(diario, api, preferencias, bitacora, media),
      bitacora: bitacora,
      exportacion: ExportServiceArchivos(),
    );
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.dependencias, required super.child});

  final Dependencias dependencias;

  static Dependencias of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope no encontrado en el árbol de widgets');
    return scope!.dependencias;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      dependencias != oldWidget.dependencias;
}
