// Reglas de negocio de Huellas 2.0 como funciones puras: límites y validaciones de los formularios.

library;

const int tituloMinimo = 3;
const int tituloMaximo = 60;

const int calificacionMinima = 1;
const int calificacionMaxima = 10;
const int calificacionPorOmision = 5;

const int decimalesCoordenada = 3;

const int maxIntentosSync = 3;

const int maxEtiquetasPorEntrada = 5;

const int ladoMaximoFotoServidor = 800;
const int bytesMaximosFotoServidor = 2 * 1024 * 1024;

const int nombreAlbumMaximo = 40;
const int nombreEtiquetaMaximo = 30;

final RegExp patronAlias = RegExp(r'^[A-Za-z0-9_]{3,20}$');

String? validarTitulo(String? valor) {
  final titulo = valor?.trim() ?? '';
  if (titulo.isEmpty) return 'Ponle un título';
  final caracteres = titulo.runes.length;
  if (caracteres < tituloMinimo) {
    return 'El título debe tener al menos $tituloMinimo caracteres';
  }
  if (caracteres > tituloMaximo) {
    return 'El título puede tener como máximo $tituloMaximo caracteres';
  }
  return null;
}

String? validarContenido(String? valor) {
  if (valor == null || valor.trim().isEmpty) return 'Escribe o dicta algo';
  return null;
}

String? validarCalificacion(String? valor) {
  final texto = valor?.trim() ?? '';
  if (texto.isEmpty) return 'Califica tu día del $calificacionMinima al $calificacionMaxima';
  final numero = int.tryParse(texto);
  if (numero == null) return 'Escribe un número entero (sin decimales)';
  if (!esCalificacionValida(numero)) {
    return 'La calificación va del $calificacionMinima al $calificacionMaxima';
  }
  return null;
}

bool esCalificacionValida(int calificacion) =>
    calificacion >= calificacionMinima && calificacion <= calificacionMaxima;

String? validarFecha(DateTime? fecha, {DateTime? hoy}) {
  if (fecha == null) return 'Elige una fecha';
  final ahora = hoy ?? DateTime.now();
  final diaFecha = DateTime(fecha.year, fecha.month, fecha.day);
  final diaHoy = DateTime(ahora.year, ahora.month, ahora.day);
  if (diaFecha.isAfter(diaHoy)) return 'La fecha no puede ser posterior a hoy';
  return null;
}

String? validarAlias(String? valor) {
  final alias = valor?.trim() ?? '';
  if (alias.isEmpty) return 'Escribe un alias';
  if (!patronAlias.hasMatch(alias)) {
    return 'Usa de 3 a 20 caracteres: letras (sin acentos), números o guion bajo, sin espacios';
  }
  return null;
}

double? redondearCoordenada(double? valor) {
  if (valor == null) return null;
  return double.parse(valor.toStringAsFixed(decimalesCoordenada));
}

String? validarUrlServidor(String? valor) {
  final texto = valor?.trim() ?? '';
  if (texto.isEmpty) return 'Escribe la dirección del servidor';
  final uri = Uri.tryParse(texto);
  final esHttp = uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
  if (!esHttp || uri.host.isEmpty) {
    return 'Debe empezar con http:// o https:// (ej. http://192.168.1.10:8000)';
  }
  return null;
}

String? validarNombreAlbum(String? valor) {
  final nombre = valor?.trim() ?? '';
  if (nombre.isEmpty) return 'Ponle un nombre al álbum';
  if (nombre.length > nombreAlbumMaximo) {
    return 'El nombre puede tener como máximo $nombreAlbumMaximo caracteres';
  }
  return null;
}

String? validarEtiquetas(List<String> nombres) {
  if (nombres.length > maxEtiquetasPorEntrada) {
    return 'Una entrada lleva como máximo $maxEtiquetasPorEntrada etiquetas';
  }
  final vistas = <String>{};
  for (final nombre in nombres) {
    if (!vistas.add(normalizarNombre(nombre))) {
      return 'La etiqueta "${nombre.trim()}" está repetida';
    }
  }
  return null;
}

String? validarNuevaEtiqueta(String? valor, List<String> actuales) {
  final nombre = valor?.trim() ?? '';
  if (nombre.isEmpty) return 'Escribe el nombre de la etiqueta';
  if (nombre.length > nombreEtiquetaMaximo) {
    return 'La etiqueta puede tener como máximo $nombreEtiquetaMaximo caracteres';
  }
  return validarEtiquetas([...actuales, nombre]);
}

String normalizarNombre(String nombre) => nombre.trim().toLowerCase();
