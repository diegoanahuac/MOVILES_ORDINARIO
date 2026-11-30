import 'package:flutter/material.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/entrada_diario.dart';

/// Widgets que comparten las pantallas Explorar y su detalle (RF14).

/// Foto de una huella que vive en el servidor. Usa Image.network con un
/// indicador de avance mientras se descarga y un ícono si no se pudo bajar
/// (sin conexión, URL rota o el archivo ya no existe).
///
/// Nota (RNF04): Image.network no tiene tiempo de espera propio. Si el
/// servidor acepta la conexión pero nunca contesta, el indicador sigue
/// girando; los datos de la huella sí llegan con el límite de 10 s de
/// ApiService, así que la pantalla nunca se queda bloqueada.
class FotoRemota extends StatelessWidget {
  const FotoRemota({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.anchoEnMemoria,
  });

  final String? url;
  final BoxFit fit;

  /// Si se indica, la imagen se decodifica a ese ancho en píxeles. En la
  /// cuadrícula ahorra memoria: no hace falta la foto de 800 px completa.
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
      // Mientras llegan los bytes se muestra el avance de la descarga.
      loadingBuilder: (context, imagen, progreso) {
        if (progreso == null) return imagen; // Ya terminó de cargar.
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
      // Si la descarga falla se muestra un ícono en lugar de un error rojo.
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

/// Lugar de la foto cuando la huella no tiene una: el emoji del ánimo.
class SinFotoAnimo extends StatelessWidget {
  const SinFotoAnimo({super.key, required this.animo});

  final EstadoAnimo animo;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppTheme.fondoFoto,
        child: Center(child: Text(animo.emoji, style: const TextStyle(fontSize: 48))),
      );
}

/// Error al hablar con el servidor, con las dos acciones que pide RNF05:
/// "Reintentar" y "Revisar ajustes" (por si la URL o el Wi-Fi están mal).
class VistaErrorServidor extends StatelessWidget {
  const VistaErrorServidor({super.key, required this.error, required this.reintentar});

  /// El error que atrapó el FutureBuilder (normalmente un [ServidorException]).
  final Object? error;
  final VoidCallback reintentar;

  @override
  Widget build(BuildContext context) {
    final e = error;
    final mensaje = e is AppException ? e.mensaje : 'Ocurrió un error inesperado.';
    // Sin respuesta = no hay red, la URL está mal o tardó más de 10 s.
    // Con respuesta = el servidor contestó, pero con un error.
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

/// Abre Ajustes como si se eligiera en el Drawer: la pila de pantallas queda
/// [lista, ajustes], igual que con el menú lateral.
void abrirAjustes(BuildContext context) {
  Navigator.pushNamedAndRemoveUntil(
    context,
    AppRoutes.ajustes,
    (ruta) => ruta.settings.name == AppRoutes.lista,
  );
}
