// Nueva entrada (RF02): foto, texto o dictado, ánimo, calificación, fecha, álbum, etiquetas y GPS al guardar.
// ignore_for_file: empty_catches

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/album.dart';
import '../../domain/models/entrada_diario.dart';
import '../../domain/reglas/reglas_negocio.dart';
import '../../services/location_service.dart';
import '../../services/media_service.dart';
import '../../services/speech_service.dart';
import '../widgets/album_dialogo_nuevo.dart';
import '../widgets/foto_entrada.dart';
import '../widgets/form_calificacion.dart';
import '../widgets/form_etiquetas.dart';
import '../widgets/form_fecha.dart';
import '../widgets/vistas_estado.dart';

class NuevaEntradaScreen extends StatefulWidget {
  const NuevaEntradaScreen({super.key});

  @override
  State<NuevaEntradaScreen> createState() => _NuevaEntradaScreenState();
}

enum _Paso { editando, ubicando, guardando }

class _NuevaEntradaScreenState extends State<NuevaEntradaScreen> {
  final _form = GlobalKey<FormState>();
  final _titulo = TextEditingController();
  final _contenido = TextEditingController();
  final _calificacion = TextEditingController(text: '$calificacionPorOmision');

  String? _foto;
  EstadoAnimo _animo = EstadoAnimo.neutral;
  DateTime _fecha = DateTime.now();
  bool _escuchando = false;
  bool _usoDictado = false;
  double _nivelVoz = 0;
  _Paso _paso = _Paso.editando;

  bool _revisarAlEscribir = false;

  static const _opcionNuevoAlbum = -1;

  final _campoAlbum = GlobalKey<FormFieldState<int?>>();
  Future<List<Album>>? _cargaAlbumes;

  List<Album> _albumes = [];
  int? _albumId;

  List<String> _etiquetas = [];
  bool _compartir = false;

  bool _sinAlias = false;

  String _textoPrevio = '';

  late SpeechService _voz;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _voz = AppScope.of(context).voz;
    _cargaAlbumes ??= _cargarAlbumes();
  }

  @override
  void dispose() {
    if (_voz.escuchando) _voz.detener();
    _titulo.dispose();
    _contenido.dispose();
    _calificacion.dispose();
    super.dispose();
  }

  Future<void> _elegirFoto(OrigenFoto origen) async {
    final media = AppScope.of(context).media;
    try {
      final nombre = await media.tomarFoto(origen);
      if (nombre == null) return;
      if (_foto != null) await media.borrarFoto(_foto!);
      if (!mounted) return;
      setState(() => _foto = nombre);
    } on AppException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    }
  }

  void _menuFoto() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: const Text('Tomar foto'),
            onTap: () {
              Navigator.pop(ctx);
              _elegirFoto(OrigenFoto.camara);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Elegir de la galería'),
            onTap: () {
              Navigator.pop(ctx);
              _elegirFoto(OrigenFoto.galeria);
            },
          ),
          if (_foto != null)
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Quitar foto'),
              onTap: () {
                Navigator.pop(ctx);
                AppScope.of(context).media.borrarFoto(_foto!);
                setState(() => _foto = null);
              },
            ),
        ]),
      ),
    );
  }

  Future<void> _alternarDictado() async {
    final voz = AppScope.of(context).voz;
    if (_escuchando) {
      await voz.detener();
      if (mounted) setState(() => _escuchando = false);
      return;
    }
    _textoPrevio = _contenido.text.trimRight();
    try {
      await voz.iniciar(
        alTexto: (texto, _) {
          final separador = _textoPrevio.isEmpty ? '' : ' ';
          _contenido.text = '$_textoPrevio$separador$texto';
          _contenido.selection =
              TextSelection.collapsed(offset: _contenido.text.length);
          _usoDictado = true;
        },
        alTerminar: () {
          if (mounted) setState(() => _escuchando = false);
        },
        alNivel: (n) {
          if (mounted) setState(() => _nivelVoz = n);
        },
      );
      if (mounted) setState(() => _escuchando = true);
    } on AppException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    }
  }

  Future<List<Album>> _cargarAlbumes() async {
    final albumes = await AppScope.of(context).albumes.obtenerTodos();
    _albumes = albumes;
    return albumes;
  }

  void _alCambiarAlbum(int? valor) {
    if (valor != _opcionNuevoAlbum) {
      _albumId = valor;
      return;
    }
    _campoAlbum.currentState?.didChange(_albumId);
    _crearAlbum();
  }

  Future<void> _crearAlbum() async {
    final album = await mostrarDialogoNuevoAlbum(context);
    if (!mounted) return;
    if (album != null) {
      setState(() => _albumes = [..._albumes, album]);
    }
    _campoAlbum.currentState?.didChange(album?.id ?? _albumId);
  }

  Future<void> _cambiarCompartir(bool valor) async {
    setState(() => _compartir = valor);
    if (!valor) return;
    try {
      final alias = await AppScope.of(context).preferencias.alias();
      if (mounted) setState(() => _sinAlias = alias == null || alias.trim().isEmpty);
    } on AppException {
    }
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) {
      setState(() => _revisarAlEscribir = true);
      return;
    }
    final deps = AppScope.of(context);
    if (_escuchando) await deps.voz.detener();

    setState(() => _paso = _Paso.ubicando);
    final gps = await _obtenerUbicacion();
    if (!mounted) return;
    if (!gps.seguir) {
      setState(() => _paso = _Paso.editando);
      return;
    }

    setState(() => _paso = _Paso.guardando);
    try {
      final etiquetaIds = await _crearEtiquetas();
      final guardada = await deps.diario.guardar(
        EntradaDiario(
          uuid: const Uuid().v4(),
          titulo: _titulo.text.trim(),
          contenido: _contenido.text.trim(),
          fecha: _fechaConHora(),
          foto: _foto,
          latitud: gps.ubicacion?.latitud,
          longitud: gps.ubicacion?.longitud,
          precision: gps.ubicacion?.precision,
          animo: _animo,
          dictado: _usoDictado,
          calificacion: int.parse(_calificacion.text.trim()),
          albumId: _albumId,
          compartida: _compartir,
          estadoSync: _compartir ? EstadoSync.pendiente : EstadoSync.local,
        ),
        etiquetaIds: etiquetaIds,
      );
      if (mounted) Navigator.pop(context, guardada);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _paso = _Paso.editando);
      mostrarMensaje(context, e.mensaje, error: true);
    }
  }

  Future<({bool seguir, Ubicacion? ubicacion})> _obtenerUbicacion() async {
    try {
      final ubicacion = await AppScope.of(context).ubicacion.obtenerActual();
      return (seguir: true, ubicacion: ubicacion);
    } on AppException catch (e) {
      if (!mounted) return (seguir: false, ubicacion: null);
      final guardarAsi = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Sin ubicación'),
          content: Text('${e.mensaje}\n\n¿Guardar la entrada sin ubicación?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar así')),
          ],
        ),
      );
      return (seguir: guardarAsi == true, ubicacion: null);
    }
  }

  Future<List<int>> _crearEtiquetas() async {
    final repositorio = AppScope.of(context).etiquetas;
    final ids = <int>[];
    for (final nombre in _etiquetas) {
      final etiqueta = await repositorio.crearOObtener(nombre);
      ids.add(etiqueta.id!);
    }
    return ids;
  }

  DateTime _fechaConHora() {
    final ahora = DateTime.now();
    return DateTime(
        _fecha.year, _fecha.month, _fecha.day, ahora.hour, ahora.minute, ahora.second);
  }

  @override
  Widget build(BuildContext context) {
    final ocupado = _paso != _Paso.editando;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nueva entrada'),
        actions: [
          TextButton(
            onPressed: ocupado ? null : _guardar,
            child: const Text('Guardar', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: Stack(children: [
        Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _selectorFoto(),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _titulo,
                  maxLength: tituloMaximo,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Título del día'),
                  autovalidateMode: _modoRevision,
                  validator: validarTitulo,
                ),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _contenido,
                  minLines: 6,
                  maxLines: 14,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: '¿Qué pasó hoy?',
                    alignLabelWithHint: true,
                    helperText: _escuchando
                        ? 'Escuchando… habla con naturalidad'
                        : 'Escribe o toca el micrófono para dictar',
                  ),
                  autovalidateMode: _modoRevision,
                  validator: validarContenido,
                ),
                const SizedBox(height: 12),
                _botonMicrofono(),
                const SizedBox(height: 20),
                _subtitulo('¿Cómo te sentiste?'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final a in EstadoAnimo.values)
                    ChoiceChip(
                      label: Text('${a.emoji} ${a.etiqueta}'),
                      selected: _animo == a,
                      onSelected: (_) => setState(() => _animo = a),
                    ),
                ]),
                const SizedBox(height: 20),
                CampoCalificacion(controller: _calificacion),
                const SizedBox(height: 12),
                CampoFecha(
                  fecha: _fecha,
                  alCambiar: (f) => setState(() => _fecha = f),
                ),
                const SizedBox(height: 12),
                _selectorAlbum(),
                const SizedBox(height: 20),
                CampoEtiquetas(
                  seleccionadas: _etiquetas,
                  alCambiar: (lista) => setState(() => _etiquetas = lista),
                ),
                const SizedBox(height: 12),
                _interruptorCompartir(),
                const SizedBox(height: 12),
                const Row(children: [
                  Icon(Icons.place_outlined, size: 18, color: Colors.black54),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text('Tu ubicación GPS se guarda automáticamente al tocar Guardar.',
                        style: TextStyle(color: Colors.black54)),
                  ),
                ]),
              ],
            ),
          ),
        ),
        if (ocupado) _capaProgreso(),
      ]),
    );
  }

  AutovalidateMode get _modoRevision =>
      _revisarAlEscribir ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled;

  Widget _subtitulo(String texto) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(texto, style: Theme.of(context).textTheme.titleSmall),
      );

  Widget _selectorFoto() => Semantics(
        button: true,
        label: _foto == null ? 'Agregar foto' : 'Cambiar foto',
        child: GestureDetector(
          onTap: _menuFoto,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: _foto == null
                  ? const ColoredBox(
                      color: AppTheme.fondoFoto,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.add_a_photo_outlined, size: 40, color: Colors.black45),
                        SizedBox(height: 8),
                        Text('Agregar foto (cámara o galería)',
                            style: TextStyle(color: Colors.black54)),
                      ]),
                    )
                  : FotoEntrada(nombre: _foto),
            ),
          ),
        ),
      );

  Widget _botonMicrofono() {
    final halo = _escuchando ? (8 + _nivelVoz.clamp(0, 12) * 2).toDouble() : 0.0;
    return Center(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            if (_escuchando)
              BoxShadow(color: Colors.red.withValues(alpha: 0.35), blurRadius: halo, spreadRadius: halo / 2),
          ],
        ),
        child: FloatingActionButton(
          heroTag: 'mic',
          elevation: 2,
          highlightElevation: 4,
          backgroundColor: _escuchando ? Colors.red : null,
          onPressed: _paso == _Paso.editando ? _alternarDictado : null,
          tooltip: _escuchando ? 'Detener dictado' : 'Dictar con el micrófono',
          child: Icon(_escuchando ? Icons.stop : Icons.mic),
        ),
      ),
    );
  }

  Widget _selectorAlbum() {
    return FutureBuilder<List<Album>>(
      future: _cargaAlbumes,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: LinearProgressIndicator(),
          );
        }
        if (snap.hasError) {
          final error = snap.error;
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.error_outline, color: Colors.redAccent),
            title: Text(error is AppException
                ? error.mensaje
                : 'No se pudieron cargar tus álbumes.'),
            trailing: TextButton(
              onPressed: () => setState(() {
                _cargaAlbumes = _cargarAlbumes();
              }),
              child: const Text('Reintentar'),
            ),
          );
        }
        return DropdownButtonFormField<int?>(
          key: _campoAlbum,
          initialValue: _albumId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Álbum',
            prefixIcon: Icon(Icons.photo_album_outlined),
          ),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('Sin álbum')),
            for (final album in _albumes)
              DropdownMenuItem<int?>(
                value: album.id,
                child: Text(album.nombre, overflow: TextOverflow.ellipsis),
              ),
            const DropdownMenuItem<int?>(
              value: _opcionNuevoAlbum,
              child: Row(children: [
                Icon(Icons.add, size: 20),
                SizedBox(width: 8),
                Text('Nuevo álbum…'),
              ]),
            ),
          ],
          onChanged: _alCambiarAlbum,
        );
      },
    );
  }

  Widget _interruptorCompartir() {
    return Card(
      child: Column(children: [
        SwitchListTile(
          value: _compartir,
          onChanged: _cambiarCompartir,
          secondary: const Icon(Icons.public),
          title: const Text('Compartir esta huella'),
          subtitle: const Text(
            'Sólo se envía esta entrada, con tu alias y una ubicación aproximada '
            '(unos 100 m). Las demás se quedan en tu teléfono.',
          ),
        ),
        if (_compartir && _sinAlias)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(children: [
              Icon(Icons.info_outline, size: 18, color: Colors.orange),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Aún no configuras tu alias. Se guardará como pendiente y se '
                  'enviará cuando toques "Guardar y registrar" en Ajustes.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _capaProgreso() => ColoredBox(
        color: Colors.black26,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(_paso == _Paso.ubicando
                    ? 'Obteniendo tu ubicación GPS…'
                    : 'Guardando entrada…'),
              ]),
            ),
          ),
        ),
      );
}
