import 'package:flutter/material.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../domain/models/album.dart';
import '../../domain/models/entrada_diario.dart';
import '../../services/sync_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/entrada_card.dart';
import '../widgets/vistas_estado.dart';

/// Lista principal de entradas (RF06), cargadas desde SQLite con un
/// FutureBuilder. Se puede filtrar por ánimo y por álbum.
///
/// También se encarga de enviar al servidor las entradas compartidas (RF13 y
/// RF15): la que se acaba de guardar, las pendientes en silencio (al abrir la
/// app y cada vez que vuelve de segundo plano) y todas las pendientes con el
/// botón "Reintentar envíos".
class ListaEntradasScreen extends StatefulWidget {
  const ListaEntradasScreen({super.key});

  @override
  State<ListaEntradasScreen> createState() => _ListaEntradasScreenState();
}

/// Lo que muestra la pantalla: las entradas (ya filtradas) y cuántas faltan
/// por enviar al servidor. Los álbumes del filtro se guardan en el State.
class _DatosLista {
  const _DatosLista({required this.entradas, required this.porEnviar});

  final List<EntradaDiario> entradas;
  final int porEnviar;
}

class _ListaEntradasScreenState extends State<ListaEntradasScreen>
    with RouteAware, WidgetsBindingObserver {
  Future<_DatosLista>? _carga;
  EstadoAnimo? _filtroAnimo;
  int? _filtroAlbumId;

  /// Últimos álbumes que se leyeron bien. La barra de filtros los sigue
  /// usando aunque una recarga falle (así no se queda sin opciones).
  List<Album> _albumes = const [];

  /// Envíos al servidor en curso (el de la entrada nueva, el reenvío en
  /// silencio o el botón). Mientras haya alguno, el botón "Reintentar
  /// envíos" se cambia por un indicador y no se lanza otro reenvío.
  int _enviosEnCurso = 0;
  bool get _enviando => _enviosEnCurso > 0;

  /// true desde que la app pasa a segundo plano hasta que vuelve.
  bool _estuvoEnSegundoPlano = false;

  @override
  void initState() {
    super.initState();
    // Para enterarse de cuándo la app vuelve de segundo plano.
    WidgetsBinding.instance.addObserver(this);
    // RF15: al abrir la lista se reenvían las pendientes. Se espera al primer
    // cuadro para poder usar el contexto y mostrar avisos.
    WidgetsBinding.instance.addPostFrameCallback((_) => _reenviarEnSilencio());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= _cargar();
    // Se suscribe al observador de rutas para enterarse de cuándo se regresa
    // a esta pantalla (didPopNext).
    final ruta = ModalRoute.of(context);
    if (ruta is PageRoute) AppRoutes.observador.subscribe(this, ruta);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppRoutes.observador.unsubscribe(this);
    super.dispose();
  }

  /// Se regresó a la lista desde otra pantalla (formulario, detalle, Álbumes,
  /// Explorar o Ajustes por el Drawer). Se recarga porque allá pudo cambiar
  /// algo: se borró una entrada o un álbum, se dejó de compartir, etc.
  @override
  void didPopNext() => _recargar();

  /// RF15: cuando la app vuelve de segundo plano (quizá ya con conexión) se
  /// reintentan en silencio los envíos pendientes. Sólo cuenta "paused"
  /// (la app de verdad se fue a segundo plano), no los diálogos del sistema
  /// como Face ID o los permisos, que sólo la pasan a "inactive".
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.paused) {
      _estuvoEnSegundoPlano = true;
    } else if (estado == AppLifecycleState.resumed && _estuvoEnSegundoPlano) {
      _estuvoEnSegundoPlano = false;
      _reenviarEnSilencio();
    }
  }

  // ---------- Carga de datos ----------
  Future<_DatosLista> _cargar() async {
    final deps = AppScope.of(context);
    final albumes = await deps.albumes.obtenerTodos();
    _albumes = albumes;
    // Si el álbum del filtro ya no existe (se borró), se quita el filtro.
    if (_filtroAlbumId != null && !albumes.any((a) => a.id == _filtroAlbumId)) {
      _filtroAlbumId = null;
    }
    // El filtro se aplica en la consulta SQL (WHERE animo = ? AND album_id = ?).
    final entradas = await deps.diario.obtenerTodas(
      animo: _filtroAnimo,
      albumId: _filtroAlbumId,
    );
    final porEnviar = await deps.diario.pendientesDeSincronizar(incluirErrores: true);
    return _DatosLista(entradas: entradas, porEnviar: porEnviar.length);
  }

  /// Vuelve a consultar SQLite. La consulta se crea primero y se asigna en un
  /// bloque con llaves (setState no debe devolver un Future). Después se
  /// espera aquí mismo: así un error nunca queda como "Future sin manejar"
  /// (el FutureBuilder ya lo muestra) y el RefreshIndicator gira hasta que
  /// termine.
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

  // ---------- Navegación ----------
  Future<void> _nueva() async {
    // Al regresar, didPopNext ya recarga la lista con la entrada nueva.
    final guardada = await Navigator.pushNamed(context, AppRoutes.nueva);
    if (guardada is! EntradaDiario || !mounted) return; // El usuario canceló.
    // RF13: si se marcó "Compartir", se envía ya, sin detener al usuario.
    if (guardada.compartida) await _compartir(guardada);
  }

  /// Abre el detalle pasando el id por la ruta con nombre. Al regresar,
  /// didPopNext recarga (en el detalle se pudo borrar o reenviar la entrada).
  void _abrir(EntradaDiario e) =>
      Navigator.pushNamed(context, AppRoutes.detalle, arguments: e.id);

  // ---------- Envío al servidor ----------
  void _empezarEnvio() => setState(() => _enviosEnCurso++);

  /// Termina un envío y vuelve a leer la lista para mostrar el estado nuevo.
  void _terminarEnvio() {
    if (!mounted) return;
    setState(() => _enviosEnCurso--);
    _recargar();
  }

  /// Envía la entrada recién guardada y avisa el resultado.
  Future<void> _compartir(EntradaDiario entrada) async {
    final sync = AppScope.of(context).sync;
    _empezarEnvio();
    try {
      await sync.compartir(entrada);
      if (mounted) mostrarMensaje(context, 'Huella compartida');
    } on AppException catch (e) {
      // La entrada ya está guardada en el teléfono; queda pendiente (RN06).
      // Sin conexión el aviso es corto: el botón "Ajustes" ya dice dónde
      // revisar la URL (el detalle completo queda en la bitácora).
      if (!mounted) return;
      final sinConexion = e is ServidorException && e.sinRespuesta;
      _avisarErrorDeEnvio(sinConexion
          ? 'Sin conexión: se guardó y se enviará después.'
          : 'Se guardó, pero no se pudo compartir: ${e.mensaje}');
    } finally {
      _terminarEnvio();
    }
  }

  /// RF15: reenvía en silencio las pendientes. No toca las que están en
  /// "error"; ésas esperan al botón (RN06).
  Future<void> _reenviarEnSilencio() async {
    // Si ya hay un envío en curso no se lanza otro sobre las mismas entradas.
    if (!mounted || _enviando) return;
    final sync = AppScope.of(context).sync;
    _empezarEnvio();
    ResumenSync? resumen;
    try {
      resumen = await sync.reintentarPendientes();
    } on AppException {
      // Es un intento en silencio: si falla, queda el botón "Reintentar envíos".
    } finally {
      // En finally: pase lo que pase, el botón vuelve a aparecer.
      _terminarEnvio();
    }
    final enviadas = resumen?.enviadas ?? 0;
    if (enviadas > 0 && mounted) {
      mostrarMensaje(context,
          enviadas == 1 ? 'Se envió 1 huella pendiente' : 'Se enviaron $enviadas huellas pendientes');
    }
  }

  /// Botón "Reintentar envíos": manda las pendientes y también las que
  /// quedaron en "error" tras 3 fallos (RN06).
  Future<void> _reintentarEnvios() async {
    final sync = AppScope.of(context).sync;
    _empezarEnvio();
    try {
      final resumen = await sync.reintentarPendientes(incluirErrores: true);
      if (!mounted) return;
      if (resumen.fallidas == 0) {
        mostrarMensaje(context,
            resumen.enviadas == 1 ? 'Se envió 1 huella' : 'Se enviaron ${resumen.enviadas} huellas');
      } else {
        final motivo = resumen.sinConexion ? 'sin conexión con el servidor' : resumen.ultimoError;
        _avisarErrorDeEnvio(resumen.enviadas > 0
            ? 'Se enviaron ${resumen.enviadas}, pero fallaron ${resumen.fallidas}: $motivo'
            : 'No se pudo enviar: $motivo');
      }
    } on AppException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    } finally {
      _terminarEnvio();
    }
  }

  /// Aviso de error de envío con un botón para revisar Ajustes (RNF05): ahí
  /// se corrigen la URL del servidor y el alias.
  void _avisarErrorDeEnvio(String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(texto),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: 'Ajustes',
          textColor: Colors.white,
          onPressed: () => Navigator.pushNamed(context, AppRoutes.ajustes),
        ),
      ));
  }

  // ---------- Interfaz ----------
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DatosLista>(
      future: _carga,
      builder: (context, snap) {
        final datos = snap.data;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Mis entradas'),
            actions: [
              if ((datos?.porEnviar ?? 0) > 0) _botonReintentar(datos!.porEnviar),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: _barraFiltros(_albumes),
            ),
          ),
          drawer: const AppDrawer(),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _nueva,
            icon: const Icon(Icons.edit),
            label: const Text('Nueva entrada'),
          ),
          body: _cuerpo(snap),
        );
      },
    );
  }

  Widget _cuerpo(AsyncSnapshot<_DatosLista> snap) {
    final cargando = snap.connectionState != ConnectionState.done;
    // Mientras recarga se siguen mostrando los datos anteriores (sin
    // parpadeo); si antes hubo un error, se ve el indicador de carga.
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

    final entradas = snap.data!.entradas;
    if (entradas.isEmpty) {
      final hayFiltros = _filtroAnimo != null || _filtroAlbumId != null;
      return VistaVaciaRecargable(
        alRecargar: _recargar,
        icono: hayFiltros ? Icons.filter_alt_off_outlined : Icons.auto_stories_outlined,
        titulo: hayFiltros ? 'No hay entradas con estos filtros' : 'Todavía no escribes nada',
        detalle: hayFiltros
            ? 'Cambia el ánimo o el álbum de arriba para ver otras entradas.'
            : 'Toca "Nueva entrada" para guardar tu día con una foto, tu voz y el lugar donde estás.',
      );
    }
    return RefreshIndicator(
      onRefresh: _recargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: entradas.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) => EntradaCard(
          entrada: entradas[i],
          alTocar: () => _abrir(entradas[i]),
        ),
      ),
    );
  }

  /// Botón de la barra superior con el número de entradas por enviar.
  Widget _botonReintentar(int porEnviar) {
    if (_enviando) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return IconButton(
      tooltip: 'Reintentar envíos',
      onPressed: _reintentarEnvios,
      icon: Badge(
        label: Text('$porEnviar'),
        child: const Icon(Icons.cloud_upload_outlined),
      ),
    );
  }

  /// Filtros por ánimo y por álbum, debajo del título.
  Widget _barraFiltros(List<Album> albumes) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        Expanded(
          child: _Filtro<EstadoAnimo?>(
            icono: Icons.mood_outlined,
            sinFiltro: 'Ánimo: todos',
            valor: _filtroAnimo,
            opciones: {
              null: 'Todos',
              for (final a in EstadoAnimo.values) a: '${a.emoji} ${a.etiqueta}',
            },
            alCambiar: (valor) {
              _filtroAnimo = valor;
              _recargar();
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Filtro<int?>(
            icono: Icons.photo_album_outlined,
            sinFiltro: 'Álbum: todos',
            valor: _filtroAlbumId,
            opciones: {
              null: 'Todos',
              for (final album in albumes) album.id: album.nombre,
            },
            alCambiar: (valor) {
              _filtroAlbumId = valor;
              _recargar();
            },
          ),
        ),
      ]),
    );
  }
}

/// Lista desplegable compacta para un filtro. [opciones] relaciona cada valor
/// con su texto en el menú; el valor null significa "sin filtro". Sin filtro,
/// el botón muestra [sinFiltro] ("Ánimo: todos"), que cabe en medio ancho de
/// un iPhone; con filtro, el botón se resalta y muestra la opción elegida.
class _Filtro<T> extends StatelessWidget {
  const _Filtro({
    required this.icono,
    required this.sinFiltro,
    required this.valor,
    required this.opciones,
    required this.alCambiar,
  });

  final IconData icono;
  final String sinFiltro;
  final T valor;
  final Map<T, String> opciones;
  final ValueChanged<T> alCambiar;

  @override
  Widget build(BuildContext context) {
    final activo = valor != null;
    const estilo = TextStyle(fontSize: 14, color: Colors.black87);
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: activo ? Theme.of(context).colorScheme.secondaryContainer : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(children: [
        Icon(icono, size: 18, color: Colors.black54),
        const SizedBox(width: 6),
        Expanded(
          child: DropdownButton<T>(
            // Si el valor ya no está entre las opciones (por ejemplo, un álbum
            // que se borró), se muestra como "sin filtro" en lugar de fallar.
            value: opciones.containsKey(valor) ? valor : null,
            isExpanded: true,
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(12),
            style: estilo,
            // Lo que se ve en el botón; el menú usa los textos de [opciones].
            selectedItemBuilder: (_) => [
              for (final opcion in opciones.entries)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    opcion.key == null ? sinFiltro : opcion.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: estilo,
                  ),
                ),
            ],
            items: [
              for (final opcion in opciones.entries)
                DropdownMenuItem<T>(
                  value: opcion.key,
                  child: Text(opcion.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (nuevo) => alCambiar(nuevo as T),
          ),
        ),
      ]),
    );
  }
}
