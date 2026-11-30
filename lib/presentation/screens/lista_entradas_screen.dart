// Lista principal de entradas (RF06) con filtros por ánimo y álbum; envía al servidor las compartidas.
// ignore_for_file: empty_catches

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

class ListaEntradasScreen extends StatefulWidget {
  const ListaEntradasScreen({super.key});

  @override
  State<ListaEntradasScreen> createState() => _ListaEntradasScreenState();
}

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

  List<Album> _albumes = const [];

  int _enviosEnCurso = 0;
  bool get _enviando => _enviosEnCurso > 0;

  bool _estuvoEnSegundoPlano = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reenviarEnSilencio());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= _cargar();
    final ruta = ModalRoute.of(context);
    if (ruta is PageRoute) AppRoutes.observador.subscribe(this, ruta);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppRoutes.observador.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPopNext() => _recargar();

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.paused) {
      _estuvoEnSegundoPlano = true;
    } else if (estado == AppLifecycleState.resumed && _estuvoEnSegundoPlano) {
      _estuvoEnSegundoPlano = false;
      _reenviarEnSilencio();
    }
  }

  Future<_DatosLista> _cargar() async {
    final deps = AppScope.of(context);
    final albumes = await deps.albumes.obtenerTodos();
    _albumes = albumes;
    if (_filtroAlbumId != null && !albumes.any((a) => a.id == _filtroAlbumId)) {
      _filtroAlbumId = null;
    }
    final entradas = await deps.diario.obtenerTodas(
      animo: _filtroAnimo,
      albumId: _filtroAlbumId,
    );
    final porEnviar = await deps.diario.pendientesDeSincronizar(incluirErrores: true);
    return _DatosLista(entradas: entradas, porEnviar: porEnviar.length);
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

  Future<void> _nueva() async {
    final guardada = await Navigator.pushNamed(context, AppRoutes.nueva);
    if (guardada is! EntradaDiario || !mounted) return;
    if (guardada.compartida) await _compartir(guardada);
  }

  void _abrir(EntradaDiario e) =>
      Navigator.pushNamed(context, AppRoutes.detalle, arguments: e.id);

  void _empezarEnvio() => setState(() => _enviosEnCurso++);

  void _terminarEnvio() {
    if (!mounted) return;
    setState(() => _enviosEnCurso--);
    _recargar();
  }

  Future<void> _compartir(EntradaDiario entrada) async {
    final sync = AppScope.of(context).sync;
    _empezarEnvio();
    try {
      await sync.compartir(entrada);
      if (mounted) mostrarMensaje(context, 'Huella compartida');
    } on AppException catch (e) {
      if (!mounted) return;
      final sinConexion = e is ServidorException && e.sinRespuesta;
      _avisarErrorDeEnvio(sinConexion
          ? 'Sin conexión: se guardó y se enviará después.'
          : 'Se guardó, pero no se pudo compartir: ${e.mensaje}');
    } finally {
      _terminarEnvio();
    }
  }

  Future<void> _reenviarEnSilencio() async {
    if (!mounted || _enviando) return;
    final sync = AppScope.of(context).sync;
    _empezarEnvio();
    ResumenSync? resumen;
    try {
      resumen = await sync.reintentarPendientes();
    } on AppException {
    } finally {
      _terminarEnvio();
    }
    final enviadas = resumen?.enviadas ?? 0;
    if (enviadas > 0 && mounted) {
      mostrarMensaje(context,
          enviadas == 1 ? 'Se envió 1 huella pendiente' : 'Se enviaron $enviadas huellas pendientes');
    }
  }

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
            value: opciones.containsKey(valor) ? valor : null,
            isExpanded: true,
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(12),
            style: estilo,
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
