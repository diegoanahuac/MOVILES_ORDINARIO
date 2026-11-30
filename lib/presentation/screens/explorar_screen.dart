import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/entrada_diario.dart';
import '../../domain/models/huella_compartida.dart';
import '../widgets/app_drawer.dart';
import '../widgets/explorar_widgets.dart';
import '../widgets/vistas_estado.dart';

/// Lo que necesita la pantalla al abrir: la primera página de huellas y el id
/// del usuario de este teléfono (para marcar cuáles son "tuyas").
typedef _PrimeraCarga = ({PaginaHuellas pagina, int? miUsuarioId});

/// Explorar (RF14): huellas que comparten todos los usuarios, consultadas en
/// el servidor con GET /huellas y mostradas en una cuadrícula.
///
/// - La primera página se carga con un FutureBuilder (cargando / error / vacío).
/// - Las siguientes páginas se piden al llegar al final de la cuadrícula
///   (paginación con límite y desplazamiento).
/// - Los chips de arriba filtran por ánimo; deslizar hacia abajo recarga.
class ExplorarScreen extends StatefulWidget {
  const ExplorarScreen({super.key});

  @override
  State<ExplorarScreen> createState() => _ExplorarScreenState();
}

class _ExplorarScreenState extends State<ExplorarScreen> {
  /// Cuántas huellas se piden al servidor en cada página.
  static const _porPagina = 20;

  Future<_PrimeraCarga>? _carga;
  EstadoAnimo? _filtro;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= _cargarPrimeraPagina();
  }

  Future<_PrimeraCarga> _cargarPrimeraPagina() async {
    final deps = AppScope.of(context);
    final miUsuarioId = await deps.preferencias.usuarioId();
    final pagina = await deps.api.listarHuellas(limite: _porPagina, animo: _filtro);
    return (pagina: pagina, miUsuarioId: miUsuarioId);
  }

  /// Pide una página a partir de [desplazamiento] con el filtro actual. La usa
  /// la cuadrícula para cargar más huellas al llegar al final.
  Future<PaginaHuellas> _cargarPagina(int desplazamiento) =>
      AppScope.of(context).api.listarHuellas(
            limite: _porPagina,
            desplazamiento: desplazamiento,
            animo: _filtro,
          );

  /// Vuelve a empezar desde la primera página (al deslizar hacia abajo, al
  /// tocar "Reintentar" o al regresar de un detalle donde se borró algo).
  Future<void> _recargar() async {
    final carga = _cargarPrimeraPagina();
    // Bloque con llaves: setState no debe devolver un Future.
    setState(() {
      _carga = carga;
    });
    try {
      await carga; // El RefreshIndicator gira hasta que termine.
    } catch (_) {
      // No se hace nada aquí: el FutureBuilder ya muestra el error.
    }
  }

  void _cambiarFiltro(EstadoAnimo? animo) {
    if (animo == _filtro) return;
    _filtro = animo;
    _recargar();
  }

  Future<void> _abrir(HuellaCompartida huella) async {
    // Se pasa el id remoto; el detalle devuelve true si se borró la huella.
    final cambio = await Navigator.pushNamed(context, AppRoutes.explorarDetalle,
        arguments: huella.id);
    if (cambio == true && mounted) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explorar'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _recargar,
          ),
        ],
      ),
      drawer: const AppDrawer(),
      body: Column(children: [
        _chipsDeAnimo(),
        Expanded(
          child: FutureBuilder<_PrimeraCarga>(
            // Con otra key, al cambiar el filtro se ve el indicador de carga en
            // lugar de las huellas del filtro anterior.
            key: ValueKey(_filtro),
            future: _carga,
            builder: (context, snap) {
              final cargando = snap.connectionState != ConnectionState.done;
              // Al deslizar para recargar se siguen viendo las huellas anteriores
              // (snap.hasData) mientras gira el RefreshIndicator.
              if (cargando && !snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError && !cargando) {
                return VistaErrorServidor(error: snap.error, reintentar: _recargar);
              }
              final carga = snap.data!;
              if (carga.pagina.huellas.isEmpty) return _vistaVacia();
              return _CuadriculaHuellas(
                // Una página nueva (al recargar) reinicia la cuadrícula.
                key: ObjectKey(carga.pagina),
                primeraPagina: carga.pagina,
                miUsuarioId: carga.miUsuarioId,
                cargarPagina: _cargarPagina,
                alRecargar: _recargar,
                alTocar: _abrir,
              );
            },
          ),
        ),
      ]),
    );
  }

  /// Fila de chips para filtrar por ánimo (el servidor hace el filtro).
  Widget _chipsDeAnimo() {
    Widget chip(EstadoAnimo? animo, String texto) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(texto),
            selected: _filtro == animo,
            onSelected: (_) => _cambiarFiltro(animo),
          ),
        );
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          chip(null, 'Todas'),
          for (final a in EstadoAnimo.values) chip(a, '${a.emoji} ${a.etiqueta}'),
        ],
      ),
    );
  }

  /// Sin huellas. Va dentro de un ListView para poder deslizar y recargar.
  Widget _vistaVacia() => RefreshIndicator(
        onRefresh: _recargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 48),
            VistaVacia(
              icono: Icons.travel_explore,
              titulo: _filtro == null
                  ? 'Nadie ha compartido huellas todavía'
                  : 'No hay huellas con el ánimo "${_filtro!.etiqueta}"',
              detalle: 'Activa "Compartir esta huella" al guardar una entrada para '
                  'que aparezca aquí. Desliza hacia abajo para actualizar.',
            ),
          ],
        ),
      );
}

/// Cuadrícula de huellas con paginación: empieza con la primera página y pide
/// la siguiente cuando faltan pocas huellas por ver.
class _CuadriculaHuellas extends StatefulWidget {
  const _CuadriculaHuellas({
    super.key,
    required this.primeraPagina,
    required this.miUsuarioId,
    required this.cargarPagina,
    required this.alRecargar,
    required this.alTocar,
  });

  final PaginaHuellas primeraPagina;
  final int? miUsuarioId;
  final Future<PaginaHuellas> Function(int desplazamiento) cargarPagina;
  final Future<void> Function() alRecargar;
  final void Function(HuellaCompartida huella) alTocar;

  @override
  State<_CuadriculaHuellas> createState() => _CuadriculaHuellasState();
}

class _CuadriculaHuellasState extends State<_CuadriculaHuellas> {
  late final List<HuellaCompartida> _huellas = [...widget.primeraPagina.huellas];

  /// Desde qué posición se pide la siguiente página.
  late int _desplazamiento =
      widget.primeraPagina.desplazamiento + widget.primeraPagina.huellas.length;
  late int _total = widget.primeraPagina.total;
  late bool _hayMas = widget.primeraPagina.hayMas;

  bool _cargando = false;
  String? _error;

  Future<void> _cargarMas() async {
    if (_cargando || !_hayMas) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final pagina = await widget.cargarPagina(_desplazamiento);
      if (!mounted) return;
      setState(() {
        // Si alguien compartió algo mientras tanto, la lista del servidor se
        // recorre y una huella podría llegar repetida: se omiten las que ya están.
        final yaEstan = {for (final h in _huellas) h.id};
        _huellas.addAll(pagina.huellas.where((h) => !yaEstan.contains(h.id)));
        _desplazamiento += pagina.huellas.length;
        _total = pagina.total;
        // Una página vacía también indica el final (por si se borraron huellas).
        _hayMas = pagina.huellas.isNotEmpty && pagina.hayMas;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Se llama cada vez que la cuadrícula se desplaza.
  bool _alDesplazar(ScrollNotification aviso) {
    // Faltan menos de 600 px para el final: se pide la siguiente página. Si la
    // última vez falló, se espera a que el usuario toque "Reintentar".
    if (aviso.metrics.extentAfter < 600 && _error == null) _cargarMas();
    return false; // Deja pasar el aviso (lo usa el RefreshIndicator).
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: widget.alRecargar,
      child: NotificationListener<ScrollNotification>(
        onNotification: _alDesplazar,
        // CustomScrollView con SliverGrid (la versión "sliver" de GridView)
        // para poner debajo de la cuadrícula el estado de la paginación.
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              sliver: SliverGrid.builder(
                // Columnas de máximo 220 px: 2 en el iPhone, más en el iPad.
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.75,
                ),
                itemCount: _huellas.length,
                itemBuilder: (_, i) => _TarjetaHuella(
                  huella: _huellas[i],
                  esMia: _huellas[i].usuarioId == widget.miUsuarioId,
                  alTocar: () => widget.alTocar(_huellas[i]),
                ),
              ),
            ),
            SliverToBoxAdapter(child: SafeArea(top: false, child: _pie())),
          ],
        ),
      ),
    );
  }

  /// Debajo de la cuadrícula: cargando, error con "Reintentar", botón para
  /// cargar más o aviso de que ya no hay más.
  Widget _pie() {
    if (_cargando) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(children: [
          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: Colors.red.shade700)),
          TextButton.icon(
            onPressed: _cargarMas,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ]),
      );
    }
    if (_hayMas) {
      // Normalmente la página se pide sola antes de llegar aquí; el botón es
      // por si la cuadrícula no alcanza a llenar la pantalla.
      return Center(
        child: TextButton(onPressed: _cargarMas, child: const Text('Cargar más huellas')),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Text(
        _total == 1 ? 'Es la única huella' : 'Son todas las huellas ($_total)',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black45),
      ),
    );
  }
}

/// Una huella en la cuadrícula: foto (o el emoji del ánimo), título, alias,
/// calificación y fecha.
class _TarjetaHuella extends StatelessWidget {
  const _TarjetaHuella({required this.huella, required this.esMia, required this.alTocar});

  final HuellaCompartida huella;
  final bool esMia;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final fecha = DateFormat("d 'de' MMM y", 'es_MX').format(huella.fecha);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                if (huella.tieneFoto)
                  FotoRemota(url: huella.fotoUrl, anchoEnMemoria: 400)
                else
                  SinFotoAnimo(animo: huella.animo),
                if (huella.tieneFoto)
                  Positioned(top: 6, left: 6, child: _Globo(texto: huella.animo.emoji)),
                if (esMia)
                  const Positioned(top: 6, right: 6, child: _Globo(texto: 'Tuya', resaltado: true)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  huella.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Row(children: [
                  Expanded(
                    child: Text(
                      '@${huella.alias}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),
                  const Icon(Icons.star_rounded, size: 16, color: Colors.amber),
                  Text('${huella.calificacion}', style: const TextStyle(fontSize: 12)),
                ]),
                Text(fecha, style: const TextStyle(fontSize: 11, color: Colors.black45)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Etiqueta pequeña y redondeada que va encima de la foto.
class _Globo extends StatelessWidget {
  const _Globo({required this.texto, this.resaltado = false});

  final String texto;
  final bool resaltado;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: resaltado ? AppTheme.terracota : Colors.white.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(
            texto,
            style: TextStyle(
              fontSize: resaltado ? 11 : 14,
              fontWeight: FontWeight.w600,
              color: resaltado ? Colors.white : AppTheme.tinta,
            ),
          ),
        ),
      );
}
