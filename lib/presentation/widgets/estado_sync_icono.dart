import 'package:flutter/material.dart';

import '../../domain/models/entrada_diario.dart';

/// Ícono y color sugeridos para cada [EstadoSync]. Viven en la capa de
/// presentación porque el dominio no depende de Flutter.
extension EstadoSyncVisual on EstadoSync {
  IconData get icono => switch (this) {
        EstadoSync.local => Icons.lock_outline,
        EstadoSync.pendiente => Icons.cloud_upload_outlined,
        EstadoSync.sincronizada => Icons.cloud_done_outlined,
        EstadoSync.error => Icons.cloud_off_outlined,
      };

  Color get color => switch (this) {
        EstadoSync.local => Colors.black45,
        EstadoSync.pendiente => Colors.orange.shade700,
        EstadoSync.sincronizada => Colors.green.shade700,
        EstadoSync.error => Colors.red.shade700,
      };
}

/// Ícono pequeño con el estado de envío y su descripción al mantenerlo presionado.
class IconoEstadoSync extends StatelessWidget {
  const IconoEstadoSync({super.key, required this.estado, this.tamano = 16});

  final EstadoSync estado;
  final double tamano;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: estado.etiqueta,
        child: Icon(estado.icono, size: tamano, color: estado.color),
      );
}
