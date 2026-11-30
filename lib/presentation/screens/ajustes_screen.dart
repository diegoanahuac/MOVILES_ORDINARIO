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

/// Ajustes (RF16), en tres secciones:
///
/// - **Servidor:** URL del servicio web y alias para compartir (se guardan
///   con SharedPreferences), "Guardar y registrar" (POST /usuarios) y
///   "Probar conexión" (GET /salud).
/// - **Seguridad:** bloqueo con Face ID.
/// - **Datos:** exportar el diario a CSV o JSON (RF11) y ver la bitácora de
///   sincronización (RF12).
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

  /// Lectura inicial de los ajustes guardados (la muestra un FutureBuilder).
  Future<void>? _carga;

  // Lo que está guardado en el teléfono.
  String _urlGuardada = '';
  String? _aliasGuardado;
  int? _usuarioId;
  bool _bloqueoDisponible = false;
  bool _bloqueoActivo = false;

  // Operaciones en curso (desactivan su botón y muestran un indicador).
  bool _guardando = false;
  bool _probando = false;
  String? _exportando; // 'CSV' o 'JSON' mientras se exporta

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

  /// Botón "Reintentar" si no se pudieron leer los ajustes. Se crea la
  /// lectura, se asigna en un bloque con llaves y se espera aquí para que un
  /// error no quede como Future sin manejar (el FutureBuilder lo muestra).
  Future<void> _recargar() async {
    final carga = _cargar();
    setState(() {
      _carga = carga;
    });
    try {
      await carga;
    } catch (_) {
      // El FutureBuilder ya muestra el error.
    }
  }

  /// Lee los ajustes guardados y llena los campos. Cuando termina, el
  /// FutureBuilder vuelve a dibujar la pantalla con estos valores.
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

  // ---------------------------------------------------------------------------
  // Servidor
  // ---------------------------------------------------------------------------

  /// Guarda la URL y el alias y registra el alias en el servidor (POST
  /// /usuarios). Si el alias ya existía, el servidor devuelve el mismo id.
  /// Después envía las huellas que estaban pendientes (RF15).
  Future<void> _guardarYRegistrar() async {
    FocusScope.of(context).unfocus();
    if (!_formulario.currentState!.validate()) return;
    final deps = AppScope.of(context);
    final alias = _aliasCtrl.text.trim();
    if (!await _confirmarCambioDeAlias(alias) || !mounted) return;
    setState(() => _guardando = true);
    try {
      // 1) Se guardan la URL y el alias. Si alguno cambió, PreferenciasService
      //    borra el id anterior: otro servidor u otro alias es otro usuario.
      await deps.preferencias.guardarUrlServidor(_urlCtrl.text);
      await deps.preferencias.guardarAlias(alias);

      // 2) Se registra el alias y se guarda el id que devuelve el servidor.
      final usuario = await deps.api.registrarUsuario(alias);
      await deps.preferencias.guardarAlias(usuario.alias);
      await deps.preferencias.guardarUsuarioId(usuario.id);

      // 3) RF15: con el alias listo se envían las huellas pendientes (por
      //    ejemplo, las que se guardaron antes de configurar el alias).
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
      // La URL y el alias sí quedaron guardados. El alias se registrará solo
      // al compartir la próxima huella (SyncService lo registra si falta).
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

  /// Si el alias cambia y ya hay huellas en el servidor, pide confirmación:
  /// esas huellas se quedan con el alias anterior y sólo ese alias puede
  /// borrarlas (RN07, RN08). Devuelve true si se puede continuar.
  Future<bool> _confirmarCambioDeAlias(String alias) async {
    final anterior = _aliasGuardado;
    // El servidor no distingue mayúsculas: "Diego" y "diego" son el mismo.
    if (anterior == null || anterior.toLowerCase() == alias.toLowerCase()) return true;
    int enServidor;
    try {
      final entradas = await AppScope.of(context).diario.obtenerTodas();
      enServidor = entradas.where((e) => e.compartida && e.remoteId != null).length;
    } on AppException {
      enServidor = 0; // Si no se pueden contar, no se detiene al usuario.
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

  /// Vuelve a leer lo guardado para mostrar el estado real del registro.
  Future<void> _releerRegistro(PreferenciasService preferencias) async {
    try {
      final url = await preferencias.urlServidor();
      final alias = await preferencias.alias();
      final usuarioId = await preferencias.usuarioId();
      if (!mounted) return;
      setState(() {
        _urlGuardada = url;
        _urlCtrl.text = url; // Ya sin "/" al final.
        // El servidor no distingue mayúsculas: si "Diego" ya existía y se
        // escribió "diego", se muestra el alias tal como está registrado.
        if (alias != null) _aliasCtrl.text = alias;
        _aliasGuardado = alias;
        _usuarioId = usuarioId;
      });
    } on AppException {
      // Sólo es informativo; los campos conservan lo que escribió el usuario.
    }
  }

  /// Llama a GET /salud con la URL escrita (aunque todavía no se guarde) y
  /// muestra el resultado en un diálogo.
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
      // En el iPhone, 127.0.0.1 es el propio teléfono, no la Mac.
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

  // ---------------------------------------------------------------------------
  // Seguridad
  // ---------------------------------------------------------------------------

  Future<void> _cambiarBloqueo(bool activar) async {
    final auth = AppScope.of(context).auth;
    try {
      // Para desactivar el bloqueo se pide verificar la identidad primero.
      if (!activar && !await auth.autenticar()) return;
      await auth.cambiarBloqueo(activar);
      if (mounted) setState(() => _bloqueoActivo = activar);
    } catch (_) {
      if (mounted) mostrarMensaje(context, 'No se pudo cambiar el bloqueo con Face ID.', error: true);
    }
  }

  // ---------------------------------------------------------------------------
  // Datos
  // ---------------------------------------------------------------------------

  /// Exporta todas las entradas a un archivo plano (RF11) y abre la hoja de
  /// compartir de iOS (AirDrop, correo, Archivos…).
  Future<void> _exportar({required bool json}) async {
    final deps = AppScope.of(context);
    // En iPad la hoja de compartir necesita saber de dónde sale: se usa el
    // área de esta pantalla.
    final caja = context.findRenderObject() as RenderBox?;
    final origen = caja == null ? null : caja.localToGlobal(Offset.zero) & caja.size;
    setState(() => _exportando = json ? 'JSON' : 'CSV');
    try {
      final entradas = await deps.diario.obtenerTodas();
      if (entradas.isEmpty) {
        if (mounted) mostrarMensaje(context, 'Todavía no hay entradas para exportar.');
        return;
      }
      // Los álbumes sirven para escribir su nombre en lugar del id.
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

  // ---------------------------------------------------------------------------
  // Interfaz
  // ---------------------------------------------------------------------------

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
            // Espacio al final para que los avisos de abajo (por ejemplo, el de
            // "entradas exportadas") no tapen la última opción.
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

  /// Formulario de URL y alias con sus dos botones.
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
              // Un renglón para cada caso, para que no quede una palabra suelta.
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
            validator: validarAlias, // RN09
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

  /// Una línea que dice si el alias ya está registrado en el servidor.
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

  /// El ícono del botón, o un indicador pequeño mientras la operación corre.
  Widget _iconoOCarga(bool cargando, IconData icono) => cargando
      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
      : Icon(icono);
}

/// Resultado de GET /salud en palabras: el servidor responde "ok", que se
/// muestra como "en línea" y "conectada". La versión es la de la API (1.0),
/// no la de la app (2.0, en Acerca de).
String textoSalud(SaludServidor salud) {
  String legible(String valor, String siEstaBien) => valor == 'ok' ? siEstaBien : valor;
  return 'Servidor: ${legible(salud.estado, 'en línea')}\n'
      'Base de datos: ${legible(salud.baseDeDatos, 'conectada')}\n'
      'Versión de la API: ${salud.version}';
}

/// Encabezado de cada sección de Ajustes.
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
