// Pantalla de Ajustes (RF16): servidor y alias, bloqueo con Face ID, exportar el diario y ver la bitácora.
// ignore_for_file: empty_catches

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/reglas/reglas_negocio.dart';
import '../../services/api_service.dart';
import '../../services/preferencias_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/vistas_estado.dart';

class AjustesScreen extends StatefulWidget {
  const AjustesScreen({super.key});

  @override
  State<AjustesScreen> createState() => _AjustesScreenState();
}

class _AjustesScreenState extends State<AjustesScreen> {
  final _formulario = GlobalKey<FormState>();
  final _campoUrl = GlobalKey<FormFieldState<String>>();
  final _urlCtrl = TextEditingController();
  final _aliasCtrl = TextEditingController();

  Future<void>? _carga;

  String _urlGuardada = '';
  String? _aliasGuardado;
  int? _usuarioId;
  bool _bloqueoDisponible = false;
  bool _bloqueoActivo = false;

  bool _guardando = false;
  bool _probando = false;
  String? _exportando;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carga ??= _cargar();
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _aliasCtrl.dispose();
    super.dispose();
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

  Future<void> _cargar() async {
    final deps = AppScope.of(context);
    _urlGuardada = await deps.preferencias.urlServidor();
    _aliasGuardado = await deps.preferencias.alias();
    _usuarioId = await deps.preferencias.usuarioId();
    _bloqueoDisponible = await deps.auth.disponible();
    _bloqueoActivo = await deps.auth.bloqueoActivado();
    _urlCtrl.text = _urlGuardada;
    _aliasCtrl.text = _aliasGuardado ?? '';
  }

  Future<void> _guardarYRegistrar() async {
    FocusScope.of(context).unfocus();
    if (!_formulario.currentState!.validate()) return;
    final deps = AppScope.of(context);
    final alias = _aliasCtrl.text.trim();
    if (!await _confirmarCambioDeAlias(alias) || !mounted) return;
    setState(() => _guardando = true);
    try {
      await deps.preferencias.guardarUrlServidor(_urlCtrl.text);
      await deps.preferencias.guardarAlias(alias);

      final usuario = await deps.api.registrarUsuario(alias);
      await deps.preferencias.guardarAlias(usuario.alias);
      await deps.preferencias.guardarUsuarioId(usuario.id);

      final resumen = await deps.sync.reintentarPendientes();
      var mensaje = 'Listo: compartes como @${usuario.alias}.';
      if (resumen.enviadas > 0) {
        mensaje += resumen.enviadas == 1
            ? ' Se envió 1 huella pendiente.'
            : ' Se enviaron ${resumen.enviadas} huellas pendientes.';
      }
      if (resumen.fallidas > 0) {
        mensaje += ' No se pudieron enviar ${resumen.fallidas}: ${resumen.ultimoError}';
      }
      if (mounted) mostrarMensaje(context, mensaje, error: resumen.fallidas > 0);
    } on ServidorException catch (e) {
      if (mounted) {
        mostrarMensaje(context, 'Se guardaron los ajustes, pero no se pudo registrar el alias: ${e.mensaje}',
            error: true);
      }
    } on AppException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    } finally {
      await _releerRegistro(deps.preferencias);
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<bool> _confirmarCambioDeAlias(String alias) async {
    final anterior = _aliasGuardado;
    if (anterior == null || anterior.toLowerCase() == alias.toLowerCase()) return true;
    int enServidor;
    try {
      final entradas = await AppScope.of(context).diario.obtenerTodas();
      enServidor = entradas.where((e) => e.compartida && e.remoteId != null).length;
    } on AppException {
      enServidor = 0;
    }
    if (enServidor == 0 || !mounted) return true;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cambiar tu alias?'),
        content: Text(
          '${enServidor == 1 ? 'Tienes 1 huella compartida' : 'Tienes $enServidor huellas compartidas'} '
          'como @$anterior. Se quedarán en el servidor con ese alias y, mientras uses '
          '@$alias, no podrás borrarlas desde la app.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cambiar')),
        ],
      ),
    );
    return confirmar == true;
  }

  Future<void> _releerRegistro(PreferenciasService preferencias) async {
    try {
      final url = await preferencias.urlServidor();
      final alias = await preferencias.alias();
      final usuarioId = await preferencias.usuarioId();
      if (!mounted) return;
      setState(() {
        _urlGuardada = url;
        _urlCtrl.text = url;
        if (alias != null) _aliasCtrl.text = alias;
        _aliasGuardado = alias;
        _usuarioId = usuarioId;
      });
    } on AppException {
    }
  }

  Future<void> _probarConexion() async {
    FocusScope.of(context).unfocus();
    if (!_campoUrl.currentState!.validate()) return;
    final deps = AppScope.of(context);
    final url = normalizarUrlServidor(_urlCtrl.text);
    setState(() => _probando = true);

    bool correcto;
    String titulo;
    String mensaje;
    try {
      final salud = await deps.api.salud(url: url);
      correcto = salud.todoBien;
      titulo = correcto ? 'Conexión correcta' : 'El servidor responde con problemas';
      mensaje = textoSalud(salud);
      if (url != _urlGuardada) {
        mensaje += '\n\nEsta URL todavía no está guardada: toca "Guardar y registrar" para usarla.';
      }
    } on AppException catch (e) {
      correcto = false;
      titulo = 'Sin conexión';
      mensaje = e.mensaje;
      final host = Uri.tryParse(url)?.host;
      if (host == '127.0.0.1' || host == 'localhost') {
        mensaje += '\n\nSi estás en un iPhone, usa la IP de tu Mac en la red Wi-Fi '
            '(por ejemplo http://192.168.1.10:8000).';
      }
    } finally {
      if (mounted) setState(() => _probando = false);
    }
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(correcto ? Icons.check_circle_outline : Icons.error_outline,
            color: correcto ? Colors.green.shade700 : Colors.red.shade700),
        title: Text(titulo),
        content: Text('$mensaje\n\n$url'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Aceptar')),
        ],
      ),
    );
  }

  Future<void> _cambiarBloqueo(bool activar) async {
    final auth = AppScope.of(context).auth;
    try {
      if (!activar && !await auth.autenticar()) return;
      await auth.cambiarBloqueo(activar);
      if (mounted) setState(() => _bloqueoActivo = activar);
    } catch (_) {
      if (mounted) mostrarMensaje(context, 'No se pudo cambiar el bloqueo con Face ID.', error: true);
    }
  }

  Future<void> _exportar({required bool json}) async {
    final deps = AppScope.of(context);
    final caja = context.findRenderObject() as RenderBox?;
    final origen = caja == null ? null : caja.localToGlobal(Offset.zero) & caja.size;
    setState(() => _exportando = json ? 'JSON' : 'CSV');
    try {
      final entradas = await deps.diario.obtenerTodas();
      if (entradas.isEmpty) {
        if (mounted) mostrarMensaje(context, 'Todavía no hay entradas para exportar.');
        return;
      }
      final albumes = await deps.albumes.obtenerTodos();
      final archivo = json
          ? await deps.exportacion.exportarJson(entradas, albumes: albumes)
          : await deps.exportacion.exportarCsv(entradas, albumes: albumes);
      await deps.exportacion.compartirArchivo(archivo, origen: origen);
      if (mounted) {
        mostrarMensaje(context,
            '${entradas.length} entradas exportadas a Documentos/exportaciones/${p.basename(archivo.path)}');
      }
    } on AppException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje, error: true);
    } finally {
      if (mounted) setState(() => _exportando = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      drawer: const AppDrawer(),
      body: FutureBuilder<void>(
        future: _carga,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            final error = snap.error;
            return VistaError(
              mensaje: error is AppException ? error.mensaje : 'No se pudieron leer los ajustes.',
              reintentar: _recargar,
            );
          }
          return ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.only(bottom: 120),
            children: [
              const _TituloSeccion('Servidor'),
              _seccionServidor(),
              const Divider(height: 32),
              const _TituloSeccion('Seguridad'),
              SwitchListTile(
                secondary: const Icon(Icons.face),
                title: const Text('Bloquear con Face ID'),
                subtitle: Text(_bloqueoDisponible
                    ? 'Pide Face ID o el código del iPhone al abrir la app'
                    : 'Este dispositivo no tiene un método de bloqueo configurado'),
                value: _bloqueoDisponible && _bloqueoActivo,
                onChanged: _bloqueoDisponible ? _cambiarBloqueo : null,
              ),
              const Divider(height: 32),
              const _TituloSeccion('Datos'),
              _opcionExportar(
                formato: 'CSV',
                icono: Icons.table_chart_outlined,
                detalle: 'Para abrir en Excel o Numbers',
                alTocar: () => _exportar(json: false),
              ),
              _opcionExportar(
                formato: 'JSON',
                icono: Icons.data_object,
                detalle: 'Copia completa, con álbum y etiquetas',
                alTocar: () => _exportar(json: true),
              ),
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('Bitácora de sincronización'),
                subtitle: const Text('Cada envío y borrado en el servidor'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, AppRoutes.bitacora),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _seccionServidor() {
    final ocupado = _guardando || _probando;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Form(
        key: _formulario,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text(
            'Para compartir y explorar huellas, la app se conecta al servidor del '
            'proyecto. Sólo se envían las entradas con "Compartir esta huella" '
            'activo, con la ubicación redondeada a unos 100 m.',
            style: TextStyle(color: Colors.black54, fontSize: 13),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: _campoUrl,
            controller: _urlCtrl,
            decoration: const InputDecoration(
              labelText: 'URL del servidor',
              hintText: 'http://192.168.1.10:8000',
              helperText: 'Simulador: http://127.0.0.1:8000\n'
                  'iPhone: http://<IP de tu Mac>:8000',
              helperMaxLines: 2,
              prefixIcon: Icon(Icons.dns_outlined),
            ),
            keyboardType: TextInputType.url,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            validator: validarUrlServidor,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _aliasCtrl,
            decoration: const InputDecoration(
              labelText: 'Alias',
              hintText: 'diego_olea',
              helperText: 'De 3 a 20 caracteres: letras (sin acentos), números o guion bajo',
              helperMaxLines: 2,
              prefixIcon: Icon(Icons.alternate_email),
            ),
            autocorrect: false,
            textInputAction: TextInputAction.done,
            validator: validarAlias,
            onFieldSubmitted: (_) => _guardarYRegistrar(),
          ),
          const SizedBox(height: 12),
          _estadoRegistro(),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: ocupado ? null : _guardarYRegistrar,
            icon: _iconoOCarga(_guardando, Icons.how_to_reg_outlined),
            label: const Text('Guardar y registrar'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: ocupado ? null : _probarConexion,
            icon: _iconoOCarga(_probando, Icons.wifi_tethering),
            label: const Text('Probar conexión'),
          ),
        ]),
      ),
    );
  }

  Widget _estadoRegistro() {
    final registrado = _aliasGuardado != null && _usuarioId != null;
    final texto = registrado
        ? 'Registrado como @$_aliasGuardado (usuario $_usuarioId).'
        : _aliasGuardado != null
            ? 'El alias @$_aliasGuardado aún no se registra en este servidor.'
            : 'Configura un alias para poder compartir huellas.';
    return Row(children: [
      Icon(registrado ? Icons.check_circle : Icons.info_outline,
          size: 18, color: registrado ? Colors.green.shade700 : Colors.orange.shade800),
      const SizedBox(width: 8),
      Expanded(child: Text(texto, style: const TextStyle(fontSize: 13))),
    ]);
  }

  Widget _opcionExportar({
    required String formato,
    required IconData icono,
    required String detalle,
    required VoidCallback alTocar,
  }) {
    final esteSeExporta = _exportando == formato;
    return ListTile(
      leading: Icon(icono),
      title: Text('Exportar a $formato'),
      subtitle: Text(detalle),
      trailing: esteSeExporta
          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.ios_share),
      enabled: _exportando == null,
      onTap: alTocar,
    );
  }

  Widget _iconoOCarga(bool cargando, IconData icono) => cargando
      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
      : Icon(icono);
}

String textoSalud(SaludServidor salud) {
  String legible(String valor, String siEstaBien) => valor == 'ok' ? siEstaBien : valor;
  return 'Servidor: ${legible(salud.estado, 'en línea')}\n'
      'Base de datos: ${legible(salud.baseDeDatos, 'conectada')}\n'
      'Versión de la API: ${salud.version}';
}

class _TituloSeccion extends StatelessWidget {
  const _TituloSeccion(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Text(
          texto.toUpperCase(),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: AppTheme.terracota,
          ),
        ),
      );
}
