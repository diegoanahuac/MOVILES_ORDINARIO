// Rutas con nombre de la app: crea cada pantalla, sus transiciones y avisa cuando se vuelve a una.

import 'package:flutter/material.dart';

import '../../presentation/screens/acerca_screen.dart';
import '../../presentation/screens/ajustes_screen.dart';
import '../../presentation/screens/album_detalle_screen.dart';
import '../../presentation/screens/albumes_screen.dart';
import '../../presentation/screens/bitacora_screen.dart';
import '../../presentation/screens/bloqueo_screen.dart';
import '../../presentation/screens/detalle_entrada_screen.dart';
import '../../presentation/screens/explorar_detalle_screen.dart';
import '../../presentation/screens/explorar_screen.dart';
import '../../presentation/screens/lista_entradas_screen.dart';
import '../../presentation/screens/mapa_entradas_screen.dart';
import '../../presentation/screens/nueva_entrada_screen.dart';

abstract final class AppRoutes {
  static const bloqueo = '/';
  static const lista = '/entradas';
  static const detalle = '/entradas/detalle';
  static const nueva = '/entradas/nueva';
  static const mapa = '/mapa';
  static const ajustes = '/ajustes';
  static const acerca = '/acerca';
  static const albumes = '/albumes';
  static const albumDetalle = '/albumes/detalle';
  static const explorar = '/explorar';
  static const explorarDetalle = '/explorar/detalle';
  static const bitacora = '/bitacora';

  static const delDrawer = {lista, albumes, explorar, mapa, ajustes, acerca};

  static final observador = RouteObserver<PageRoute<dynamic>>();

  static Route<dynamic> generar(RouteSettings settings) {
    switch (settings.name) {
      case bloqueo:
        return _fade(settings, const BloqueoScreen());
      case lista:
        return _fade(settings, const ListaEntradasScreen());
      case detalle:
        final id = settings.arguments;
        if (id is! int) return _error(settings, 'Falta el id de la entrada');
        return MaterialPageRoute(
            settings: settings, builder: (_) => DetalleEntradaScreen(id: id));
      case nueva:
        return MaterialPageRoute(
            settings: settings,
            fullscreenDialog: true,
            builder: (_) => const NuevaEntradaScreen());
      case mapa:
        return _fade(settings, const MapaEntradasScreen());
      case ajustes:
        return _fade(settings, const AjustesScreen());
      case acerca:
        return _fade(settings, const AcercaScreen());
      case albumes:
        return _fade(settings, const AlbumesScreen());
      case albumDetalle:
        final albumId = settings.arguments;
        if (albumId is! int) return _error(settings, 'Falta el id del álbum');
        return MaterialPageRoute(
            settings: settings, builder: (_) => AlbumDetalleScreen(albumId: albumId));
      case explorar:
        return _fade(settings, const ExplorarScreen());
      case explorarDetalle:
        final id = settings.arguments;
        if (id is! int) return _error(settings, 'Falta el id de la huella');
        return MaterialPageRoute(
            settings: settings, builder: (_) => ExplorarDetalleScreen(id: id));
      case bitacora:
        return MaterialPageRoute(
            settings: settings, builder: (_) => const BitacoraScreen());
      default:
        return _error(settings, 'Ruta no encontrada: ${settings.name}');
    }
  }

  static PageRouteBuilder<dynamic> _fade(RouteSettings s, Widget w) =>
      PageRouteBuilder(
        settings: s,
        pageBuilder: (_, _, _) => w,
        transitionDuration: const Duration(milliseconds: 280),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      );

  static Route<dynamic> _error(RouteSettings s, String mensaje) =>
      MaterialPageRoute(
        settings: s,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Error')),
          body: Center(child: Text(mensaje)),
        ),
      );

  static void irDesdeDrawer(BuildContext context, String ruta) {
    final actual = ModalRoute.of(context)?.settings.name;
    Navigator.pop(context);
    if (ruta == actual) return;
    if (ruta == lista) {
      Navigator.popUntil(context, (r) => r.settings.name == lista);
    } else if (actual == lista) {
      Navigator.pushNamed(context, ruta);
    } else {
      Navigator.pushReplacementNamed(context, ruta);
    }
  }
}
