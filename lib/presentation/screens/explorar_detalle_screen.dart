import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/huella_compartida.dart';
import '../../domain/reglas/reglas_negocio.dart';
import '../../domain/repositories/diario_repository.dart';
import '../../services/bitacora_service.dart';
import '../widgets/explorar_widgets.dart';
import '../widgets/mapa_ubicacion.dart';
import '../widgets/vistas_estado.dart';

/// La huella que se consultó en el servidor y el id del usuario de este
/// teléfono (si son iguales, la huella es "tuya" y se puede borrar, RN08).
typedef _Detalle = ({HuellaCompartida huella, int? miUsuarioId});

/// Detalle de una huella del servidor (RF14): foto grande, alias, fecha,
/// ánimo, calificación, texto y mapa con la ubicación aproximada.
///
/// Recibe el id remoto por la ruta con nombre y la consulta con
/// GET /huellas/{id}. Al regresar devuelve true si se borró la huella.
class ExplorarDetalleScreen extends StatefulWidget {
  const ExplorarDetalleScreen({super.key, required this.id});

  /// Id de la huella en el servidor.
  final int id;

  @override
  State<ExplorarDetalleScreen> createState() => _ExplorarDetalleScreenState();
}

class _ExplorarDetalleScreenState extends State<ExplorarDetalleScreen> {
  Future<_Detalle>? _carga;
  bool _borrando = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= _cargar();
  }

  Future<_Detalle> _cargar() async {
    final deps = AppScope.of(context);
    final miUsuarioId = await deps.preferencias.usuarioId();
    final huella = await deps.api.obtenerHuella(widget.id);
    return (huella: huella, miUsuarioId: miUsuarioId);
  }

  /// Botón "Reintentar". La consulta se asigna en un bloque con llaves
  /// (setState no debe devolver un Future) y se espera aquí para que un error
  /// no quede como Future sin manejar: el FutureBuilder lo muestra.
  Future<void> _reintentar() async {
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

  Future<void> _abrirMaps(HuellaCompartida h) async {
    try {
      await AppScope.of(context).ubicacion.abrirEnGoogleMaps(h.latitud!, h.longitud!);
    } on AppException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    }
  }

  /// Borra la huella del servidor después de confirmar. El botón sólo aparece
  /// si la huella es mía; además el servidor revisa que [miUsuarioId] sea el
  /// autor y responde 403 si no lo es (RN08).
  Future<void> _borrar(HuellaCompartida h, int miUsuarioId) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar del servidor?'),
        content: Text('"${h.titulo}" dejará de verse en Explorar para todos. '
            'Si también está en el diario de este teléfono, ahí se conserva como '
            'entrada privada.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Borrar')),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    final deps = AppScope.of(context);
    setState(() => _borrando = true);
    try {
      try {
        await deps.api.borrarHuella(h.id, miUsuarioId); // DELETE /huellas/{id}
      } on ServidorException catch (e) {
        // 404: ya no existía en el servidor; el resultado es el mismo.
        if (e.codigoHttp != 404) rethrow;
      }
      await _anotarEnBitacora(deps.bitacora, h, ResultadoBitacora.ok, 'desde Explorar, id remoto ${h.id}');
      await _dejarPrivadaEnDiario(deps.diario, h);
      if (!mounted) return;
      mostrarMensaje(context, 'Se borró la huella del servidor.');
      Navigator.pop(context, true); // Avisa a Explorar que recargue.
    } on AppException catch (e) {
      await _anotarEnBitacora(deps.bitacora, h, ResultadoBitacora.error, e.mensaje);
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    } finally {
      if (mounted) setState(() => _borrando = false);
    }
  }

  /// Deja constancia del intento en sync_log.txt (RF12). Si no se puede
  /// escribir no pasa nada: la bitácora sólo es informativa.
  Future<void> _anotarEnBitacora(
    BitacoraService bitacora,
    HuellaCompartida h,
    String resultado,
    String detalle,
  ) async {
    try {
      await bitacora.registrar(
        accion: AccionBitacora.borrar,
        uuid: h.uuidCliente,
        titulo: h.titulo,
        resultado: resultado,
        detalle: detalle,
      );
    } on AppException {
      // Informativo: no se interrumpe el borrado.
    }
  }

  /// Si la huella también está en el diario de este teléfono (mismo uuid), la
  /// entrada se marca como privada para que ya no diga "Compartida".
  Future<void> _dejarPrivadaEnDiario(DiarioRepository diario, HuellaCompartida h) async {
    try {
      await diario.dejarDeCompartir(h.uuidCliente);
    } on AppException {
      // No es grave: la huella ya se borró del servidor.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Detalle>(
      future: _carga,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(title: const Text('Huella compartida')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Huella compartida')),
            body: VistaErrorServidor(error: snap.error, reintentar: _reintentar),
          );
        }
        return _contenido(snap.data!);
      },
    );
  }

  Widget _contenido(_Detalle detalle) {
    final h = detalle.huella;
    final miUsuarioId = detalle.miUsuarioId;
    final esMia = miUsuarioId != null && h.usuarioId == miUsuarioId;
    final fecha = DateFormat("EEEE d 'de' MMMM 'de' y, HH:mm", 'es_MX').format(h.fecha);
    final compartida = DateFormat("d 'de' MMMM 'de' y", 'es_MX').format(h.creadoEn);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Huella compartida'),
        actions: [
          // RN08: sólo el autor ve el botón para borrar.
          if (esMia)
            _borrando
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                        dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : IconButton(
                    tooltip: 'Borrar del servidor',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _borrar(h, miUsuarioId),
                  ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          // La foto va arriba y el título debajo, sobre fondo claro: así el
          // texto siempre se lee bien, sea cual sea la foto.
          AspectRatio(
            aspectRatio: 4 / 3,
            child: h.tieneFoto
                ? FotoRemota(url: h.fotoUrl)
                : SinFotoAnimo(animo: h.animo),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.titulo,
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              _autor(h, esMia),
              const SizedBox(height: 6),
              Text(fecha, style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Chip(label: Text('${h.animo.emoji}  ${h.animo.etiqueta}')),
                Chip(
                  avatar: const Icon(Icons.star_rounded, color: Colors.amber),
                  label: Text('Calificación ${h.calificacion} de $calificacionMaxima'),
                ),
              ]),
              const SizedBox(height: 16),
              Text(h.contenido, style: const TextStyle(fontSize: 17, height: 1.5)),
              const SizedBox(height: 24),
              ..._ubicacion(h),
              const SizedBox(height: 20),
              Text('Compartida el $compartida',
                  style: const TextStyle(fontSize: 12, color: Colors.black45)),
            ]),
          ),
        ],
      ),
    );
  }

  /// Alias de quien compartió la huella, con su inicial en un círculo.
  Widget _autor(HuellaCompartida h, bool esMia) {
    final inicial = h.alias.isEmpty ? '?' : h.alias[0].toUpperCase();
    return Row(children: [
      CircleAvatar(
        radius: 14,
        backgroundColor: AppTheme.terracota,
        child: Text(inicial, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: Text('@${h.alias}',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      if (esMia) ...[
        const SizedBox(width: 8),
        const Text('(tú)', style: TextStyle(color: Colors.black54)),
      ],
    ]);
  }

  /// Mapa con la ubicación aproximada y el botón para abrir Google Maps.
  List<Widget> _ubicacion(HuellaCompartida h) {
    if (!h.tieneUbicacion) {
      return const [
        Text('Esta huella no tiene ubicación.', style: TextStyle(color: Colors.black54)),
      ];
    }
    return [
      Text('Ubicación aproximada', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 4),
      const Text(
        'Se comparte redondeada a unos 100 m para cuidar la privacidad de quien la publicó.',
        style: TextStyle(color: Colors.black54, fontSize: 13),
      ),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 220,
          child: MapaUbicacion(
            puntos: [PuntoMapa(LatLng(h.latitud!, h.longitud!))],
            zoom: 14,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        '${h.latitud!.toStringAsFixed(3)}, ${h.longitud!.toStringAsFixed(3)}',
        style: const TextStyle(color: Colors.black54, fontSize: 13),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => _abrirMaps(h),
        icon: const Icon(Icons.map),
        label: const Text('Abrir en Google Maps'),
      ),
    ];
  }
}
