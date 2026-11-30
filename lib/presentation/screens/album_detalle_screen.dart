// Detalle de un álbum (RF09): cuadrícula con las fotos de sus entradas; al tocar una se abre la entrada.

import 'package:flutter/material.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../domain/models/album.dart';
import '../../domain/models/entrada_diario.dart';
import '../widgets/foto_entrada.dart';
import '../widgets/vistas_estado.dart';

class AlbumDetalleScreen extends StatefulWidget {
  const AlbumDetalleScreen({super.key, required this.albumId});

  final int albumId;

  @override
  State<AlbumDetalleScreen> createState() => _AlbumDetalleScreenState();
}

class _DatosAlbum {
  const _DatosAlbum({required this.resumen, required this.conFoto});

  final AlbumResumen resumen;
  final List<EntradaDiario> conFoto;
}

class _AlbumDetalleScreenState extends State<AlbumDetalleScreen> {
  Future<_DatosAlbum>? _carga;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= _cargar();
  }

  Future<_DatosAlbum> _cargar() async {
    final deps = AppScope.of(context);
    final resumenes = await deps.albumes.obtenerResumenes();
    final resumen = resumenes.where((r) => r.album.id == widget.albumId).firstOrNull;
    if (resumen == null) throw const AppException('Este álbum ya no existe.');
    final conFoto = await deps.diario.entradasConFotoDeAlbum(widget.albumId);
    return _DatosAlbum(resumen: resumen, conFoto: conFoto);
  }

  Future<void> _recargar() async {
    final carga = _cargar();
    setState(() {
      _carga = carga;
    });
    try {
      await carga;
    } catch (_) {
    }
  }

  Future<void> _abrir(EntradaDiario e) async {
    await Navigator.pushNamed(context, AppRoutes.detalle, arguments: e.id);
    if (mounted) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DatosAlbum>(
      future: _carga,
      builder: (context, snap) {
        final datos = snap.data;
        return Scaffold(
          appBar: AppBar(title: Text(datos?.resumen.album.nombre ?? 'Álbum')),
          body: _cuerpo(snap),
        );
      },
    );
  }

  Widget _cuerpo(AsyncSnapshot<_DatosAlbum> snap) {
    final cargando = snap.connectionState != ConnectionState.done;
    if (cargando && !snap.hasData) return const Center(child: CircularProgressIndicator());
    if (snap.hasError && !cargando) {
      final error = snap.error;
      return VistaError(
        mensaje: error is AppException ? error.mensaje : 'Ocurrió un error inesperado.',
        reintentar: _recargar,
      );
    }
    final datos = snap.data!;

    final cantidad = datos.resumen.cantidad;
    final fotos = datos.conFoto;
    if (fotos.isEmpty) {
      return VistaVaciaRecargable(
        alRecargar: _recargar,
        icono: Icons.photo_library_outlined,
        titulo: 'Este álbum todavía no tiene fotos',
        detalle: cantidad == 0
            ? 'Al escribir una entrada con foto, elige este álbum y aparecerá aquí.'
            : 'Tiene ${cantidad == 1 ? '1 entrada' : '$cantidad entradas'} sin foto. '
                'Las ves en "Mis entradas" filtrando por este álbum.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _encabezado(datos),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _recargar,
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemCount: fotos.length,
              itemBuilder: (_, i) => _FotoDelAlbum(
                entrada: fotos[i],
                alTocar: () => _abrir(fotos[i]),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _encabezado(_DatosAlbum datos) {
    final descripcion = datos.resumen.album.descripcion;
    final cantidad = datos.resumen.cantidad;
    final fotos = datos.conFoto.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (descripcion != null && descripcion.isNotEmpty) ...[
            Text(descripcion, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 4),
          ],
          Text(
            '${fotos == 1 ? '1 foto' : '$fotos fotos'} · '
            '${cantidad == 1 ? '1 entrada' : '$cantidad entradas'} en total',
            style: const TextStyle(color: Colors.black54, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _FotoDelAlbum extends StatelessWidget {
  const _FotoDelAlbum({required this.entrada, required this.alTocar});

  final EntradaDiario entrada;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: entrada.titulo,
      child: GestureDetector(
        onTap: alTocar,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Hero(
            tag: entrada.heroTag,
            child: FotoEntrada(nombre: entrada.foto),
          ),
        ),
      ),
    );
  }
}
