// Explorar (RF14): cuadrícula paginada de las huellas que comparten todos los usuarios, con filtro por ánimo.

import 'dart:math' as math;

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

typedef _PrimeraCarga = ({PaginaHuellas pagina, int? miUsuarioId});

class ExplorarScreen extends StatefulWidget {
  const ExplorarScreen({super.key});

  @override
  State<ExplorarScreen> createState() => _ExplorarScreenState();
}

class _ExplorarScreenState extends State<ExplorarScreen> {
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

  Future<PaginaHuellas> _cargarPagina(int desplazamiento) =>
      AppScope.of(context).api.listarHuellas(
            limite: _porPagina,
            desplazamiento: desplazamiento,
            animo: _filtro,
          );

  Future<void> _recargar() async {
    final carga = _cargarPrimeraPagina();
    setState(() {
      _carga = carga;
    });
    try {
      await carga;
    } catch (_) {
    }
  }

  void _cambiarFiltro(EstadoAnimo? animo) {
    if (animo == _filtro) return;
    _filtro = animo;
    _recargar();
  }

  Future<void> _abrir(HuellaCompartida huella) async {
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
            key: ValueKey(_filtro),
            future: _carga,
            builder: (context, snap) {
              final cargando = snap.connectionState != ConnectionState.done;
              if (cargando && !snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError && !cargando) {
                return VistaErrorServidor(error: snap.error, reintentar: _recargar);
              }
              final carga = snap.data!;
              if (carga.pagina.huellas.isEmpty) return _vistaVacia();
              return _CuadriculaHuellas(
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
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          colors: [Colors.black, Colors.black, Colors.transparent],
          stops: [0, 0.85, 1],
        ).createShader(rect),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 40, 8),
          children: [
            chip(null, 'Todas'),
            for (final a in EstadoAnimo.values) chip(a, '${a.emoji} ${a.etiqueta}'),
          ],
        ),
      ),
    );
  }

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
        final yaEstan = {for (final h in _huellas) h.id};
        _huellas.addAll(pagina.huellas.where((h) => !yaEstan.contains(h.id)));
        _desplazamiento += pagina.huellas.length;
        _total = pagina.total;
        _hayMas = pagina.huellas.isNotEmpty && pagina.hayMas;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  bool _alDesplazar(ScrollNotification aviso) {
    if (aviso.metrics.extentAfter < 600 && _error == null) _cargarMas();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: widget.alRecargar,
      child: NotificationListener<ScrollNotification>(
        onNotification: _alDesplazar,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              sliver: SliverLayoutBuilder(
                builder: (context, restricciones) => SliverGrid.builder(
                  gridDelegate: delegadoCuadriculaHuellas(
                    restricciones.crossAxisExtent,
                    MediaQuery.textScalerOf(context),
                  ),
                  itemCount: _huellas.length,
                  itemBuilder: (_, i) => _TarjetaHuella(
                    huella: _huellas[i],
                    esMia: _huellas[i].usuarioId == widget.miUsuarioId,
                    alTocar: () => widget.alTocar(_huellas[i]),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(child: SafeArea(top: false, child: _pie())),
          ],
        ),
      ),
    );
  }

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

const proporcionFotoHuella = 4 / 3;

SliverGridDelegate delegadoCuadriculaHuellas(double ancho, TextScaler escala) {
  const espacio = 12.0;
  const anchoMaximo = 220.0;
  final columnas = math.max(1, (ancho / (anchoMaximo + espacio)).ceil());
  final anchoCelda = (ancho - espacio * (columnas - 1)) / columnas;
  final altoTexto = 22 +
      escala.scale(14) * 1.25 * 2 +
      math.max(16, escala.scale(12) * 1.4) +
      escala.scale(11) * 1.4 +
      4;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columnas,
    mainAxisSpacing: espacio,
    crossAxisSpacing: espacio,
    mainAxisExtent: anchoCelda / proporcionFotoHuella + altoTexto,
  );
}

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
            AspectRatio(
              aspectRatio: proporcionFotoHuella,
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
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    huella.titulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, height: 1.25),
                  ),
                  const Spacer(),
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
                  Text(fecha,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.black45)),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
