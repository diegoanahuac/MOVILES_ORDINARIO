import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/album.dart';
import '../../domain/models/entrada_diario.dart';
import '../../domain/reglas/reglas_negocio.dart';
import '../widgets/estado_sync_icono.dart';
import '../widgets/foto_entrada.dart';
import '../widgets/mapa_ubicacion.dart';
import '../widgets/vistas_estado.dart';

/// Detalle de una entrada (RF07): foto (Hero), datos (ánimo, calificación,
/// fecha, álbum y etiquetas), estado del envío al servidor, texto, mapa y
/// botón a Google Maps. Desde aquí también se elimina (RF08, RN07).
class DetalleEntradaScreen extends StatefulWidget {
  const DetalleEntradaScreen({super.key, required this.id});

  final int id;

  @override
  State<DetalleEntradaScreen> createState() => _DetalleEntradaScreenState();
}

/// La entrada y el álbum al que pertenece (null si está "sin álbum").
class _DatosDetalle {
  const _DatosDetalle({required this.entrada, this.album});

  final EntradaDiario entrada;
  final Album? album;
}

class _DetalleEntradaScreenState extends State<DetalleEntradaScreen> {
  Future<_DatosDetalle>? _carga;

  /// Texto de la operación en curso ("Enviando…", "Eliminando…") o null.
  String? _ocupado;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= _cargar();
  }

  Future<_DatosDetalle> _cargar() async {
    final deps = AppScope.of(context);
    final entrada = await deps.diario.obtenerPorId(widget.id);
    if (entrada == null) throw const AppException('Esta entrada ya no existe.');
    Album? album;
    if (entrada.albumId != null) {
      final albumes = await deps.albumes.obtenerTodos();
      album = albumes.where((a) => a.id == entrada.albumId).firstOrNull;
    }
    return _DatosDetalle(entrada: entrada, album: album);
  }

  /// Vuelve a leer la entrada. La consulta se asigna en un bloque con llaves
  /// (setState no debe devolver un Future) y se espera aquí para que un error
  /// no quede como Future sin manejar: el FutureBuilder ya lo muestra.
  Future<void> _recargar() async {
    final carga = _cargar();
    setState(() {
      _carga = carga;
    });
    try {
      await carga;
    } catch (_) {
      // No se hace nada aquí: el FutureBuilder muestra el error.
    }
  }

  Future<void> _abrirMaps(EntradaDiario e) async {
    try {
      await AppScope.of(context).ubicacion.abrirEnGoogleMaps(e.latitud!, e.longitud!);
    } on AppException catch (err) {
      if (mounted) mostrarMensaje(context, err.mensaje, error: true);
    }
  }

  /// Botón "Reintentar" del estado de envío (RF15).
  Future<void> _reintentarEnvio(EntradaDiario e) async {
    final sync = AppScope.of(context).sync;
    setState(() => _ocupado = 'Enviando al servidor…');
    try {
      await sync.compartir(e);
      if (mounted) mostrarMensaje(context, 'Huella compartida');
    } on AppException catch (err) {
      if (mounted) mostrarMensaje(context, err.mensaje, error: true);
    } finally {
      if (mounted) {
        setState(() => _ocupado = null);
        _recargar(); // Muestra el estado nuevo (compartida, pendiente o error).
      }
    }
  }

  /// RF08 y RN07: confirma y borra la entrada. Si se compartió, primero
  /// intenta borrarla del servidor; aunque eso falle, se borra del teléfono y
  /// se avisa (el intento queda en la bitácora).
  Future<void> _eliminar(EntradaDiario e) async {
    // Se usa "compartida" y no el id remoto: el envío pudo terminar mientras
    // esta pantalla estaba abierta. SyncService vuelve a revisar la base.
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar esta entrada?'),
        content: Text(e.compartida
            ? 'Se borrarán de tu teléfono el texto, la foto y la ubicación. Si ya '
                'llegó al servidor, también se intentará borrar de ahí. No se puede deshacer.'
            : 'Se borrarán el texto, la foto y la ubicación. No se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    final deps = AppScope.of(context);
    setState(() => _ocupado = 'Eliminando…');
    try {
      // Devuelve true si se borró del servidor o si nunca llegó a él.
      final borradaDelServidor = await deps.sync.eliminarDelServidor(e);
      await deps.diario.eliminar(e);
      if (!mounted) return;
      if (borradaDelServidor) {
        mostrarMensaje(context, 'Entrada eliminada');
      } else {
        mostrarMensaje(
          context,
          'Se borró de tu teléfono, pero no se pudo borrar del servidor. '
          'El intento quedó anotado en la bitácora.',
          error: true,
        );
      }
      // El aviso se sigue viendo en la lista después de regresar.
      Navigator.pop(context, true);
    } on AppException catch (err) {
      if (!mounted) return;
      setState(() => _ocupado = null);
      mostrarMensaje(context, err.mensaje, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DatosDetalle>(
      future: _carga,
      builder: (context, snap) {
        final cargando = snap.connectionState != ConnectionState.done;
        // Al recargar se siguen mostrando los datos anteriores (sin
        // parpadeo); si antes hubo un error, se ve el indicador de carga.
        if (cargando && !snap.hasData) {
          return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError && !cargando) {
          final error = snap.error;
          return Scaffold(
            appBar: AppBar(),
            body: VistaError(
              mensaje: error is AppException ? error.mensaje : 'No se pudo abrir la entrada.',
              reintentar: _recargar,
            ),
          );
        }
        return _contenido(snap.data!);
      },
    );
  }

  Widget _contenido(_DatosDetalle datos) {
    final e = datos.entrada;
    final fecha = DateFormat("EEEE d 'de' MMMM 'de' y, HH:mm", 'es_MX').format(e.fecha);
    return Scaffold(
      body: Stack(children: [
        CustomScrollView(
          slivers: [
            _encabezado(e),
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverList.list(children: [
                _datosDeLaEntrada(e, datos.album),
                const SizedBox(height: 8),
                Text(fecha, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 16),
                _estadoEnvio(e),
                const SizedBox(height: 16),
                Text(e.contenido, style: const TextStyle(fontSize: 17, height: 1.5)),
                const SizedBox(height: 24),
                ..._ubicacion(e),
              ]),
            ),
          ],
        ),
        if (_ocupado != null) _capaProgreso(_ocupado!),
      ]),
    );
  }

  /// Barra superior. Con foto, la barra es oscura y el título va en blanco
  /// sobre un degradado, para que se lea sobre cualquier foto (clara u
  /// oscura) y también cuando la barra se contrae al desplazarse.
  Widget _encabezado(EntradaDiario e) {
    final botonEliminar = IconButton(
      tooltip: 'Eliminar',
      icon: const Icon(Icons.delete_outline),
      onPressed: _ocupado == null ? () => _eliminar(e) : null,
    );
    if (!e.tieneFoto) {
      return SliverAppBar(pinned: true, title: Text(e.titulo), actions: [botonEliminar]);
    }
    return SliverAppBar(
      pinned: true,
      expandedHeight: 320,
      backgroundColor: AppTheme.tinta,
      foregroundColor: Colors.white,
      actions: [botonEliminar],
      flexibleSpace: FlexibleSpaceBar(
        centerTitle: true,
        // Con 1.5 (el valor por omisión) un título de 25 letras ya no cabía.
        expandedTitleScale: 1.3,
        // Deja espacio a los lados para el botón de regresar y el de eliminar.
        titlePadding: const EdgeInsetsDirectional.only(start: 56, end: 56, bottom: 16),
        title: TituloEncabezado(e.titulo),
        background: Stack(
          fit: StackFit.expand,
          children: [
            Hero(tag: e.heroTag, child: FotoEntrada(nombre: e.foto)),
            // Oscurece arriba (íconos) y abajo (título) sin tapar la foto.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black54, Colors.transparent, Colors.transparent, Colors.black87],
                  stops: [0, 0.3, 0.55, 1],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Chips con ánimo, calificación, álbum, dictado y etiquetas.
  Widget _datosDeLaEntrada(EntradaDiario e, Album? album) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          Chip(label: Text('${e.animo.emoji}  ${e.animo.etiqueta}')),
          Chip(
            avatar: const Icon(Icons.star_rounded, color: Colors.amber),
            label: Text('${e.calificacion} de $calificacionMaxima'),
          ),
          if (album != null)
            ActionChip(
              avatar: const Icon(Icons.photo_album_outlined, size: 18),
              label: Text(album.nombre),
              tooltip: 'Ver el álbum',
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.albumDetalle, arguments: album.id),
            ),
          if (e.dictado)
            const Chip(avatar: Icon(Icons.mic, size: 18), label: Text('Dictada')),
        ]),
        if (e.etiquetas.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final etiqueta in e.etiquetas)
              Chip(
                label: Text('#${etiqueta.nombre}'),
                visualDensity: VisualDensity.compact,
                labelStyle: const TextStyle(color: AppTheme.terracota),
              ),
          ]),
        ],
      ],
    );
  }

  /// Si la entrada es privada lo dice; si se comparte, muestra en qué va el
  /// envío y, si está pendiente o con error, el botón "Reintentar".
  Widget _estadoEnvio(EntradaDiario e) {
    if (!e.compartida) {
      return const Row(children: [
        IconoEstadoSync(estado: EstadoSync.local, tamano: 18),
        SizedBox(width: 6),
        Expanded(
          child: Text('Privada: sólo está en tu teléfono.',
              style: TextStyle(color: Colors.black54)),
        ),
      ]);
    }
    final estado = e.estadoSync;
    final detalle = switch (estado) {
      EstadoSync.sincronizada => 'Otras personas pueden verla en Explorar.',
      EstadoSync.pendiente => e.intentosSync == 0
          ? 'Se enviará cuando haya conexión con el servidor.'
          : 'Falló ${e.intentosSync} de $maxIntentosSync intentos; se volverá a intentar.',
      // Tras 3 fallos, o antes si el servidor rechazó los datos (RN06).
      EstadoSync.error => 'No se pudo enviar (${e.intentosSync} '
          '${e.intentosSync == 1 ? 'intento' : 'intentos'}). El motivo está en la '
          'bitácora (Ajustes). Toca Reintentar.',
      EstadoSync.local => 'Sólo está en tu teléfono.',
    };
    return Card(
      child: ListTile(
        leading: IconoEstadoSync(estado: estado, tamano: 28),
        title: Text(estado.etiqueta),
        subtitle: Text(detalle),
        trailing: estado.sePuedeReintentar
            ? FilledButton.tonal(
                onPressed: _ocupado == null ? () => _reintentarEnvio(e) : null,
                child: const Text('Reintentar'),
              )
            : null,
      ),
    );
  }

  List<Widget> _ubicacion(EntradaDiario e) {
    if (!e.tieneUbicacion) {
      return const [
        Text('Esta entrada no tiene ubicación guardada.',
            style: TextStyle(color: Colors.black54)),
      ];
    }
    return [
      Text('Dónde estabas', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 220,
          child: MapaUbicacion(
            puntos: [PuntoMapa(LatLng(e.latitud!, e.longitud!))],
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        '${e.latitud!.toStringAsFixed(5)}, ${e.longitud!.toStringAsFixed(5)}'
        '${e.precision != null ? '  ·  ±${e.precision!.round()} m' : ''}',
        style: const TextStyle(color: Colors.black54, fontSize: 13),
      ),
      if (e.compartida)
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text(
            'Al compartir se envía una ubicación aproximada (unos 100 m).',
            style: TextStyle(color: Colors.black54, fontSize: 13),
          ),
        ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => _abrirMaps(e),
        icon: const Icon(Icons.map),
        label: const Text('Abrir en Google Maps'),
      ),
    ];
  }

  Widget _capaProgreso(String texto) => ColoredBox(
        color: Colors.black26,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(texto),
              ]),
            ),
          ),
        ),
      );
}

/// Título que va sobre la foto. Con la barra abierta usa hasta dos renglones
/// (hay espacio de sobra sobre la foto); al contraerse cabe en uno solo, como
/// cualquier barra superior.
class TituloEncabezado extends StatelessWidget {
  const TituloEncabezado(this.titulo, {super.key});

  final String titulo;

  @override
  Widget build(BuildContext context) {
    // La SliverAppBar publica su altura actual en FlexibleSpaceBarSettings.
    final barra = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final abierta = barra == null || barra.currentExtent > barra.minExtent + 48;
    return Text(
      titulo,
      maxLines: abierta ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
        shadows: [Shadow(blurRadius: 6, color: Colors.black54)],
      ),
    );
  }
}
