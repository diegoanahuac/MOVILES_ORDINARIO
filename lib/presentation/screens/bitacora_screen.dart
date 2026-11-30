import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../services/bitacora_service.dart';
import '../widgets/vistas_estado.dart';

/// Bitácora de sincronización (RF12): muestra las líneas del archivo de texto
/// `sync_log.txt`, de la más reciente a la más antigua. Cada línea es un
/// intento de enviar o de borrar una huella en el servidor.
class BitacoraScreen extends StatefulWidget {
  const BitacoraScreen({super.key});

  @override
  State<BitacoraScreen> createState() => _BitacoraScreenState();
}

class _BitacoraScreenState extends State<BitacoraScreen> {
  Future<List<String>>? _carga;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= AppScope.of(context).bitacora.leer();
  }

  /// Vuelve a leer el archivo. El RefreshIndicator espera a que termine.
  Future<void> _recargar() async {
    final carga = AppScope.of(context).bitacora.leer();
    // Bloque con llaves: setState no debe devolver un Future.
    setState(() {
      _carga = carga;
    });
    try {
      await carga;
    } catch (_) {
      // No se hace nada aquí: el FutureBuilder ya muestra el error.
    }
  }

  Future<void> _limpiar() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Limpiar la bitácora?'),
        content: const Text('Se borrarán todas las líneas de sync_log.txt. '
            'Tus entradas y las huellas compartidas no cambian.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Limpiar')),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      await AppScope.of(context).bitacora.limpiar();
      if (!mounted) return;
      mostrarMensaje(context, 'Se limpió la bitácora.');
      _recargar();
    } on AppException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    }
  }

  /// Mantener presionada una línea la copia, por si se quiere reportar un error.
  void _copiar(String linea) {
    Clipboard.setData(ClipboardData(text: linea));
    mostrarMensaje(context, 'Línea copiada.');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      future: _carga,
      builder: (context, snap) {
        final cargando = snap.connectionState != ConnectionState.done;
        final lineas = snap.data ?? const <String>[];
        return Scaffold(
          appBar: AppBar(
            title: const Text('Bitácora'),
            actions: [
              IconButton(
                tooltip: 'Limpiar bitácora',
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: lineas.isEmpty ? null : _limpiar,
              ),
            ],
          ),
          body: _cuerpo(snap, cargando, lineas),
        );
      },
    );
  }

  Widget _cuerpo(AsyncSnapshot<List<String>> snap, bool cargando, List<String> lineas) {
    // Al recargar se siguen viendo las líneas anteriores mientras gira el
    // RefreshIndicator; el indicador central sólo sale la primera vez.
    if (cargando && !snap.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snap.hasError && !cargando) {
      final error = snap.error;
      return VistaError(
        mensaje: error is AppException ? error.mensaje : 'No se pudo leer la bitácora.',
        reintentar: _recargar,
      );
    }
    if (lineas.isEmpty) {
      return RefreshIndicator(
        onRefresh: _recargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 48),
            VistaVacia(
              icono: Icons.receipt_long_outlined,
              titulo: 'La bitácora está vacía',
              detalle: 'Aquí aparecerá una línea por cada intento de enviar o '
                  'borrar una huella en el servidor.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _recargar,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        // Una fila extra al inicio con el resumen del archivo.
        itemCount: lineas.length + 1,
        separatorBuilder: (_, i) => i == 0 ? const SizedBox.shrink() : const Divider(height: 1),
        itemBuilder: (_, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                'sync_log.txt · ${lineas.length} ${lineas.length == 1 ? 'línea' : 'líneas'}, '
                'la más reciente primero',
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              ),
            );
          }
          final linea = lineas[i - 1];
          return _FilaBitacora(linea: linea, alMantener: () => _copiar(linea));
        },
      ),
    );
  }
}

/// Una línea de la bitácora:
/// `AAAA-MM-DD HH:MM:SS | ACCION | uuid | «título» | RESULTADO detalle`.
/// Si la línea no tiene ese formato, se muestra tal cual.
class _FilaBitacora extends StatelessWidget {
  const _FilaBitacora({required this.linea, required this.alMantener});

  final String linea;
  final VoidCallback alMantener;

  @override
  Widget build(BuildContext context) {
    final partes = linea.split(' | ');
    if (partes.length < 5) {
      return ListTile(
        leading: const Icon(Icons.notes),
        title: Text(linea, style: const TextStyle(fontFamily: 'Courier', fontSize: 12)),
        onLongPress: alMantener,
      );
    }
    final fecha = partes[0];
    final accion = partes[1];
    final uuid = partes[2];
    // El título va entre « »; si trae " | " se vuelve a unir.
    final titulo = partes
        .sublist(3, partes.length - 1)
        .join(' | ')
        .replaceAll(RegExp(r'^«|»$'), '');
    // La última parte es "RESULTADO detalle".
    final cierre = partes.last;
    final espacio = cierre.indexOf(' ');
    final resultado = espacio == -1 ? cierre : cierre.substring(0, espacio);
    final detalle = espacio == -1 ? '' : cierre.substring(espacio + 1);

    final (icono, color) = switch (resultado) {
      ResultadoBitacora.ok => (Icons.check_circle_outline, Colors.green.shade700),
      ResultadoBitacora.pendiente => (Icons.schedule, Colors.orange.shade800),
      ResultadoBitacora.error => (Icons.error_outline, Colors.red.shade700),
      _ => (Icons.info_outline, Colors.black54),
    };
    final accionTexto = switch (accion) {
      AccionBitacora.enviar => 'Envío',
      AccionBitacora.borrar => 'Borrado',
      _ => accion,
    };
    final uuidCorto = uuid.length > 8 ? uuid.substring(0, 8) : uuid;

    return ListTile(
      leading: Icon(icono, color: color),
      title: Text('$accionTexto · «$titulo»', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '$resultado${detalle.isEmpty ? '' : ': $detalle'}\n$fecha · $uuidCorto',
        style: const TextStyle(fontSize: 12),
      ),
      isThreeLine: true,
      onLongPress: alMantener,
    );
  }
}
