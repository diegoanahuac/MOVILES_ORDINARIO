// Pantalla de álbumes (RF09): cuadrícula con portada, nombre y número de entradas; se crean y eliminan.

import 'package:flutter/material.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../domain/models/album.dart';
import '../widgets/album_dialogo_nuevo.dart';
import '../widgets/album_tarjeta.dart';
import '../widgets/app_drawer.dart';
import '../widgets/vistas_estado.dart';

class AlbumesScreen extends StatefulWidget {
  const AlbumesScreen({super.key});

  @override
  State<AlbumesScreen> createState() => _AlbumesScreenState();
}

class _AlbumesScreenState extends State<AlbumesScreen> {
  Future<List<AlbumResumen>>? _carga;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= AppScope.of(context).albumes.obtenerResumenes();
  }

  Future<void> _recargar() async {
    final carga = AppScope.of(context).albumes.obtenerResumenes();
    setState(() {
      _carga = carga;
    });
    try {
      await carga;
    } catch (_) {
    }
  }

  Future<void> _crear() async {
    final album = await mostrarDialogoNuevoAlbum(context);
    if (album == null || !mounted) return;
    mostrarMensaje(context, 'Álbum "${album.nombre}" creado');
    _recargar();
  }

  Future<void> _abrir(AlbumResumen resumen) async {
    await Navigator.pushNamed(context, AppRoutes.albumDetalle, arguments: resumen.album.id);
    if (mounted) _recargar();
  }

  Future<void> _eliminar(AlbumResumen resumen) async {
    final nombre = resumen.album.nombre;
    final cantidad = resumen.cantidad;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Eliminar el álbum "$nombre"?'),
        content: Text(switch (cantidad) {
          0 => 'El álbum está vacío.',
          1 => 'Su entrada no se borra: se queda en tu diario como "sin álbum".',
          _ => 'Sus $cantidad entradas no se borran: se quedan en tu diario como "sin álbum".',
        }),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      await AppScope.of(context).albumes.eliminar(resumen.album.id!);
      if (!mounted) return;
      mostrarMensaje(context, 'Álbum "$nombre" eliminado');
      _recargar();
    } on AppException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Álbumes')),
      drawer: const AppDrawer(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _crear,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo álbum'),
      ),
      body: FutureBuilder<List<AlbumResumen>>(
        future: _carga,
        builder: (context, snap) {
          final cargando = snap.connectionState != ConnectionState.done;
          if (cargando && !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError && !cargando) {
            final error = snap.error;
            return VistaError(
              mensaje: error is AppException ? error.mensaje : 'Ocurrió un error inesperado.',
              reintentar: _recargar,
            );
          }
          final resumenes = snap.data!;
          if (resumenes.isEmpty) {
            return VistaVaciaRecargable(
              alRecargar: _recargar,
              icono: Icons.photo_album_outlined,
              titulo: 'Todavía no tienes álbumes',
              detalle: 'Crea uno con "Nuevo álbum" y elígelo al escribir una entrada '
                  'para agrupar tus recuerdos (por ejemplo, "Viaje a Bacalar").',
            );
          }
          return RefreshIndicator(
            onRefresh: _recargar,
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.8,
              ),
              itemCount: resumenes.length,
              itemBuilder: (_, i) => AlbumTarjeta(
                resumen: resumenes[i],
                alTocar: () => _abrir(resumenes[i]),
                alEliminar: () => _eliminar(resumenes[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}
