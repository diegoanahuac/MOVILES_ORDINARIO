// Widgets de Explorar y su detalle (RF14): foto remota, lugar sin foto y error del servidor con reintento.

import 'package:flutter/material.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/entrada_diario.dart';

class FotoRemota extends StatelessWidget {
  const FotoRemota({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.anchoEnMemoria,
  });

  final String? url;
  final BoxFit fit;

  final int? anchoEnMemoria;

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) {
      return const _SinFoto(icono: Icons.photo_outlined);
    }
    return Image.network(
      url!,
      fit: fit,
      cacheWidth: anchoEnMemoria,
      loadingBuilder: (context, imagen, progreso) {
        if (progreso == null) return imagen;
        final total = progreso.expectedTotalBytes;
        return ColoredBox(
          color: AppTheme.fondoFoto,
          child: Center(
            child: CircularProgressIndicator(
              strokeWidth: 2,
              value: total == null ? null : progreso.cumulativeBytesLoaded / total,
            ),
          ),
        );
      },
      errorBuilder: (_, _, _) => const _SinFoto(icono: Icons.broken_image_outlined),
    );
  }
}

class _SinFoto extends StatelessWidget {
  const _SinFoto({required this.icono});

  final IconData icono;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppTheme.fondoFoto,
        child: Center(child: Icon(icono, size: 40, color: Colors.black38)),
      );
}

class SinFotoAnimo extends StatelessWidget {
  const SinFotoAnimo({super.key, required this.animo});

  final EstadoAnimo animo;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppTheme.fondoFoto,
        child: Center(child: Text(animo.emoji, style: const TextStyle(fontSize: 48))),
      );
}

class VistaErrorServidor extends StatelessWidget {
  const VistaErrorServidor({super.key, required this.error, required this.reintentar});

  final Object? error;
  final VoidCallback reintentar;

  @override
  Widget build(BuildContext context) {
    final e = error;
    final mensaje = e is AppException ? e.mensaje : 'Ocurrió un error inesperado.';
    final sinRespuesta = e is ServidorException && e.sinRespuesta;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(sinRespuesta ? Icons.wifi_off : Icons.cloud_off_outlined,
              size: 56, color: Colors.redAccent),
          const SizedBox(height: 12),
          Text(
            sinRespuesta ? 'No se pudo conectar con el servidor' : 'El servidor respondió con un error',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(mensaje, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: reintentar,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => abrirAjustes(context),
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Revisar ajustes'),
          ),
        ]),
      ),
    );
  }
}

void abrirAjustes(BuildContext context) {
  Navigator.pushNamedAndRemoveUntil(
    context,
    AppRoutes.ajustes,
    (ruta) => ruta.settings.name == AppRoutes.lista,
  );
}
