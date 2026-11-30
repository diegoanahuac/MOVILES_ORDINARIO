/// Reglas de negocio de Huellas 2.0 (docs/proyecto_final/REQUISITOS.md, sección 5).
///
/// Son funciones puras: no tocan la base de datos ni la red, así que se
/// prueban fácilmente. Las funciones `validar...` devuelven `null` si el valor
/// es válido o un mensaje de error en español; por eso sirven directamente
/// como `validator:` de un `TextFormField`.
library;

// ---------------------------------------------------------------------------
// Constantes
// ---------------------------------------------------------------------------

/// RN01: longitud del título.
const int tituloMinimo = 3;
const int tituloMaximo = 60;

/// RN02: rango de la calificación del día.
const int calificacionMinima = 1;
const int calificacionMaxima = 10;
const int calificacionPorOmision = 5;

/// RN05: decimales de las coordenadas que se comparten (unos 100 m).
const int decimalesCoordenada = 3;

/// RN06: fallos seguidos antes de marcar la entrada como "error".
const int maxIntentosSync = 3;

/// RN10: máximo de etiquetas por entrada.
const int maxEtiquetasPorEntrada = 5;

/// RN12: tamaño de la foto que se sube al servidor.
const int ladoMaximoFotoServidor = 800;
const int bytesMaximosFotoServidor = 2 * 1024 * 1024; // 2 MB

/// Longitudes de apoyo para los nombres (no son reglas del documento, sólo
/// evitan textos enormes en la interfaz).
const int nombreAlbumMaximo = 40;
const int nombreEtiquetaMaximo = 30;

/// RN09: de 3 a 20 caracteres: letras (sin acentos), números o guion bajo (el
/// mismo patrón que usa el servidor).
final RegExp patronAlias = RegExp(r'^[A-Za-z0-9_]{3,20}$');

// ---------------------------------------------------------------------------
// Entradas
// ---------------------------------------------------------------------------

/// RN01: el título lleva de 3 a 60 caracteres (sin contar espacios de los extremos).
///
/// Se cuentan con `runes` (caracteres Unicode) y no con `length` (unidades
/// UTF-16): así un emoji cuenta como 1, igual que en el servidor (Python).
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

/// RN01: el texto no puede ir vacío.
String? validarContenido(String? valor) {
  if (valor == null || valor.trim().isEmpty) return 'Escribe o dicta algo';
  return null;
}

/// RN02: la calificación es un número entero de 1 a 10. Recibe el texto del
/// campo numérico tal como lo escribió el usuario.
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

/// RN02 aplicada a un número ya convertido.
bool esCalificacionValida(int calificacion) =>
    calificacion >= calificacionMinima && calificacion <= calificacionMaxima;

/// RN03: la fecha no puede ser posterior al día de hoy. Se compara sólo el día
/// (no la hora). [hoy] se puede pasar en las pruebas; por omisión es ahora.
String? validarFecha(DateTime? fecha, {DateTime? hoy}) {
  if (fecha == null) return 'Elige una fecha';
  final ahora = hoy ?? DateTime.now();
  final diaFecha = DateTime(fecha.year, fecha.month, fecha.day);
  final diaHoy = DateTime(ahora.year, ahora.month, ahora.day);
  if (diaFecha.isAfter(diaHoy)) return 'La fecha no puede ser posterior a hoy';
  return null;
}

// ---------------------------------------------------------------------------
// Compartir
// ---------------------------------------------------------------------------

/// RN09: alias de 3 a 20 letras (sin acentos), números o guion bajo.
String? validarAlias(String? valor) {
  final alias = valor?.trim() ?? '';
  if (alias.isEmpty) return 'Escribe un alias';
  if (!patronAlias.hasMatch(alias)) {
    return 'Usa de 3 a 20 caracteres: letras (sin acentos), números o guion bajo, sin espacios';
  }
  return null;
}

/// RN05: redondea una coordenada a 3 decimales para no exponer la ubicación
/// exacta. Si no hay coordenada devuelve null.
double? redondearCoordenada(double? valor) {
  if (valor == null) return null;
  return double.parse(valor.toStringAsFixed(decimalesCoordenada));
}

/// URL del servidor en Ajustes: debe empezar con http:// o https:// y tener
/// una dirección (por ejemplo http://192.168.1.10:8000).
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

// ---------------------------------------------------------------------------
// Álbumes y etiquetas
// ---------------------------------------------------------------------------

/// Nombre de un álbum: obligatorio y de máximo 40 caracteres.
String? validarNombreAlbum(String? valor) {
  final nombre = valor?.trim() ?? '';
  if (nombre.isEmpty) return 'Ponle un nombre al álbum';
  if (nombre.length > nombreAlbumMaximo) {
    return 'El nombre puede tener como máximo $nombreAlbumMaximo caracteres';
  }
  return null;
}

/// RN10: una entrada lleva como máximo 5 etiquetas y no se repiten (sin
/// distinguir mayúsculas).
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

/// RN10 al agregar una etiqueta nueva a las que ya tiene la entrada. Sirve
/// para el campo de texto de las etiquetas en el formulario.
String? validarNuevaEtiqueta(String? valor, List<String> actuales) {
  final nombre = valor?.trim() ?? '';
  if (nombre.isEmpty) return 'Escribe el nombre de la etiqueta';
  if (nombre.length > nombreEtiquetaMaximo) {
    return 'La etiqueta puede tener como máximo $nombreEtiquetaMaximo caracteres';
  }
  return validarEtiquetas([...actuales, nombre]);
}

/// Forma de comparar nombres de etiquetas y álbumes sin distinguir mayúsculas
/// ni espacios de los extremos ("Viaje" y " VIAJE " son el mismo nombre).
String normalizarNombre(String nombre) => nombre.trim().toLowerCase();
