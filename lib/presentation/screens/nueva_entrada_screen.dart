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

/// Formulario de nueva entrada (RF02): foto (cámara/galería), título, texto
/// escrito o dictado, ánimo, calificación del día, fecha, álbum, etiquetas,
/// "Compartir esta huella" y captura del GPS al guardar.
///
/// Al guardar regresa a la lista con la entrada guardada. Si la entrada se
/// comparte, la lista la envía al servidor sin hacer esperar al usuario aquí.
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

  /// Después del primer intento de guardar con errores, el título y el texto
  /// se revisan mientras se escriben: el aviso se quita en cuanto se corrige.
  bool _revisarAlEscribir = false;

  // ---------- Álbum ----------
  /// Valor especial del selector para la opción "Nuevo álbum…".
  static const _opcionNuevoAlbum = -1;

  /// Llave del selector de álbum, para cambiar su valor desde el código.
  final _campoAlbum = GlobalKey<FormFieldState<int?>>();
  Future<List<Album>>? _cargaAlbumes;

  /// Álbumes del selector. Empieza con los de la base y crece si el usuario
  /// crea uno desde aquí.
  List<Album> _albumes = [];
  int? _albumId;

  // ---------- Etiquetas y compartir ----------
  List<String> _etiquetas = [];
  bool _compartir = false;

  /// true si el usuario quiere compartir pero aún no configura su alias.
  bool _sinAlias = false;

  /// Texto que había antes de empezar a dictar; el dictado se agrega al final.
  String _textoPrevio = '';

  /// Referencia guardada para poder detener el micrófono en dispose(), donde
  /// ya no se puede consultar el InheritedWidget.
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

  // ---------- Cámara y galería ----------
  Future<void> _elegirFoto(OrigenFoto origen) async {
    final media = AppScope.of(context).media;
    try {
      final nombre = await media.tomarFoto(origen);
      if (nombre == null) return;
      if (_foto != null) await media.borrarFoto(_foto!); // Reemplaza la anterior.
      if (!mounted) return; // El usuario cerró el formulario mientras tanto.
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

  // ---------- Micrófono y dictado ----------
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

  // ---------- Álbum ----------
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
    // Mientras el diálogo está abierto, el selector sigue mostrando el álbum
    // que estaba elegido (no "Nuevo álbum…"). didChange vuelve a llamar a
    // este método con ese valor.
    _campoAlbum.currentState?.didChange(_albumId);
    _crearAlbum();
  }

  /// "Nuevo álbum…": abre el diálogo y, si se creó, lo deja seleccionado.
  Future<void> _crearAlbum() async {
    final album = await mostrarDialogoNuevoAlbum(context);
    if (!mounted) return;
    if (album != null) {
      setState(() => _albumes = [..._albumes, album]);
    }
    // El selector muestra el álbum nuevo o, si se canceló, el que estaba
    // antes. didChange vuelve a llamar a _alCambiarAlbum con ese valor.
    _campoAlbum.currentState?.didChange(album?.id ?? _albumId);
  }

  // ---------- Compartir ----------
  Future<void> _cambiarCompartir(bool valor) async {
    setState(() => _compartir = valor);
    if (!valor) return;
    // Se revisa si ya hay alias para avisar desde ahora (no impide guardar).
    try {
      final alias = await AppScope.of(context).preferencias.alias();
      if (mounted) setState(() => _sinAlias = alias == null || alias.trim().isEmpty);
    } on AppException {
      // Si no se pueden leer los ajustes, el aviso llegará al intentar enviar.
    }
  }

  // ---------- Guardar (con GPS) ----------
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
          uuid: const Uuid().v4(), // Identificador único para el servidor (RN13).
          titulo: _titulo.text.trim(),
          contenido: _contenido.text.trim(),
          fecha: _fechaConHora(),
          foto: _foto,
          latitud: gps.ubicacion?.latitud,
          longitud: gps.ubicacion?.longitud,
          precision: gps.ubicacion?.precision,
          animo: _animo,
          dictado: _usoDictado,
          calificacion: int.parse(_calificacion.text.trim()), // Ya se validó (RN02).
          albumId: _albumId,
          compartida: _compartir,
          // RN04: sólo las compartidas se envían; quedan "pendientes" hasta
          // que el servidor confirme. Las demás nunca salen del teléfono.
          estadoSync: _compartir ? EstadoSync.pendiente : EstadoSync.local,
        ),
        etiquetaIds: etiquetaIds,
      );
      // Regresa la entrada guardada para que la lista la comparta si hace falta.
      if (mounted) Navigator.pop(context, guardada);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _paso = _Paso.editando);
      mostrarMensaje(context, e.mensaje, error: true);
    }
  }

  /// Pide la ubicación GPS. Si no se puede (sin permiso, sin señal o se
  /// agotaron los 15 s), pregunta si se guarda sin ubicación. [seguir] es
  /// false si el usuario prefirió cancelar.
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

  /// RF10: crea las etiquetas nuevas o reutiliza las que ya existen (RN10) y
  /// devuelve sus ids para guardarlas junto con la entrada.
  Future<List<int>> _crearEtiquetas() async {
    final repositorio = AppScope.of(context).etiquetas;
    final ids = <int>[];
    for (final nombre in _etiquetas) {
      final etiqueta = await repositorio.crearOObtener(nombre);
      ids.add(etiqueta.id!);
    }
    return ids;
  }

  /// El día elegido con la hora actual (si es hoy, queda la hora de ahora).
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
          // SingleChildScrollView (y no ListView) para que todos los campos
          // existan aunque no se vean: así el Form los valida todos al
          // guardar, también los que quedaron fuera de la pantalla.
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
                  validator: validarTitulo, // RN01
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
                  validator: validarContenido, // RN01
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
                CampoCalificacion(controller: _calificacion), // RN02
                const SizedBox(height: 12),
                CampoFecha(
                  fecha: _fecha,
                  alCambiar: (f) => setState(() => _fecha = f), // RN03
                ),
                const SizedBox(height: 12),
                _selectorAlbum(),
                const SizedBox(height: 20),
                CampoEtiquetas(
                  seleccionadas: _etiquetas,
                  alCambiar: (lista) => setState(() => _etiquetas = lista), // RN10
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

  /// Área de la foto. Semantics le da a VoiceOver un texto que dice qué hace
  /// (agregar o cambiar la foto), también cuando ya se ve una foto.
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
    // El halo crece con el volumen de la voz (retroalimentación visual).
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
          // Sombra corta: la de 6 (la normal) se asomaba bajo la barra superior.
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

  /// Selector "Álbum": Sin álbum, los álbumes guardados y "Nuevo álbum…".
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
              // Bloque con llaves: setState no debe devolver un Future.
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

  /// Interruptor "Compartir esta huella" (RN04, RN05).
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
