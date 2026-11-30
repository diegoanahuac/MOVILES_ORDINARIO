import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/models/album.dart';
import 'foto_entrada.dart';

/// Tarjeta de un álbum en la cuadrícula: portada (la foto más reciente o un
/// ícono), nombre y cuántas entradas tiene. El menú ⋮ y la pulsación larga
/// ofrecen eliminar el álbum.
class AlbumTarjeta extends StatelessWidget {
  const AlbumTarjeta({
    super.key,
    required this.resumen,
    required this.alTocar,
    required this.alEliminar,
  });

  final AlbumResumen resumen;
  final VoidCallback alTocar;
  final VoidCallback alEliminar;

  @override
  Widget build(BuildContext context) {
    final cantidad = resumen.cantidad;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        onLongPress: alEliminar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  resumen.fotoPortada == null
                      ? const _PortadaVacia()
                      : FotoEntrada(nombre: resumen.fotoPortada),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: _MenuAlbum(alEliminar: alEliminar),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    resumen.album.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    cantidad == 1 ? '1 entrada' : '$cantidad entradas',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Botón ⋮ sobre la portada, con fondo para que se vea sobre cualquier foto.
class _MenuAlbum extends StatelessWidget {
  const _MenuAlbum({required this.alEliminar});

  final VoidCallback alEliminar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black38,
      shape: const CircleBorder(),
      child: PopupMenuButton<String>(
        tooltip: 'Opciones del álbum',
        icon: const Icon(Icons.more_vert, color: Colors.white, size: 20),
        onSelected: (_) => alEliminar(),
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'eliminar',
            child: ListTile(
              leading: Icon(Icons.delete_outline),
              title: Text('Eliminar álbum'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }
}

class _PortadaVacia extends StatelessWidget {
  const _PortadaVacia();

  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: AppTheme.fondoFoto,
        child: Center(
          child: Icon(Icons.photo_album_outlined, size: 48, color: Colors.black38),
        ),
      );
}
