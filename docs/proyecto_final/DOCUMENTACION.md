# Huellas 2.0 · Documentación del proyecto

Proyecto Final de Programación de Dispositivos Móviles (SIS3403), Universidad Anáhuac Mayab.
Profesor: Fernando de Jesús Martínez Chacón.
Equipo: Diego Kamil Olea Ruiz, Enrique López Cruz y Rodrigo Sánchez González.
Versión 2.0 · 30 de noviembre de 2026 · Entrega final.

<!-- indice -->

## 1. Resumen

### Motivación

Huellas nació en el Parcial 2 como un diario personal para iPhone: el usuario dicta su día, agrega una foto y la app guarda dónde estaba. Todo se queda en el teléfono y se protege con Face ID. Algunas entradas, como un viaje o un lugar que alguien quiere recomendar, vale la pena mostrarlas a otras personas, pero sin publicar el resto del diario. Antes había que copiar la foto y el texto a otra app para hacerlo.

### Objetivo

Extender Huellas para que el usuario pueda compartir sólo las entradas que elija con un servicio web propio y explorar las huellas que comparten otros usuarios, sin que el resto del diario salga del teléfono.

### Alcance

Lo que se entrega en la versión 2.0:

- App iOS en Flutter con el diario en SQLite (versión 2 del esquema, con migración desde el Parcial 2), álbumes, etiquetas, calificación del día, fecha, exportación a CSV y JSON, bitácora de sincronización y bloqueo con Face ID.
- Interruptor «Compartir esta huella»: la entrada se registra en el servidor con su foto reducida y la ubicación redondeada a unos 100 m. Si no hay conexión, queda pendiente y se reintenta.
- Pantalla Explorar, que consulta en el servidor las huellas de todos los usuarios y las muestra en cuadrícula, con filtro por ánimo, paginación, detalle y mapa.
- Servicio web propio en FastAPI con PostgreSQL 17 (8 rutas), script de base de datos `backend/sql/schema.sql` y documentación automática en `/docs`.
- El servidor corre en la Mac y la app se conecta por la red local: el simulador con `http://127.0.0.1:8000` y el iPhone por Wi-Fi con la IP de la Mac.

Además de lo planeado en los requisitos, la app permite borrar desde Explorar una huella propia (la entrada del teléfono se conserva como privada), sugiere las etiquetas que ya existen, quita los metadatos EXIF de la foto antes de subirla y permite fijar la URL del servidor al compilar (`--dart-define=HUELLAS_URL`).

Quedó en «si sobra tiempo» y no se implementó en esta versión:

- Editar una entrada ya guardada.
- Buscar entradas por texto y filtrar por etiqueta.
- Renombrar álbumes y asignar un color a cada etiqueta.
- Publicar el servicio web y la base de datos en la nube, con HTTPS.

Fuera del alcance:

- Cuentas con contraseña, inicio de sesión con redes sociales y recuperación de cuenta: cada persona se identifica con un alias.
- Comentarios, «me gusta» y mensajes entre usuarios.
- Versión de Android publicada en tienda: el código es multiplataforma, pero sólo se probó en iOS.

## 2. Requisitos y reglas de negocio

Los requisitos y las reglas de negocio se escribieron antes de programar: la versión 1.0 es del 22 de noviembre de 2026 (fase F1 del plan), y el servicio web (fase F2) y la versión 2.0 de la app (fase F3) se programaron después. La versión 1.1, del 28 de noviembre, ajustó el alcance al tiempo de entrega y es la que se usa aquí (`docs/proyecto_final/REQUISITOS.md` y su PDF, `Huellas2_Requisitos_y_Reglas_de_Negocio.pdf`). La columna «Dónde se cumple» indica la pantalla y el archivo: los de la app están en `lib/` y los del servidor en `backend/app/`. Lo que cambió durante la implementación está en la sección 2.5.

### 2.1 Actores y sistemas

| Nombre | Tipo | Descripción |
|---|---|---|
| Usuario | Actor | Persona que lleva su diario en el iPhone y decide qué compartir |
| Servicio web | Sistema | API FastAPI que valida y guarda las huellas compartidas |
| Base de datos | Sistema | PostgreSQL con usuarios, huellas y fotos |
| Hardware del teléfono | Sistema | Cámara, GPS, micrófono y Face ID |

### 2.2 Requisitos funcionales

| ID | Requisito | Prioridad | Dónde se cumple |
|---|---|---|---|
| RF01 | Al abrir, la app pide Face ID (o el código del iPhone) si el bloqueo está activo | Alta | Pantalla de bloqueo: bloqueo_screen.dart, auth_service.dart |
| RF02 | Crear una entrada con título, texto, foto, ánimo, **calificación del día** (número), **fecha** (selector), álbum, etiquetas y **«Compartir esta huella»** (interruptor) | Alta | Nueva entrada: nueva_entrada_screen.dart y los widgets form_calificacion, form_fecha y form_etiquetas |
| RF03 | Escribir el texto o **dictarlo** con el micrófono | Alta | Nueva entrada (botón del micrófono): speech_service.dart |
| RF04 | Tomar la foto con la **cámara** o elegirla de la galería | Alta | Nueva entrada (área de la foto): media_service.dart |
| RF05 | Guardar la ubicación **GPS** al crear la entrada, con indicador de progreso | Alta | Aviso «Obteniendo tu ubicación GPS…» al guardar: location_service.dart |
| RF06 | Ver la lista de entradas con desplazamiento, ordenada por fecha, con filtro por ánimo y por álbum | Alta | Mis entradas: lista_entradas_screen.dart |
| RF07 | Ver el detalle de una entrada: foto, texto, datos, mapa y botón «Abrir en Google Maps» | Alta | Detalle: detalle_entrada_screen.dart, mapa_ubicacion.dart |
| RF08 | Eliminar una entrada, con confirmación | Media | Detalle (ícono de basura) |
| RF09 | Crear y eliminar álbumes, y ver las fotos de un álbum en cuadrícula | Alta | Álbumes y su detalle: albumes_screen.dart, album_detalle_screen.dart; también «Nuevo álbum…» en el formulario |
| RF10 | Crear etiquetas desde el formulario y asignarlas a las entradas | Alta | Campo «Agregar etiqueta»: form_etiquetas.dart, etiqueta_repository_sqlite.dart |
| RF11 | Exportar el diario a un **archivo plano** CSV y JSON y compartir el archivo | Alta | Ajustes, sección Datos: export_service.dart |
| RF12 | Registrar cada envío al servidor en una **bitácora de sincronización** (archivo de texto) | Alta | Ajustes, Bitácora: bitacora_service.dart, bitacora_screen.dart |
| RF13 | Al guardar una entrada con «Compartir» activo, **registrarla en la base de datos** por medio del servicio web, con su foto | Alta | sync_service.dart (POST /huellas y POST /huellas/{id}/foto) y api_service.dart |
| RF14 | Pantalla **Explorar**: consultar las huellas compartidas desde la base de datos y mostrarlas en cuadrícula, con su detalle y mapa | Alta | Explorar y su detalle: explorar_screen.dart, explorar_detalle_screen.dart |
| RF15 | Si no hay conexión, dejar la entrada como pendiente y reintentar después (automático y con botón) | Alta | Mis entradas (botón de la nube con contador) y Detalle (Reintentar): sync_service.dart |
| RF16 | Ajustes: URL del servidor, alias, probar conexión, bloqueo con Face ID | Alta | Ajustes: ajustes_screen.dart, preferencias_service.dart y auth_service.dart (bloqueo) |
| RF17 | Mapa de recuerdos con todas las entradas propias que tienen ubicación | Media | Mapa de recuerdos: mapa_entradas_screen.dart |

### 2.3 Requisitos no funcionales

| ID | Requisito | Dónde se cumple |
|---|---|---|
| RNF01 | iOS 15 o superior; Flutter 3.47 y Dart 3.13 | IPHONEOS_DEPLOYMENT_TARGET = 15.0 en el proyecto de Xcode; compilado con Flutter 3.47.5 y Dart 3.13.4 |
| RNF02 | Arquitectura por capas (presentación, servicios, datos, dominio) con interfaces, siguiendo SOLID, igual que en el Parcial 2 | Carpetas de lib/ (sección 3); core/dependencias.dart es el único lugar que crea clases concretas |
| RNF03 | Privacidad: las entradas no compartidas nunca salen del teléfono | SyncServiceApi.compartir rechaza las privadas; las pendientes se buscan con compartida = 1 |
| RNF04 | Tiempos de espera: 10 s para llamadas al servidor, 15 s para el GPS, con mensaje claro si se agotan | ApiServiceHttp (tiempoEspera de 10 s) y LocationServiceGeolocator (timeLimit de 15 s). Las fotos de Explorar las descarga Image.network, que no tiene límite propio; los datos de la huella sí llegan con el de 10 s |
| RNF05 | Todos los errores de red, servidor, base de datos y permisos se muestran en español con una acción posible | AppException y ServidorException (core/errors); VistaError, VistaErrorServidor y avisos con botón «Ajustes» (sección 6) |
| RNF06 | La API está documentada automáticamente con OpenAPI (Swagger en /docs) | backend/app/main.py; http://127.0.0.1:8000/docs |
| RNF07 | HTTP sólo en la red local; si el servicio se publica en la nube, será por HTTPS | NSAllowsLocalNetworking en ios/Runner/Info.plist. La nube quedó en «si sobra tiempo» |
| RNF08 | La base de datos se puede crear desde cero con backend/sql/schema.sql | schema.sql; las pruebas del servidor lo ejecutan completo sobre la base huellas_test |
| RNF09 | Pruebas automáticas: unitarias en la app y en el servidor, e integración con capturas en el simulador | test/, backend/tests/ e integration_test/ (sección 9) |
| RNF10 | La migración de SQLite de la versión 1 a la 2 conserva las entradas que ya existen | DiarioDatabase._migrarDe1a2; migracion_test.dart y prueba en el iPhone 13 (sección 9) |

### 2.4 Reglas de negocio

| ID | Regla | Dónde se cumple |
|---|---|---|
| RN01 | El título lleva de 3 a 60 caracteres y el texto no puede ir vacío | App: validarTitulo y validarContenido (reglas_negocio.dart). Servidor: HuellaEntrada (schemas.py) y CHECK en schema.sql |
| RN02 | La calificación del día es un número entero de 1 a 10 | App: validarCalificacion; los botones - y + no salen del rango. Servidor: HuellaEntrada (entero estricto) y CHECK |
| RN03 | La fecha de una entrada no puede ser posterior al día de hoy | App: el calendario no deja elegir días futuros y validarFecha lo revisa. Servidor: validar_fecha, con un día de tolerancia por zona horaria |
| RN04 | Sólo se envían al servidor las entradas con «Compartir» activo | SyncServiceApi.compartir y pendientesDeSincronizar (DiarioRepositorySqlite) |
| RN05 | Al compartir, la latitud y la longitud se redondean a 3 decimales (unos 100 m) para no exponer la ubicación exacta | App: redondearCoordenada antes de POST /huellas. Servidor: vuelve a redondear y guarda NUMERIC(6,3) y NUMERIC(7,3) |
| RN06 | Si el envío falla, la entrada queda «pendiente» y se reintenta; tras 3 fallos queda en «error» hasta que el usuario reintente. Si el servidor rechaza los datos (409 o 422), pasa a «error» sin esperar 3 intentos | SyncServiceApi._registrarFallo y la columna intentos_sync |
| RN07 | Al eliminar una entrada compartida, la app intenta borrarla también del servidor; si no hay conexión o el servidor falla, la entrada se borra del teléfono, se avisa al usuario y el intento queda en la bitácora | Detalle de la entrada y SyncServiceApi.eliminarDelServidor |
| RN08 | Sólo el autor (mismo alias) puede borrar una huella del servidor | Servidor: servicios/huellas.py responde 403. App: el botón de borrar sólo aparece en las huellas propias |
| RN09 | El alias lleva de 3 a 20 letras, números o guion bajo, y es único en el servidor | App: validarAlias. Servidor: UsuarioEntrada, CHECK e índice único sobre lower(alias) |
| RN10 | Una etiqueta no se repite (sin distinguir mayúsculas) y una entrada lleva como máximo 5 etiquetas | validarEtiquetas, EtiquetaRepositorySqlite.crearOObtener y DiarioRepositorySqlite.guardar |
| RN11 | Al eliminar un álbum, sus entradas no se borran: quedan «sin álbum» | AlbumRepositorySqlite.eliminar y la llave foránea con ON DELETE SET NULL |
| RN12 | La foto que se sube al servidor se reduce a 800 px de lado mayor y no puede pasar de 2 MB | App: reducirFotoParaServidor (media_service.dart). Servidor: servicios/fotos.py (413 y 415) y CHECK en la tabla fotos |
| RN13 | Una misma entrada no se registra dos veces: cada entrada lleva un UUID y reenviarla no crea un duplicado | App: UUID v4 al guardar. Servidor: servicios/huellas.py devuelve 200 con la huella existente; uuid_cliente es UNIQUE |

### 2.5 Cambios respecto a la versión 1.1

- La tabla `entradas` del teléfono tiene una columna más, `intentos_sync`, que cuenta los fallos seguidos al enviar (RN06).
- RN06 se afinó: un 409 (el UUID es de una huella de otro usuario) o un 422 (datos no válidos) pasan la entrada a «error» de inmediato, porque reenviar lo mismo no serviría.
- En el servidor, RN03 acepta hasta un día «en el futuro», porque el teléfono y el servidor pueden estar en zonas horarias distintas. La app no permite fechas futuras.
- El contrato de servicios web creció: `GET /salud` responde 503 si la base no responde o no tiene tablas; `POST /huellas` puede responder 404 (no existe el usuario) y 409; la subida de la foto puede responder 403 y 422; `GET /huellas` acepta el filtro `usuario_id`. La tabla final está en la sección 5.1.
- Los reintentos automáticos ocurren al abrir la app (cuando aparece Mis entradas después del desbloqueo), cuando la app vuelve de segundo plano y después de «Guardar y registrar» en Ajustes.

## 3. Arquitectura

### 3.1 Vista de implementación

La app corre en el iPhone (o en el simulador) y guarda el diario en el teléfono. Sólo las entradas compartidas viajan por HTTP (JSON y multipart) al servicio web, que corre en la Mac junto con PostgreSQL. Los mapas descargan las teselas de OpenStreetMap por internet. La Figura 1 se repite a tamaño de hoja completa en la sección 13.

![Figura 1. Diagrama de implementación: app Flutter en el iPhone y servicio web FastAPI con PostgreSQL 17 en la Mac.](arquitectura.png)

### 3.2 Capas de la app

| Capa | Carpeta | Qué contiene |
|---|---|---|
| Presentación | lib/presentation | 12 pantallas (screens/) y 12 archivos de widgets reutilizables (widgets/). Las pantallas sólo conocen interfaces |
| Servicios | lib/services | Servicio web, sincronización, bitácora, exportación, ajustes y hardware (cámara, voz, GPS y Face ID) |
| Datos | lib/data | DiarioDatabase (abre y migra SQLite) y los tres repositorios SQLite |
| Dominio | lib/domain | Modelos inmutables (EntradaDiario, Album, Etiqueta, HuellaCompartida), contratos de los repositorios y reglas_negocio.dart (funciones puras) |
| Núcleo | lib/core | Dependencias y AppScope (inyección de dependencias), AppRoutes (rutas con nombre), AppTheme y AppException |

Cada servicio y cada repositorio es una interfaz (`abstract interface class`) con una implementación concreta:

| Interfaz | Implementación | Responsabilidad |
|---|---|---|
| DiarioRepository | DiarioRepositorySqlite | Entradas con sus etiquetas, pendientes de enviar y estado de sincronización |
| AlbumRepository | AlbumRepositorySqlite | Álbumes con su portada y número de entradas (RN11) |
| EtiquetaRepository | EtiquetaRepositorySqlite | Etiquetas sin repetir (RN10) |
| ApiService | ApiServiceHttp | Una función por cada ruta que llama la app (7 de las 8; las fotos de `GET /fotos/{archivo}` las descarga Image.network), con 10 s de espera y errores en español |
| SyncService | SyncServiceApi | Compartir, reintentar y borrar del servidor (RN04 a RN07, RN12, RN13) |
| BitacoraService | BitacoraServiceArchivo | Escribir y leer sync_log.txt |
| ExportService | ExportServiceArchivos | Generar CSV y JSON y abrir la hoja de compartir |
| PreferenciasService | PreferenciasServiceLocal | URL del servidor, alias e id de usuario en SharedPreferences |
| MediaService | MediaServiceImagePicker | Cámara y galería, copiar la foto a Documentos y reducirla para subirla |
| SpeechService | SpeechServiceNativo | Dictado en español de México |
| LocationService | LocationServiceGeolocator | GPS con límite de 15 s y apertura de Google Maps |
| AuthService | AuthServiceLocal | Face ID o código del iPhone y la preferencia del bloqueo |

`Dependencias.produccion()` (en `core/dependencias.dart`) es el único lugar que crea las clases concretas, y `AppScope` (un `InheritedWidget`) las entrega a las pantallas. Así se cumplen la responsabilidad única (por ejemplo, `DiarioDatabase` sólo crea o migra el esquema y `ApiServiceHttp` sólo habla HTTP) y la inversión de dependencias: `SyncServiceApi` recibe cinco interfaces y no sabe si detrás hay SQLite, HTTP o un doble de prueba. Las pruebas sustituyen cada servicio por versiones falsas (`test/helpers/dobles.dart`). La Figura 4 (sección 13) muestra las clases principales y sus relaciones.

La navegación usa rutas con nombre (`AppRoutes`, con `onGenerateRoute`). Al abrir un detalle se pasa el id como argumento (de la entrada, del álbum o de la huella remota) y las pantallas devuelven resultados: el formulario regresa la entrada guardada para que la lista la comparta, y el detalle de Explorar avisa si se borró la huella. El menú lateral (Drawer) evita apilar pantallas repetidas. Todas las vistas con datos cargan con `FutureBuilder` y muestran estado de carga, error y vacío.

### 3.3 Capas del servicio web

Una petición pasa por tres capas: el **router** recibe la petición HTTP y valida los datos con los esquemas de Pydantic, el **servicio** aplica las reglas que necesitan la base de datos y el **modelo** de SQLAlchemy lee o escribe en PostgreSQL. Si un servicio lanza un error de negocio, `errores.py` lo convierte en la respuesta JSON con el código HTTP que corresponde. La Figura 5 (sección 13) muestra estas capas.

| Capa | Carpeta | Qué contiene |
|---|---|---|
| Rutas (HTTP) | backend/app/routers | salud.py, usuarios.py, huellas.py y fotos.py: reciben la petición y arman la respuesta |
| Esquemas | backend/app/schemas.py | UsuarioEntrada, HuellaEntrada, HuellaSalida, PaginaHuellas, Salud y los modelos de error; validan RN01, RN02, RN03, RN05 y RN09 |
| Servicios | backend/app/servicios | usuarios.py, huellas.py y fotos.py: reglas que consultan la base (RN08, RN12, RN13) y manejo de los archivos de foto |
| Modelos | backend/app/models.py | Usuario, Huella y Foto, una clase por tabla de schema.sql |
| Errores | backend/app/errores.py | Excepciones de negocio (NoEncontrado, SinPermiso, Conflicto, FotoMuyGrande, FormatoNoPermitido, ServicioNoDisponible) y manejadores que responden siempre con un campo «detalle» en español |
| Configuración | backend/app/config.py y database.py | URL de la base, carpeta de fotos y límites de RN12; conexión con 3 s de espera y consultas cortadas a los 5 s |

### 3.4 Tecnologías y versiones

| Componente | Tecnología y versión | Para qué se usa |
|---|---|---|
| App | Flutter 3.47.5 y Dart 3.13.4; intl 0.20.3 y flutter_localizations | Interfaz y lógica (iOS 15 o superior); fechas y calendario en español |
| Base local | sqflite 2.4.6 | SQLite en el teléfono |
| Ajustes | shared_preferences 2.5.6 | URL del servidor, alias, id de usuario y bloqueo |
| Archivos | path_provider 2.1.6 y share_plus 13.3.1 | Carpeta Documentos y hoja de compartir de iOS |
| Hardware | image_picker 1.2.4, speech_to_text 7.5.0, geolocator 14.1.2 y local_auth 3.0.2 | Cámara y galería, dictado, GPS y Face ID |
| Mapas | flutter_map 8.3.2 (OpenStreetMap) y url_launcher 6.3.3 | Mapas sin clave de API y botón «Abrir en Google Maps» |
| Red | http 1.6.0 y uuid 4.6.0 | Cliente del servicio web e identificador único de cada entrada |
| Imágenes | image 4.13.1 | Reducir la foto a 800 px y quitarle el EXIF antes de subirla |
| Servidor | Python 3.13, FastAPI 0.165.0, Uvicorn 0.55.0 y Pydantic 2.14.4 | Servicio web, validación y documentación OpenAPI |
| Acceso a datos | SQLAlchemy 2.1.9 y psycopg 3.3.9 | Modelos y conexión con PostgreSQL |
| Base del servidor | PostgreSQL 17 | Usuarios, huellas y fotos |
| Fotos en el servidor | Pillow 13.0.0 | Revisar el formato, reducir y guardar en JPEG |
| Pruebas | flutter_test, integration_test, sqflite_common_ffi 2.4.7, pytest 9.2.0 y httpx 0.29.0 | Pruebas de la app y del servidor |

## 4. Almacenamiento interno

La app usa cada mecanismo para lo que le corresponde: SQLite para los registros del diario, archivos planos para exportar y para la bitácora, y SharedPreferences para ajustes sencillos. Las fotos se guardan como archivos en la carpeta Documentos de la app. El modelo de datos completo, del teléfono y del servidor, está en la Figura 2 (sección 13).

### 4.1 Base de datos SQLite (versión 2)

El archivo `huellas.db` vive en la carpeta de bases de datos de la app. `DiarioDatabase` lo abre una sola vez, enciende las llaves foráneas en cada conexión (`PRAGMA foreign_keys = ON`, porque SQLite las trae apagadas) y crea o migra el esquema. Los tres repositorios comparten esa conexión y traducen cualquier `DatabaseException` a un `AppException` con un mensaje en español.

| Tabla | Columnas | Llaves, índices y reglas |
|---|---|---|
| albumes | id, nombre, descripcion, creado_en | nombre único sin distinguir mayúsculas (COLLATE NOCASE). Un álbum tiene muchas entradas |
| entradas | id, uuid, titulo, contenido, fecha, foto, latitud, longitud, precision, animo, dictado, calificacion, compartida, album_id, estado_sync, remote_id, intentos_sync | Índice único sobre uuid (RN13); índices por fecha y por álbum. album_id es llave foránea con ON DELETE SET NULL (RN11) |
| etiquetas | id, nombre | nombre único sin distinguir mayúsculas (RN10) |
| entrada_etiquetas | entrada_id, etiqueta_id | Llave primaria compuesta; las dos columnas son llaves foráneas con ON DELETE CASCADE. Es la relación muchos a muchos entre entradas y etiquetas |

Las columnas de sincronización de `entradas` funcionan así: `compartida` vale 1 si el usuario activó «Compartir esta huella»; `estado_sync` vale `local` (privada), `pendiente`, `sincronizada` o `error`; `intentos_sync` cuenta los fallos seguidos y `remote_id` guarda el id que le dio el servidor. La entrada y sus filas de `entrada_etiquetas` se guardan en una sola transacción: si algo falla, no queda ni la entrada ni su relación con las etiquetas. Las etiquetas nuevas se crean justo antes, en la tabla `etiquetas`.

### 4.2 Migración de la versión 1 a la 2

La versión 1 (Parcial 2) sólo tenía la tabla `entradas` con 10 columnas: id, titulo, contenido, fecha, foto, latitud, longitud, precision, animo y dictado. Cuando la app 2.0 se instala encima, `DiarioDatabase._migrarDe1a2` hace lo siguiente:

1. Crea la tabla `albumes`.
2. Agrega a `entradas` las 7 columnas nuevas con `ALTER TABLE ... ADD COLUMN`. Las filas que ya existían reciben los valores por omisión: calificación 5, no compartida, estado `local` y 0 intentos.
3. Genera un UUID v4 distinto para cada entrada que ya existía.
4. Crea el índice único sobre `uuid` (cuando ya todos son distintos) y el índice por álbum.
5. Crea `etiquetas` y `entrada_etiquetas`.

```dart
for (final columna in columnasNuevas) {
  await db.execute('ALTER TABLE $tablaEntradas ADD COLUMN $columna');
}
// Un UUID v4 distinto para cada entrada que ya existía.
final filas = await db.query(tablaEntradas, columns: ['id']);
```

sqflite ejecuta la migración dentro de una transacción: si falla a la mitad, la base de la versión 1 queda como estaba (lo comprueba `migracion_integridad_test.dart`). En el iPhone 13 real, la app 2.0 se instaló encima de la del Parcial 2 y conservó sus entradas.

### 4.3 Archivos planos

#### Exportación a CSV y JSON

En Ajustes, sección Datos, «Exportar a CSV» y «Exportar a JSON» escriben `Documentos/exportaciones/huellas_AAAAMMDD.csv` (o `.json`) con todas las entradas y abren la hoja de compartir de iOS. El CSV tiene encabezado y 15 columnas; un campo que trae coma, comillas o salto de línea se encierra entre comillas, como pide el estándar RFC 4180. Las líneas terminan en CRLF y el archivo empieza con la marca BOM para que Excel reconozca los acentos. En lugar del id del álbum se escribe su nombre, y las etiquetas van separadas por «; ». El ejemplo sale de la exportación del recorrido (sección 9.2), con 7 entradas: el CSV mide 2059 bytes y el JSON, 4133. Ahí la foto se llama `demo_...` porque la galería es simulada. El registro se corta en varias líneas para que quepa; en el archivo ocupa una sola:

```
id,uuid,fecha,titulo,contenido,animo,calificacion,album,etiquetas,latitud,longitud,foto,dictado,compartida,estado_sync
27,eba9a496-2606-45a0-a26d-1a807f5a0020,2026-11-27T22:59:45.000,Cenote Zací en Valladolid,Llegamos temprano a Valladolid y nadamos en el cenote Zací. El agua estaba fresca y después comimos lomitos en el centro.,feliz,9,Viaje a Valladolid,cenote; valladolid; viaje,20.6896,-88.2017,demo_1796014717710051.jpg,sí,sí,sincronizada
```

El JSON es una lista con un objeto por entrada, con sangría de dos espacios; además de lo que trae el CSV incluye la precisión del GPS en metros:

```json
[
  {
    "id": 27,
    "uuid": "eba9a496-2606-45a0-a26d-1a807f5a0020",
    "fecha": "2026-11-27T22:59:45.000",
    "titulo": "Cenote Zací en Valladolid",
    "contenido": "Llegamos temprano a Valladolid y nadamos en el cenote Zací. El agua estaba fresca y después comimos lomitos en el centro.",
    "animo": "feliz",
    "calificacion": 9,
    "album": "Viaje a Valladolid",
    "etiquetas": [
      "cenote",
      "valladolid",
      "viaje"
    ],
    "latitud": 20.6896,
    "longitud": -88.2017,
    "precision_m": 5.0,
    "foto": "demo_1796014717710051.jpg",
    "dictado": true,
    "compartida": true,
    "estado_sync": "sincronizada"
  }
]
```

#### Bitácora de sincronización

`Documentos/sync_log.txt` recibe una línea por cada intento de enviar o de borrar una huella en el servidor. Se escribe al final del archivo sin borrar lo anterior (`FileMode.append`) con este formato, definido en `bitacora_service.dart`:

```
AAAA-MM-DD HH:MM:SS | ACCION | uuid | «título» | RESULTADO detalle
```

La acción es `ENVIAR` o `BORRAR` y el resultado `OK`, `PENDIENTE` o `ERROR`, seguido del motivo. Este es el archivo completo que dejó el recorrido (sección 9.2): la primera entrada se envió al primer intento; la segunda falló 3 veces sin conexión y se envió después. Cada intento ocupa una línea en el archivo; aquí se cortan para que quepan:

```
2026-11-29 22:59:45 | ENVIAR | eba9a496-2606-45a0-a26d-1a807f5a0020 | «Cenote Zací en Valladolid» | OK id remoto 44
2026-11-29 23:02:22 | ENVIAR | a4edd315-4616-409b-b717-7add1f62e2cd | «Cena en el parque principal» | PENDIENTE intento 1 de 3: No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.
2026-11-29 23:02:26 | ENVIAR | a4edd315-4616-409b-b717-7add1f62e2cd | «Cena en el parque principal» | PENDIENTE intento 2 de 3: No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.
2026-11-29 23:02:29 | ENVIAR | a4edd315-4616-409b-b717-7add1f62e2cd | «Cena en el parque principal» | ERROR intento 3 de 3: No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.
2026-11-29 23:02:50 | ENVIAR | a4edd315-4616-409b-b717-7add1f62e2cd | «Cena en el parque principal» | OK id remoto 45
```

La pantalla Bitácora lee el archivo y lo muestra de la línea más reciente a la más antigua (Figura 40).

### 4.4 SharedPreferences

Sólo guarda ajustes sencillos; los registros del diario nunca van aquí.

| Clave | Tipo | Para qué sirve |
|---|---|---|
| url_servidor | Texto | URL base del servicio web, sin «/» al final. Si no se ha guardado, se usa la de HUELLAS_URL (al compilar) o http://127.0.0.1:8000 |
| alias | Texto | Alias con el que el usuario comparte |
| usuario_id | Entero | Id que devolvió POST /usuarios. Se borra si cambia la URL o el alias, porque otro servidor u otro alias es otro usuario |
| bloqueo_biometrico | Booleano | Si se pide Face ID al abrir la app (por omisión, sí) |

### 4.5 Fotos

La foto que entrega `image_picker` (máximo 1600 px de ancho, calidad 85) se copia a `Documentos/fotos/foto_<milisegundos>.jpg`. En la base sólo se guarda el nombre del archivo, no la ruta completa, porque en iOS la ruta del contenedor de la app cambia al reinstalar o actualizar. Para subirla al servidor, `MediaService.prepararParaSubir` crea una copia temporal reducida a 800 px de lado mayor, en JPEG de máximo 2 MB y sin metadatos EXIF (que traen las coordenadas exactas). Esa reducción se hace en otro hilo (`Isolate`) para no congelar la pantalla y la copia se borra después de subirla. Al eliminar una entrada también se borra su foto.

## 5. Servicios web y base de datos

### 5.1 Contrato final

| Método y ruta | Para qué sirve | Códigos de respuesta |
|---|---|---|
| `GET /salud` | Probar la conexión desde Ajustes; revisa que la base responda y tenga sus tablas | 200; 503 sin base de datos o sin tablas |
| `POST /usuarios` | Registrar el alias o recuperar el que ya existía (RN09) | 201 creado; 200 ya existía; 422 alias no válido |
| `POST /huellas` | Registrar una huella compartida | 201 creada; 200 ya existía (mismo UUID, RN13); 404 no existe el usuario; 409 el UUID es de otro usuario; 422 datos no válidos |
| `POST /huellas/{id}/foto` | Subir la foto en multipart (campo archivo); usuario_id opcional en la consulta | 201; 403 no es el autor; 404; 413 más de 2 MB o demasiados píxeles; 415 no es JPEG ni PNG; 422 falta el archivo |
| `GET /huellas` | Consultar huellas para Explorar, de la más reciente a la más antigua. Parámetros: limite (1 a 50, 20 por omisión), desplazamiento, animo y usuario_id | 200 con total, limite, desplazamiento y la lista; 422 |
| `GET /huellas/{id}` | Detalle de una huella, con el alias del autor y foto_url | 200; 404; 422 |
| `DELETE /huellas/{id}` | Borrar una huella propia; el parámetro usuario_id es obligatorio (RN08) | 204; 403 no es el autor; 404; 422 |
| `GET /fotos/{archivo}` | Descargar la imagen; sólo acepta nombres uuid.jpg | 200 image/jpeg; 404 |

Además, un multipart mal formado o un cuerpo que no se puede decodificar responde 400, y un JSON con errores de sintaxis responde 422 con «el cuerpo de la petición no es un JSON válido». Cualquier ruta puede responder 503 si la base de datos no responde o tarda más de 5 s, y 500 ante un error interno. En todos los casos el cuerpo es JSON con un campo `detalle` en español, que la app muestra tal cual. Abrir la raíz `/` en el navegador lleva a la documentación.

### 5.2 Ejemplo: registrar una huella

La app envía `POST /huellas` con `Content-Type: application/json; charset=utf-8`. Las coordenadas ya van redondeadas a 3 decimales (RN05):

```json
{
  "uuid_cliente": "eba9a496-2606-45a0-a26d-1a807f5a0020",
  "usuario_id": 8,
  "titulo": "Cenote Zací en Valladolid",
  "contenido": "Llegamos temprano a Valladolid y nadamos en el cenote Zací. El agua estaba fresca y después comimos lomitos en el centro.",
  "fecha": "2026-11-27T22:59:45.000",
  "latitud": 20.69,
  "longitud": -88.202,
  "animo": "feliz",
  "calificacion": 9
}
```

El servidor responde **201** con la huella guardada. Si el mismo UUID ya existía para ese usuario, responde 200 con la misma huella y no crea otra (RN13):

```json
{
  "id": 44,
  "uuid_cliente": "eba9a496-2606-45a0-a26d-1a807f5a0020",
  "usuario_id": 8,
  "alias": "diego",
  "titulo": "Cenote Zací en Valladolid",
  "contenido": "Llegamos temprano a Valladolid y nadamos en el cenote Zací. El agua estaba fresca y después comimos lomitos en el centro.",
  "fecha": "2026-11-27T22:59:45",
  "latitud": 20.69,
  "longitud": -88.202,
  "animo": "feliz",
  "calificacion": 9,
  "creado_en": "2026-11-29T22:59:45.428355",
  "foto_url": null
}
```

Después la app sube la foto con `POST /huellas/44/foto?usuario_id=8`. La respuesta es la misma huella con `"foto_url": "http://127.0.0.1:8000/fotos/eba9a496-2606-45a0-a26d-1a807f5a0020.jpg"`. El servidor arma esa URL con la dirección por la que llegó la petición, así que el iPhone recibe la IP de la Mac sin configurar nada.

Si los datos no cumplen las reglas, responde **422** con un mensaje que junta todos los errores y la lista por campo. Por ejemplo, con el título «Hi» y la calificación 11:

```json
{
  "detalle": "Datos no válidos: titulo debe tener al menos 3 caracteres; calificacion debe ser menor o igual a 10",
  "errores": [
    {"campo": "titulo", "mensaje": "debe tener al menos 3 caracteres"},
    {"campo": "calificacion", "mensaje": "debe ser menor o igual a 10"}
  ]
}
```

### 5.3 Base de datos del servidor (schema.sql)

`backend/sql/schema.sql` es el script que crea la base desde cero (RNF08). Primero borra las tablas y después las vuelve a crear, así que se puede ejecutar las veces que haga falta (se pierden los datos). Usa `GENERATED ALWAYS AS IDENTITY` para los id y guarda en la base una descripción de cada tabla y de cada columna, salvo los id (`COMMENT ON`). Se ven en pgAdmin o con `\d+`.

| Tabla | Columnas | Llaves, índices y reglas |
|---|---|---|
| usuarios | id, alias, creado_en | CHECK del formato del alias (RN09); índice único sobre lower(alias), así «Diego» y «diego» son el mismo usuario |
| huellas | id, usuario_id, uuid_cliente, titulo, contenido, fecha, latitud, longitud, animo, calificacion, creado_en | usuario_id apunta a usuarios con ON DELETE CASCADE; uuid_cliente UNIQUE (RN13); CHECK de título, contenido, calificación, rango de coordenadas, ubicación completa y ánimo; latitud NUMERIC(6,3) y longitud NUMERIC(7,3) (RN05); índices por (fecha DESC, id DESC) y por usuario_id |
| fotos | id, huella_id, ruta, ancho, alto, bytes, creado_en | huella_id UNIQUE (una foto por huella) apunta a huellas con ON DELETE CASCADE; CHECK de 1 a 800 px y de 1 a 2 097 152 bytes (RN12). El archivo JPEG está en backend/uploads/ |

Fragmento de la tabla `huellas`:

```sql
CREATE TABLE huellas (
    id            INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    usuario_id    INTEGER      NOT NULL
                  REFERENCES usuarios (id) ON DELETE CASCADE,
    uuid_cliente  UUID         NOT NULL UNIQUE,
    titulo        VARCHAR(60)  NOT NULL,
    -- (se omiten contenido, fecha, animo, calificacion y creado_en)
    latitud       NUMERIC(6,3),
    longitud      NUMERIC(7,3),
    CONSTRAINT huellas_calificacion_rango
        CHECK (calificacion BETWEEN 1 AND 10),
    CONSTRAINT huellas_ubicacion_completa
        CHECK ((latitud IS NULL) = (longitud IS NULL))
    -- (se omiten las demás restricciones)
);
CREATE INDEX huellas_fecha_idx ON huellas (fecha DESC, id DESC);
```

### 5.4 Reglas que aplica el servidor

El servidor no confía en la app: vuelve a revisar las reglas aunque la app ya lo haya hecho, porque cualquiera podría llamar a la API directamente.

- **En los esquemas** (`schemas.py`), antes de tocar la base: RN01, RN02 (sólo enteros de verdad, no `"8"` ni `true`), RN03, RN05 (redondea a 3 decimales) y RN09. Si algo no cumple, responde 422 con el campo y el motivo.
- **En los servicios**: RN08 (403 si quien borra no es el autor), RN13 (un reenvío del mismo autor devuelve la huella existente con 200; si el UUID es de otro usuario, 409) y RN12 (`servicios/fotos.py`).
- **Fotos**: revisa el contenido real del archivo con Pillow (no el tipo que declara el cliente), acepta JPEG o PNG de hasta 2 MB, la reduce a 800 px, le quita el EXIF y la guarda como `<uuid_cliente>.jpg`. Nunca usa el nombre que manda el cliente, así nadie puede escribir fuera de la carpeta de fotos.
- **Peticiones simultáneas**: si llegan a la vez dos registros del mismo alias, o dos envíos del mismo UUID del mismo autor, el segundo recibe 200 con el registro del primero (si el UUID es de otro usuario, recibe 409); dos subidas de foto de la misma huella se hacen una tras otra (`SELECT ... FOR UPDATE`).
- **En la base**: los CHECK, UNIQUE y llaves foráneas de `schema.sql` son la última barrera si algo se escapara del código.

### 5.5 Documentación automática (Swagger)

FastAPI genera la documentación OpenAPI a partir del código (RNF06). En `http://127.0.0.1:8000/docs` se ve cada ruta con su resumen, su descripción, los códigos de respuesta en español y un botón para probarla. La página de Swagger descarga sus estilos de internet: sin internet se ve en blanco, aunque la API funciona igual.

### 5.6 Flujo de «Compartir una huella»

La Figura 3 (sección 13) muestra el flujo completo. Paso a paso:

1. El usuario guarda una entrada con «Compartir esta huella» activo. Se guarda en SQLite con estado `pendiente` y la lista la envía sin hacer esperar al usuario.
2. `SyncServiceApi` vuelve a leer la entrada de la base y revisa que siga siendo compartida (RN04) y que haya un alias configurado.
3. Si todavía no tiene id de usuario, registra el alias con `POST /usuarios` y guarda el id.
4. Envía `POST /huellas` con las coordenadas redondeadas (RN05). Si el servidor ya no conoce al usuario (404, por ejemplo porque se recreó la base), registra el alias otra vez y reintenta una vez.
5. Si la entrada tiene foto y el servidor todavía no, la reduce (RN12) y la sube con `POST /huellas/{id}/foto`.
6. Guarda el `remote_id`, pone el estado en `sincronizada` y anota `OK` en la bitácora.
7. Si algo falla, suma un intento, deja la entrada `pendiente` (o en `error` tras 3 fallos, RN06), anota el motivo en la bitácora y avisa al usuario.

## 6. Manejo de errores

Las capas de datos y de servicios atrapan las excepciones de SQLite, de los plugins y de la red, y las convierten en `AppException` con un mensaje en español. Hay dos variantes: `PermisoDenegadoException` para los permisos de iOS y `ServidorException`, que trae el código HTTP o ninguno si el servidor ni siquiera respondió. Las pantallas no conocen esos detalles: muestran el mensaje y ofrecen una acción, ya sea «Reintentar» (`VistaError`), «Reintentar» y «Revisar ajustes» (`VistaErrorServidor`) o un aviso con el botón «Ajustes». El servidor responde siempre con `{"detalle": "..."}` en español y la app muestra ese texto.

| Situación | Qué ve el usuario | Qué puede hacer |
|---|---|---|
| Sin Wi-Fi, servidor apagado o URL equivocada | En Explorar: «No se pudo conectar con el servidor» y «No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.» (Figura 35). Al compartir: aviso rojo «Sin conexión: se guardó y se enviará después.» (Figura 37) | Tocar «Reintentar», «Revisar ajustes» o el botón «Ajustes» del aviso. La entrada queda pendiente y la app la reintenta sola |
| El servidor tarda más de 10 s | En Explorar y en «Probar conexión»: «El servidor tardó más de 10 s en responder.» Al compartir o al reintentar, el aviso corto de sin conexión; el motivo exacto queda en la bitácora | Lo mismo que sin conexión: cuenta como intento y se reintenta |
| Tres envíos fallidos | La entrada pasa a «Error al enviar» (nube roja tachada), el aviso dice «No se pudo enviar: sin conexión con el servidor» y el detalle explica que el motivo está en la bitácora (Figura 38) | Botón de la nube en Mis entradas o «Reintentar» en el detalle (Figura 39) |
| El servidor rechaza los datos (409 o 422) | El «detalle» del servidor, por ejemplo «Datos no válidos: titulo debe tener al menos 3 caracteres». Con 409, además: «Se compartió antes con otro alias: vuelve a ponerlo en Ajustes para reenviarla.» | Corregir la causa y reintentar. La entrada pasa a «error» de inmediato |
| El servidor tiene un error interno o no tiene base de datos | En Explorar: «El servidor respondió con un error» con el detalle, por ejemplo «No se pudo conectar con la base de datos» u «Ocurrió un error en la base de datos». Si a la base le faltan las tablas, «Probar conexión» en Ajustes lo dice: «La base de datos no tiene las tablas: ejecuta sql/schema.sql» | Reintentar. Quien administra el servidor revisa PostgreSQL y el script (sección 8) |
| https:// contra el servidor de la Mac | «No se pudo hacer una conexión segura (HTTPS). Si el servidor está en tu Mac o en tu red local, usa http:// en Ajustes.» (en Ajustes y en Explorar; al compartir se ve el aviso corto de sin conexión) | Cambiar la URL a http:// |
| URL mal escrita en Ajustes | Debajo del campo: «Debe empezar con http:// o https:// (ej. http://192.168.1.10:8000)» | Corregirla; no se guarda hasta que sea válida |
| 127.0.0.1 en un iPhone | «Sin conexión», con la sugerencia de usar la IP de la Mac en la red Wi-Fi (Figura 36) | Escribir http://IP-de-la-Mac:8000 |
| Primera conexión en el iPhone | iOS pide permiso para que Huellas se conecte a dispositivos de la red local; mientras lo pide, el primer intento falla y se ve «Sin conexión» | Aceptar el permiso y volver a tocar «Probar conexión». Se cambia en Ajustes de iOS, Privacidad y seguridad, Red local |
| Compartir sin alias | En el formulario, un aviso naranja: «Aún no configuras tu alias...». Al enviar: «Configura tu alias en Ajustes para compartir.» | Configurar el alias en Ajustes; «Guardar y registrar» envía las pendientes. No cuenta como intento fallido |
| Cámara o fotos sin permiso | «Permite el acceso a la cámara en Ajustes > Huellas.» o «Permite el acceso a tus fotos en Ajustes > Huellas.» | Dar el permiso en Ajustes de iOS |
| Micrófono o reconocimiento de voz sin permiso | «Permite el micrófono y el reconocimiento de voz en Ajustes > Huellas.» | Dar el permiso o escribir el texto a mano |
| Ubicación sin permiso o localización apagada | Diálogo «Sin ubicación» con «Permite la ubicación en Ajustes > Huellas...» o «Activa los Servicios de localización del iPhone...» y la pregunta «¿Guardar la entrada sin ubicación?» | «Cancelar» (no se pierde lo escrito) o «Guardar así» |
| GPS lento | Mientras busca: «Obteniendo tu ubicación GPS…» (Figura 19). Si pasan 15 s, el mismo diálogo con «El GPS tardó más de 15 s en responder. Prueba en un lugar más abierto.» (Figura 21) | Cancelar y probar en un lugar abierto, o guardar sin ubicación |
| Error en la base de datos del teléfono | Mensajes como «No se pudieron leer tus entradas.» o «No se pudo guardar la entrada.» | «Reintentar»; en el formulario, lo escrito se conserva |
| Borrar una entrada compartida sin conexión | «Se borró de tu teléfono, pero no se pudo borrar del servidor. El intento quedó anotado en la bitácora.» | Borrar la huella después desde Explorar, cuando haya conexión |
| Una foto de Explorar no se descarga | Un ícono de imagen rota en lugar de la foto | Deslizar hacia abajo para recargar |
| Face ID falla o se cancela | «No se pudo verificar tu identidad.» | Tocar «Desbloquear con Face ID» (también acepta el código del iPhone) |

## 7. Guía de usuario

Esta guía es para alguien que nunca ha usado Huellas. Cada día que escribes es una **entrada** de tu diario y se queda en el teléfono. Si activas «Compartir esta huella», una copia de esa entrada se publica en el servidor: a esa copia la llamamos **huella**, y es lo que otros ven en Explorar. Las capturas son del simulador iPhone 17 Pro, tomadas durante el recorrido automático (sección 9.2), salvo las dos del iPhone 13 real (sección 7.13).

### 7.1 Preparar el servidor en la Mac

Para compartir y explorar huellas, el servidor debe estar encendido. Los comandos exactos están en la sección 8; en resumen:

1. Con PostgreSQL 17 en marcha, crear las tablas con `sql/schema.sql` (sólo la primera vez).
2. Opcional: sembrar datos de ejemplo para que Explorar no aparezca vacío.
3. Arrancar el servidor con `backend/run.sh`. Al arrancar muestra la URL para el simulador y la URL para el iPhone, con la IP de la Mac.
4. Para usar un iPhone, la Mac y el teléfono deben estar en la misma red Wi-Fi. Si la red no deja que los equipos se vean entre sí (como la de la universidad), se puede activar Compartir Internet en el iPhone (Ajustes > Compartir Internet) y conectar la Mac a esa red.

El diario funciona sin servidor: sólo Compartir y Explorar lo necesitan.

### 7.2 Abrir la app

1. Al abrir, si el bloqueo está activo (lo está por omisión), la app pide Face ID o el código del iPhone (Figura 6).
2. La primera vez, Mis entradas está vacía. Arriba están los filtros «Ánimo: todos» y «Álbum: todos» (Figura 7).
3. El ícono de menú de arriba a la izquierda abre el menú lateral con las seis secciones: Mis entradas, Álbumes, Explorar, Mapa de recuerdos, Ajustes y Acerca de (Figura 8).

![Figura 6. Bloqueo al abrir: «Tu diario es privado.» mientras Face ID verifica (RF01).](../capturas_v2/00_bloqueo_face_id.png)
![Figura 7. Mis entradas, vacía la primera vez, con los filtros por ánimo y por álbum.](../capturas_v2/01_lista_vacia.png)
![Figura 8. Menú lateral con las seis secciones.](../capturas_v2/02_menu_drawer.png)

### 7.3 Configurar Ajustes: servidor, alias y conexión

1. Abrir el menú y elegir Ajustes.
2. **URL del servidor**: en el simulador ya viene `http://127.0.0.1:8000`. En el iPhone se escribe `http://<IP de la Mac>:8000` (la muestra `run.sh`), salvo que la app se haya compilado con esa URL (sección 8.4). La ayuda debajo del campo recuerda las dos formas.
3. **Alias**: de 3 a 20 caracteres, sólo letras sin acentos, números o guion bajo, por ejemplo `diego_olea`. Es el nombre con el que otros verán tus huellas.
4. Tocar **Guardar y registrar**. La app registra el alias en el servidor, abajo dice «Registrado como @alias (usuario N).» y un aviso confirma «Listo: compartes como @alias.» (Figura 9). Si había huellas pendientes de enviar, las envía en ese momento. Si cambias de alias y ya tenías huellas compartidas, la app avisa que ésas se quedan con el alias anterior.
5. Tocar **Probar conexión**. La app consulta `GET /salud` con la URL escrita, aunque todavía no esté guardada, y muestra «Conexión correcta» con el estado del servidor, el de la base de datos y la versión de la API (Figura 10). Si falla, dice «Sin conexión» y qué revisar (sección 7.8).

![Figura 9. Ajustes: URL con su ayuda, alias registrado y aviso de confirmación.](../capturas_v2/03_ajustes_alias_registrado.png)
![Figura 10. «Probar conexión»: servidor en línea, base de datos conectada y versión de la API.](../capturas_v2/03b_probar_conexion_exitosa.png)

### 7.4 Escribir una entrada

1. En Mis entradas, tocar **Nueva entrada**. Se abre el formulario (Figura 11). Si tocas Guardar sin título o sin texto, la app marca en rojo lo que falta (Figura 12).
2. **Foto**: tocar el área «Agregar foto (cámara o galería)» y elegir «Tomar foto» o «Elegir de la galería» (Figura 13). La primera vez, iOS pide permiso para usar la cámara o las fotos.
3. **Título del día** (de 3 a 60 caracteres) y **¿Qué pasó hoy?**: se puede escribir o tocar el micrófono y hablar. Mientras escucha, el botón se pone rojo, su halo crece con la voz y el texto va apareciendo (Figura 14). El dictado se detiene al tocar otra vez o tras unos segundos de silencio, y el texto se agrega al final de lo que ya había.
4. **¿Cómo te sentiste?**: elegir un ánimo: Feliz, Tranquilo, Normal, Cansado o Triste (Figura 15).
5. **Calificación del día**: un número del 1 al 10, con los botones - y + o con el teclado.
6. **Fecha**: al tocar el campo se abre el calendario en español; no deja elegir días posteriores a hoy (Figura 16).
7. **Álbum**: elegir uno, dejar «Sin álbum» o elegir «Nuevo álbum…» para crearlo ahí mismo; el álbum nuevo queda elegido (Figuras 17 y 18).
8. **Etiquetas**: escribir una y tocar el botón + (máximo 5). Debajo aparecen como sugerencia las etiquetas que ya existen.
9. **Compartir esta huella**: activarlo sólo si quieres publicar esta entrada. Se envía con tu alias y una ubicación aproximada de unos 100 m; las demás entradas se quedan en el teléfono. La Figura 18 muestra la calificación, la fecha, el álbum, las etiquetas y este interruptor.
10. Tocar **Guardar**. La app obtiene la ubicación GPS, con un aviso mientras tanto (Figura 19), y guarda la entrada. Si activaste Compartir, la envía al servidor sin hacerte esperar: aparece «Huella compartida» y la nube verde (Figura 20).

![Figura 11. Formulario vacío: foto, título, texto con micrófono y ánimo.](../capturas_v2/04_formulario_vacio.png)
![Figura 12. Guardar vacío: «Ponle un título» y «Escribe o dicta algo» (RN01).](../capturas_v2/04b_validacion_formulario.png)
![Figura 13. La foto se toma con la cámara o se elige de la galería (RF04).](../capturas_v2/04c_elegir_foto_camara_o_galeria.png)

![Figura 14. Dictado en curso: «Escuchando…» y el texto que va llegando (RF03).](../capturas_v2/04d_dictado_en_curso.png)
![Figura 15. Formulario lleno: foto, título, texto dictado y ánimo «Feliz».](../capturas_v2/05_formulario_lleno.png)
![Figura 16. Calendario en español; los días posteriores a hoy no se pueden elegir (RN03).](../capturas_v2/05b_calendario_espanol.png)

![Figura 17. «Nuevo álbum…» desde el formulario.](../capturas_v2/05c_nuevo_album_desde_formulario.png)
![Figura 18. Calificación, fecha, álbum, etiquetas y «Compartir esta huella».](../capturas_v2/05d_formulario_lleno_detalles.png)

Si el GPS no responde en 15 s o no hay permiso, la app pregunta si quieres guardar la entrada sin ubicación (Figura 21); si cancelas, no pierdes lo escrito.

![Figura 19. Al guardar, la app obtiene la ubicación GPS (máximo 15 s, RF05).](../capturas_v2/06_obteniendo_ubicacion_gps.png)
![Figura 20. La entrada nueva en la lista, ya compartida (nube verde).](../capturas_v2/07_lista_entrada_sincronizada.png)
![Figura 21. El GPS no respondió en 15 s: guardar sin ubicación o cancelar (RNF04).](../capturas_v2/06b_gps_sin_respuesta.png)

### 7.5 Ver la lista y el detalle

1. Mis entradas muestra las entradas de la más reciente a la más antigua, con su foto, ánimo, calificación y fecha (Figura 22). En las capturas, además de la entrada nueva, hay 5 entradas de ejemplo y 2 álbumes más que el recorrido agrega directamente en la base (sección 9.2). Los íconos de abajo indican si se dictó y si tiene ubicación; en las compartidas, otro ícono indica el estado del envío: nube naranja con flecha (pendiente), nube verde (compartida) o nube roja tachada (error). Las privadas no llevan ese ícono.
2. Arriba hay dos filtros, por ánimo y por álbum (Figura 23). Al elegir un álbum, la lista muestra sólo sus entradas (Figura 24). Deslizar la lista hacia abajo la recarga.
3. Tocar una entrada abre el detalle (Figura 25): foto grande, título, ánimo, calificación, álbum (al tocarlo se abre), «Dictada», etiquetas, fecha, estado del envío y texto. Más abajo están el mapa con el lugar, las coordenadas con su precisión y el botón «Abrir en Google Maps» (Figura 26).
4. Si la entrada está pendiente o con error, el detalle tiene el botón **Reintentar**.
5. Para eliminarla, tocar el ícono de basura de arriba a la derecha y confirmar (Figura 27). Si estaba compartida, la app también intenta borrarla del servidor.

![Figura 22. Mis entradas con seis recuerdos, de la más reciente a la más antigua.](../capturas_v2/08d_lista_con_recuerdos.png)
![Figura 23. Filtro por álbum: Todos o uno de los tres álbumes.](../capturas_v2/08e_filtro_por_album.png)
![Figura 24. Filtro «Viaje a Valladolid»: sólo sus 4 entradas (RF06).](../capturas_v2/08f_lista_filtrada_por_album.png)

![Figura 25. Detalle: ánimo, calificación, álbum, «Dictada», etiquetas, fecha y «Compartida».](../capturas_v2/08_detalle_entrada.png)
![Figura 26. Detalle: mapa, coordenadas con su precisión y «Abrir en Google Maps» (RF07).](../capturas_v2/08b_detalle_mapa.png)
![Figura 27. Eliminar pide confirmación y avisa que también se borra del servidor (RF08, RN07).](../capturas_v2/08c_confirmar_eliminar_entrada.png)

### 7.6 Álbumes

1. En el menú, Álbumes muestra una cuadrícula con la portada de cada álbum (la foto más reciente), su nombre y cuántas entradas tiene (Figura 28).
2. **Nuevo álbum** pide un nombre (máximo 40 caracteres) y una descripción opcional.
3. Tocar un álbum muestra su descripción y sus fotos en una cuadrícula de tres columnas (Figura 29); tocar una foto abre su entrada.
4. Para eliminar un álbum, usar el menú de tres puntos de su tarjeta o mantenerla presionada. La app pide confirmar y aclara que sus entradas no se borran: quedan «sin álbum» (Figura 30).

![Figura 28. Álbumes en cuadrícula, con portada y número de entradas.](../capturas_v2/09_albumes.png)
![Figura 29. Fotos del álbum «Viaje a Valladolid» en cuadrícula.](../capturas_v2/10_album_detalle.png)
![Figura 30. Eliminar un álbum: sus entradas quedan «sin álbum» (RF09, RN11).](../capturas_v2/09b_confirmar_eliminar_album.png)

### 7.7 Explorar las huellas de otros

1. En el menú, Explorar muestra en cuadrícula las huellas que comparten todos los usuarios: foto (o el ánimo, si no tiene), título, alias, calificación y fecha. Las tuyas dicen «Tuya» (Figura 31).
2. Los botones de arriba (Todas, Feliz, Tranquilo…) filtran por ánimo. El botón de actualizar, o deslizar hacia abajo, vuelve a consultar el servidor. Al llegar al final se cargan más huellas, de 20 en 20.
3. Tocar una huella abre su detalle: foto, alias, fecha, ánimo, calificación y texto (Figura 32), y abajo el mapa con la ubicación aproximada (Figura 33).
4. Si la huella es tuya, el ícono de basura la borra del servidor después de confirmar. La entrada de tu diario no se borra: se queda como privada. En las huellas de otros no aparece ese botón (Figura 34).

![Figura 31. Explorar: huellas de cuatro usuarios. La primera se envió desde el iPhone 13 (sección 9.3).](../capturas_v2/11_explorar.png)
![Figura 32. Detalle de una huella propia: «@diego (tú)» y botón de borrar.](../capturas_v2/12_explorar_detalle.png)
![Figura 33. Ubicación aproximada: coordenadas con 3 decimales (RN05).](../capturas_v2/12b_explorar_detalle_mapa.png)

![Figura 34. Huella de otro usuario (@rodrigo): sin botón de borrar (RN08).](../capturas_v2/12c_explorar_huella_ajena.png)

### 7.8 Qué pasa sin conexión

1. Si el servidor no responde, Explorar lo dice y ofrece «Reintentar» y «Revisar ajustes» (Figura 35).
2. En Ajustes, «Probar conexión» dice «Sin conexión», qué revisar y, para el iPhone, que se use la IP de la Mac (Figura 36). En el recorrido, el servidor apagado se simula con el puerto 8999.
3. Una entrada compartida que no se pudo enviar se guarda igual en el teléfono y queda pendiente. Aparece un aviso rojo con el botón «Ajustes» y, en la barra de arriba, una nube con el número de entradas por enviar (Figura 37).

![Figura 35. Explorar sin servidor: mensaje claro y dos acciones.](../capturas_v2/13_explorar_error_sin_servidor.png)
![Figura 36. «Probar conexión» sin servidor: «Sin conexión» y el consejo para el iPhone.](../capturas_v2/13b_probar_conexion_fallida.png)
![Figura 37. Entrada compartida sin conexión: se guarda y queda pendiente (nube naranja).](../capturas_v2/14_entrada_pendiente_sin_conexion.png)

### 7.9 Reintentar los envíos y revisar la bitácora

1. La app reintenta sola al abrirse y cuando vuelve de segundo plano; también se puede tocar la nube de la barra de arriba («Reintentar envíos»). Tras 3 fallos seguidos, la entrada queda en «Error al enviar» (nube roja tachada) y ya no se reintenta sola (Figura 38).
2. Con la conexión de vuelta, «Reintentar envíos» manda las pendientes y también las que quedaron en error (Figura 39). Cada entrada tiene además su botón «Reintentar» en el detalle.
3. En Ajustes, **Bitácora de sincronización** muestra el archivo `sync_log.txt`, con la línea más reciente primero: si fue envío o borrado, el título, el resultado (OK, PENDIENTE o ERROR), el motivo, la fecha y la hora (Figura 40).
4. Mantener presionada una línea la copia; el ícono de arriba a la derecha limpia la bitácora después de confirmar.

![Figura 38. Tras 3 intentos fallidos, la entrada queda en «error» (RN06).](../capturas_v2/14b_error_tras_3_intentos.png)
![Figura 39. «Reintentar envíos» con el servidor de vuelta: «Se envió 1 huella».](../capturas_v2/14c_reintentar_envios_sincronizada.png)
![Figura 40. Bitácora: los 3 intentos fallidos y los dos envíos correctos (ids 44 y 45).](../capturas_v2/15_bitacora_sincronizacion.png)

### 7.10 Exportar el diario

1. En Ajustes, sección Datos, tocar **Exportar a CSV** (para abrirlo en Excel o Numbers) o **Exportar a JSON** (los mismos datos, con las etiquetas como lista y la precisión del GPS; sirve como respaldo).
2. El archivo se guarda en `Documentos/exportaciones/huellas_AAAAMMDD.csv` (o `.json`) y un aviso dice cuántas entradas se exportaron (Figuras 41 y 42).
3. Se abre la hoja de compartir de iOS para mandar el archivo por AirDrop o correo, o guardarlo en Archivos (Figura 43).

![Figura 41. Exportar a CSV: 7 entradas en Documentos/exportaciones.](../capturas_v2/16_exportar_csv.png)
![Figura 42. Exportar a JSON: las mismas 7 entradas.](../capturas_v2/16b_exportar_json.png)
![Figura 43. Hoja de compartir real de iOS con el archivo CSV.](../capturas_v2/19_hoja_compartir_ios.png)

### 7.11 Mapa de recuerdos y Acerca de

1. **Mapa de recuerdos** muestra todas tus entradas que tienen ubicación, con una tarjeta arriba que dice cuántas son; al tocar un marcador se abre la entrada (Figura 44).
2. **Acerca de** muestra la versión de la app y el equipo (Figura 45).

![Figura 44. Mapa de recuerdos (RF17).](../capturas_v2/17_mapa_de_recuerdos.png)
![Figura 45. Acerca de: versión 2.0.](../capturas_v2/18_acerca_de.png)

### 7.12 Bloqueo con Face ID

1. Por omisión, la app pide Face ID (o el código del iPhone) cada vez que se abre (Figura 6).
2. En Ajustes, sección Seguridad, el interruptor **Bloquear con Face ID** lo activa o desactiva (Figura 9). Para desactivarlo, la app pide verificar tu identidad primero.
3. Si el dispositivo no tiene Face ID, Touch ID ni código configurado, el interruptor aparece desactivado y la app abre sin pedir nada.

### 7.13 En un iPhone real

El 29 de noviembre la versión 2.0 se instaló en un iPhone 13 con iOS 27, encima de la versión del Parcial 2, con el servidor corriendo en la Mac y los dos equipos en la misma red Wi-Fi. La conexión por Wi-Fi fue correcta (Figura 46) y Explorar mostró las huellas y fotos del servidor (Figura 47). Los resultados están en la sección 9.3.

Las dos capturas del iPhone son de la compilación de las 19:00 (commit a17b059), anterior a los últimos ajustes de la interfaz: por eso el diálogo dice «ok» en lugar de «en línea» y «conectada» (compárese con la Figura 10).

![Figura 46. iPhone 13: «Conexión correcta» por Wi-Fi con el servidor de la Mac.](../capturas_iphone_v2/01_conexion_correcta_iphone.jpg)
![Figura 47. iPhone 13: Explorar con las huellas y fotos del servidor.](../capturas_iphone_v2/02_explorar_iphone.jpg)

## 8. Instalación y ejecución

### 8.1 Qué se necesita

- Una Mac con Xcode y Flutter 3.47 (Dart 3.13).
- Python 3.13 y PostgreSQL 17 configurado como en el proyecto: socket en `/tmp`, puerto 5433, usuario `postgres` sin contraseña. Los programas de PostgreSQL están en `/Library/PostgreSQL/17/bin`.
- Para el iPhone: un Apple ID configurado como equipo de firma en Xcode, el Modo de desarrollador activo en el teléfono y la misma red Wi-Fi que la Mac.

### 8.2 Servicio web

Todos los comandos se escriben desde la carpeta `backend/`.

1. Crear el entorno virtual fuera del repositorio (la carpeta Documentos se sincroniza con iCloud) e instalar las dependencias:

```bash
cd backend
python3.13 -m venv ~/.venvs/huellas-backend
~/.venvs/huellas-backend/bin/pip install -r requirements.txt
```

2. Crear las dos bases, sólo si no existen (`huellas_db` para la app y `huellas_test` para las pruebas):

```bash
export PATH="/Library/PostgreSQL/17/bin:$PATH"
createdb -h /tmp -p 5433 -U postgres huellas_db
createdb -h /tmp -p 5433 -U postgres huellas_test
```

3. Crear las tablas con el script de base de datos. Borra y vuelve a crear las tablas, así que se pierden los datos que hubiera:

```bash
psql -h /tmp -p 5433 -U postgres -d huellas_db -v ON_ERROR_STOP=1 -f sql/schema.sql
```

4. Para la demostración y para el recorrido con capturas (sección 8.5): sembrar 3 usuarios y 6 huellas con foto en lugares de Yucatán. Se puede correr varias veces sin duplicar nada:

```bash
~/.venvs/huellas-backend/bin/python -m scripts.sembrar
```

5. Arrancar el servidor. Escucha en todas las interfaces de red (0.0.0.0) para que el iPhone lo alcance por Wi-Fi, y al arrancar muestra la IP de la Mac. Se detiene con Ctrl+C:

```bash
./run.sh                  # puerto 8000
PUERTO=8001 ./run.sh      # si el puerto 8000 está ocupado
```

6. Comprobar: `http://127.0.0.1:8000/salud` debe responder `{"estado":"ok","base_de_datos":"ok","version":"1.0"}`, y la documentación está en `http://127.0.0.1:8000/docs`. Desde el iPhone, abrir `http://<IP de la Mac>:8000/salud` en Safari: si no carga, el problema es de la red y no de la app. La primera vez, macOS puede preguntar si permite conexiones entrantes a Python; hay que aceptar.

La URL de la base y la carpeta de fotos se pueden cambiar con las variables de entorno `DATABASE_URL` y `CARPETA_FOTOS` o con un archivo `backend/.env`.

### 8.3 App en el simulador

```bash
flutter pub get
open -a Simulator
flutter run -d "iPhone 17 Pro"
```

La URL por omisión es `http://127.0.0.1:8000`, que en el simulador es la propia Mac, así que no hay que cambiar nada en Ajustes.

### 8.4 App en el iPhone

1. Abrir `ios/Runner.xcworkspace` en Xcode y elegir el equipo (Apple ID) en Signing & Capabilities.
2. Conectar el iPhone con el Modo de desarrollador activo y compilar con la IP de la Mac:

```bash
flutter run --release -d <nombre-del-iPhone> \
    --dart-define=HUELLAS_URL=http://<IP-de-la-Mac>:8000
```

3. La primera vez, en el iPhone: Ajustes, General, VPN y gestión de dispositivos, y confiar en el certificado del desarrollador.
4. Abrir la app y, en Ajustes, escribir el alias y tocar «Guardar y registrar». La primera conexión hace que iOS pida el permiso de red local: aceptarlo y volver a tocar «Guardar y registrar» y «Probar conexión».

`HUELLAS_URL` sólo cambia la URL por omisión: si ya hay una URL guardada en Ajustes, la app usa ésa. Sin `--dart-define`, la URL se escribe a mano en Ajustes.

### 8.5 Pruebas

Servidor (desde `backend/`; usa la base `huellas_test`, que crea desde `schema.sql`):

```bash
~/.venvs/huellas-backend/bin/python -m pytest -q
```

App (desde la raíz del proyecto):

```bash
flutter analyze
flutter test
```

App contra el servidor real. Primero se levanta el servidor en el puerto 8010, desde `backend/`:

```bash
~/.venvs/huellas-backend/bin/python -m uvicorn app.main:app --port 8010
```

Y después, desde la raíz del proyecto:

```bash
flutter test --tags backend --dart-define=HUELLAS_BACKEND=http://127.0.0.1:8010 \
    test/integracion_backend_test.dart
```

Recorrido con capturas en el simulador (las capturas se guardan en `docs/capturas_v2`). Antes hay que tener el servidor en el puerto 8000 con los datos de ejemplo (paso 4 de la sección 8.2), porque el recorrido busca las huellas de @enrique y @rodrigo y abre una de @rodrigo, y la app instalada en el simulador. El simulador necesita una ubicación y el permiso de ubicación; sin el permiso, iOS muestra su diálogo y el recorrido se queda en «Obteniendo tu ubicación GPS…». `--keep-app-running` evita que `flutter drive` desinstale la app al terminar y se pierda el permiso. El UDID del simulador se ve con `xcrun simctl list devices booted`:

```bash
xcrun simctl location <UDID> set 20.6896,-88.2017
xcrun simctl privacy <UDID> grant location mx.anahuac.diegoolea.huellas
flutter drive --driver=test_driver/integration_test.dart \
    --target=integration_test/recorrido_app_test.dart --keep-app-running -d <UDID>
```

## 9. Pruebas realizadas

| Tipo de prueba | Herramienta | Cantidad | Resultado |
|---|---|---|---|
| Servidor: rutas, reglas de negocio, restricciones del esquema, errores, documentación y peticiones simultáneas | pytest sobre huellas_test, creada desde schema.sql | 213 | Todas pasan |
| App: reglas de negocio, modelos, migración, repositorios SQLite, cliente HTTP, sincronización, exportación, bitácora y pantallas | flutter test (unitarias y de widgets) | 131 (y 1 saltada) | Todas pasan; la saltada es la prueba contra el servidor real, que se corre aparte (fila siguiente) |
| App contra el servidor real (FastAPI y PostgreSQL) | flutter test --tags backend | 13 | Todas pasan |
| Análisis estático de la app | flutter analyze | - | Sin problemas |
| Recorrido completo de la app | integration_test en el simulador iPhone 17 Pro (iOS 26.5) | 39 capturas y 1 de otra corrida | Pasa; las 40 capturas están en docs/capturas_v2 y en la guía (sección 7) |
| Uso en un teléfono real | iPhone 13 con iOS 27 | 1 sesión | Correcto (sección 9.3) |
| Revisión de código | 4 revisores en la fase F2 y 4 en la fase F3 | 59 hallazgos | Todos corregidos (35 en F2 y 24 en F3) |

### 9.1 Qué cubren las pruebas automáticas

- **Servidor** (`backend/tests/`): una prueba por cada ruta y código de respuesta, por cada regla de negocio que aplica el servidor, por cada restricción de `schema.sql` (CHECK, UNIQUE, cascadas e índices), por los mensajes de error en español y por la documentación OpenAPI. También prueban peticiones simultáneas (RN09, RN13 y fotos) y que los modelos de SQLAlchemy coincidan con las columnas reales de la base. Antes de empezar ejecutan `schema.sql` completo, así que también prueban el script.
- **App** (`test/`): las reglas de negocio puras (`reglas_negocio_test.dart`), la migración de la versión 1 a la 2 (que no cambia ningún dato viejo y que, si falla a la mitad, deja la base v1 como estaba), los repositorios con SQLite real en la Mac, el cliente HTTP con respuestas simuladas (errores, tiempo agotado, HTTPS), la sincronización (RN04 a RN07, RN13 y la bitácora), la exportación, la reducción de la foto y las pantallas principales (formulario, lista, Explorar y Ajustes).
- **App contra el servidor real** (`test/integracion_backend_test.dart`): aquí no hay servidor falso. Comprueban, entre otras cosas, que la huella llega con coordenadas aproximadas y una `foto_url` que se puede descargar, que reenviar el mismo UUID no duplica nada, que otro usuario no puede borrar la huella (403), que al eliminar la entrada también se borra del servidor, que con el servidor apagado la entrada pasa a «error» tras 3 fallos y que la app y el servidor rechazan igual un título de 2 emojis.

### 9.2 Recorrido en el simulador

`integration_test/recorrido_app_test.dart` recorre la app real en el simulador iPhone 17 Pro (iOS 26.5) contra el servidor real en `http://127.0.0.1:8000`, con la base SQLite real, el GPS del simulador y la navegación real. Sólo se simulan, con dobles de prueba: la cámara, la galería y el dictado, porque el simulador no tiene cámara y no puede dictar sin una persona; Face ID, que siempre deja pasar; y la hoja de compartir mientras dura el recorrido (la real se abre al final, Figura 43). El Face ID real se probó aparte.

El recorrido toma 39 capturas, todas en la guía (sección 7). Además del flujo principal (crear y compartir una entrada, Explorar, envío sin conexión y reintento, bitácora, exportación y mapa), también cubre el bloqueo, la validación del formulario, la elección entre cámara y galería, el dictado, los avisos para borrar una entrada y un álbum, el filtro por álbum, la huella de otro usuario sin botón de borrar y «Probar conexión» sin servidor. En cada paso revisa el estado, no sólo la pantalla: por ejemplo, que tras 3 fallos la entrada quede en «error» con 3 intentos, que después de «Reintentar envíos» quede sincronizada y que la exportación escriba un CSV con BOM, encabezado y 7 filas (2059 bytes) y un JSON con 7 entradas (4133 bytes). Al terminar, el simulador queda con 3 álbumes (Viaje a Valladolid, Pueblos mágicos y Playas de Yucatán) y 7 entradas: las 2 compartidas que crea el recorrido y 5 privadas de ejemplo.

La captura 06b (Figura 21) viene de otra corrida, en la que el GPS del simulador no respondió: la app esperó los 15 s y mostró el diálogo «Sin ubicación». Fue una prueba real del límite de RNF04. El recorrido también se grabó en video.

### 9.3 Prueba en un iPhone 13 real

El 29 de noviembre la versión 2.0 (la compilación de las 19:00, anterior a los últimos ajustes de la interfaz) se instaló en un iPhone 13 con iOS 27, encima de la versión del Parcial 2 (sección 7.13):

- La migración de SQLite de la versión 1 a la 2 conservó las entradas del Parcial 2.
- «Probar conexión» fue correcto por Wi-Fi contra `http://<IP de la Mac>:8000`, después de aceptar el permiso de red local (Figura 46). El primer intento falló mientras iOS pedía ese permiso, y la app mostró «Sin conexión», como estaba previsto.
- El alias se registró y Explorar mostró las huellas con sus fotos descargadas del servidor (Figura 47).
- Una entrada compartida con GPS real llegó al servidor con la ubicación redondeada a 3 decimales; en Explorar aparece como «Tuya». Es la tarjeta «Prueba en el iPhone 13» de la Figura 31.

### 9.4 Revisiones de código

Al terminar la fase F2 (servicio web) y la fase F3 (app), el código pasó por una revisión con 4 revisores cada vez. En F2 se corrigieron 35 hallazgos y en F3, 24. Después de cada ronda se volvieron a correr todas las pruebas.

## 10. Correspondencia con la rúbrica

La rúbrica reparte 100 puntos en seis criterios; la documentación y los videos valen la mitad. La tabla indica dónde está la evidencia de cada criterio.

| Criterio | Puntos | Evidencia |
|---|---|---|
| Diseño de la interfaz | 12.5 | Imágenes (fotos propias y del servidor, íconos); ListView en Mis entradas, Ajustes y Bitácora (Figuras 22, 9 y 40); GridView en Álbumes y en el detalle del álbum, y SliverGrid (la variante de GridView dentro de un CustomScrollView) en Explorar (Figuras 28, 29 y 31); rutas con nombre en AppRoutes con paso del id (entrada, álbum y huella remota) y resultados entre pantallas (sección 3.2); formulario con texto (título y «¿Qué pasó hoy?»), número (calificación del día), campo lógico (interruptor «Compartir esta huella») y selector de fecha (Figuras 11 a 18) |
| Funcionalidad con dos gadgets | 12.5 | Cámara y galería (media_service.dart; «Tomar foto» o «Elegir de la galería», Figura 13) y GPS con indicador de progreso y límite de 15 s (location_service.dart, Figuras 19 y 21). El video 1 muestra la cámara y el GPS en el iPhone 13 real (escena 13). Además, micrófono para dictar (Figura 14) y Face ID (Figura 6). En esas capturas la galería, el dictado y Face ID son dobles de prueba (sección 9.2) |
| Integración con servicios web | 12.5 | Servicio web propio con 8 rutas (sección 5): registro (POST /huellas y la foto), consulta (GET /huellas en Explorar, Figuras 31 a 34) y borrado (DELETE /huellas/{id}); base de datos PostgreSQL creada por backend/sql/schema.sql; tiempo de espera de 10 s, reintentos y estado de error (Figuras 35 a 39); errores en español (sección 6) |
| Almacenamiento interno | 12.5 | SQLite versión 2 con albumes, entradas, etiquetas y la tabla de relación, con migración desde el Parcial 2; archivos planos CSV, JSON y sync_log.txt; SharedPreferences para los ajustes (sección 4; Figuras 40 a 43) |
| Documentación | 25 | Este documento: requisitos y reglas de negocio con dónde se cumplen (sección 2), arquitectura (sección 3), almacenamiento, servicios web, manejo de errores, guía de usuario con 42 capturas (sección 7), instalación, pruebas, 5 diagramas (sección 13) y notas de implementación del código (sección 14) |
| Videos | 25 | Tres videos narrados, uno por integrante: funcionamiento de la app, código del almacenamiento local y código de los servicios web y la base de datos. Los nombres de archivo y el guion están en la sección 11 |

## 11. Entregables

| Entregable | Dónde está |
|---|---|
| Documento en PDF | docs/proyecto_final/Huellas2_Documentacion.pdf, generado a partir de DOCUMENTACION.md con generar_pdf.py |
| Código de la app (.dart) | lib/ (50 archivos). Las pruebas están en test/ e integration_test/ |
| Artefactos del servicio web | backend/: app/ (código), scripts/sembrar.py, tests/, requirements.txt, run.sh y README.md |
| Script de la base de datos | backend/sql/schema.sql |
| Notas del código | Cada archivo lleva una línea de comentario que dice para qué sirve; el detalle está en la sección 14 y el código comentado, en el commit 3c4f873 |
| Videos | Tres videos narrados, uno por integrante, que se entregan como archivos aparte: Huellas2_Video1_Funcionamiento.mp4 (funcionamiento de la app), Huellas2_Video2_Almacenamiento_local.mp4 (código del almacenamiento local) y Huellas2_Video3_Servicios_web_y_BD.mp4 (código del servicio web y la base de datos). La grabación sin voz del recorrido automático en el simulador (entrega/videos/recorrido_simulador.mp4) se entrega junto con ellos, porque la carpeta entrega/ no está en git |
| Guion de los videos | docs/proyecto_final/GUION_VIDEOS.md y su PDF, Huellas2_Guion_Videos.pdf |
| Requisitos y diagramas | docs/proyecto_final/: REQUISITOS.md y su PDF, y los diagramas en .dot (fuente de Graphviz) y .png |
| Capturas | docs/capturas_v2/ (simulador) y docs/capturas_iphone_v2/ (iPhone 13) |

## 12. Conclusiones

- Huellas 2.0 cumple los 17 requisitos funcionales, los 10 no funcionales y las 13 reglas de negocio de la versión 1.1, con los dos ajustes que explica la sección 2.5 (RN03 en el servidor y RN06 con 409 o 422). Lo que quedó en «si sobra tiempo» (editar, buscar, renombrar álbumes, colores de etiquetas y la nube) no se implementó.
- La arquitectura por capas del Parcial 2 se pudo extender sin rehacerla: el servicio web entró como dos servicios nuevos, `ApiService` y `SyncService`, detrás de interfaces, y las pruebas los sustituyen por dobles.
- Validar las reglas en los dos lados (en la app, en el servidor y con los CHECK de PostgreSQL) impide que un dato inválido llegue a la base, aunque la app falle o alguien llame a la API directamente.
- Lo más delicado fue la comunicación con el servidor: tiempos de espera, reintentos sin duplicados gracias al UUID y mensajes que dicen qué hacer. La prueba en el iPhone 13 mostró un caso que el simulador no tiene, el permiso de red local de iOS, y confirmó que la migración conserva las entradas reales.
- El siguiente paso sería publicar el servicio en la nube con HTTPS, para no depender de la red local, y agregar la edición y la búsqueda de entradas.

## 13. Diagramas

![Figura 1. Diagrama de implementación: app Flutter en el iPhone y servicio web FastAPI con PostgreSQL 17 en la Mac.](arquitectura.png)
![Figura 2. Modelo de datos: SQLite versión 2 en el teléfono y PostgreSQL en el servidor.](modelo_datos.png)
![Figura 3. Flujo de «Compartir una huella», con reintentos y bitácora.](secuencia_compartir.png)
![Figura 4. Diagrama de clases de la app: pantallas, Dependencias y AppScope, interfaces con sus implementaciones y modelos del dominio.](clases_app.png)
![Figura 5. Capas del servicio web: routers, servicios y modelos.](backend_capas.png)

## 14. Apéndice: notas de implementación del código

El código se entrega con una sola línea de comentario por archivo, que dice para qué sirve. Las explicaciones que antes iban en los comentarios se reunieron en este apéndice: por qué se hizo algo de cierta forma, en qué archivo se aplica cada regla de negocio, qué casos borde se cuidaron y qué revisa cada prueba. No se repite lo que ya explican las secciones 3 a 6. La versión del código con todos sus comentarios sigue en el historial del repositorio, en el commit 3c4f873.

### 14.1 App: núcleo y dominio (lib/core y lib/domain)

#### main.dart, app_routes.dart y app_exception.dart

- `main.dart` pone en español de México los textos de Material (calendario, menús y botones) y registra `AppRoutes.observador`, que avisa a una pantalla cuando se vuelve a ver. Sólo cuenta pantallas completas (`PageRoute`), no diálogos ni menús; Mis entradas lo usa para recargar al regresar.
- `irDesdeDrawer` abre las seis pantallas del menú sin apilarlas: la pila queda siempre como [lista] o [lista, otra], y si se elige la pantalla actual sólo se cierra el menú. Esas pantallas entran con un desvanecimiento; Nueva entrada sube desde abajo, como un formulario modal de iOS.
- `ServidorException.sinRespuesta` (no hubo código HTTP: sin red, URL equivocada o tiempo agotado) indica que conviene dejar la entrada pendiente y reintentar. `rechazoDefinitivo` (409 o 422) la pasa a «error» sin esperar 3 intentos (RN06), porque reenviar lo mismo no serviría.

#### reglas_negocio.dart

- Son funciones puras: no tocan la base ni la red, así que se prueban sin nada más. Cada `validar...` devuelve `null` si el valor es válido o un mensaje en español, y por eso sirve directamente como `validator:` de un `TextFormField`.
- Las constantes de las reglas están juntas al inicio. El máximo de 40 caracteres para el nombre de un álbum no es una regla del documento de requisitos: sólo evita textos enormes en la interfaz.
- RN01 cuenta los caracteres con `runes` (caracteres Unicode) y no con `length` (unidades UTF-16): así un emoji cuenta como 1, igual que en el servidor, que está en Python. Los espacios de los extremos no cuentan.
- RN03 compara sólo el día, no la hora, y el parámetro `hoy` permite fijar la fecha en las pruebas. El patrón del alias (RN09) es el mismo del servidor. `normalizarNombre` (sin espacios en los extremos y en minúsculas) es la única forma de comparar nombres de etiquetas y de álbumes.

#### Modelos y contratos de los repositorios

- `EntradaDiario` es inmutable y no depende de Flutter ni de SQLite. Sus etiquetas no son una columna de `entradas`: vienen de `entrada_etiquetas` y las llena el repositorio, por eso `toMap` no las incluye. `fromMap` lanza `FormatException` si la fecha o el uuid no tienen el formato esperado.
- En `copyWith`, un campo que se pasa como `null` conserva su valor. El ícono de cada `EstadoSync` está en la capa de presentación (`estado_sync_icono.dart`) porque el dominio no depende de Flutter. Dos `Etiqueta` son iguales si tienen el mismo id y nombre: así el formulario marca los chips elegidos.
- `HuellaCompartida` es el objeto `HuellaSalida` del servidor. `fromJson` convierte un campo que falta o que tiene otro tipo en `FormatException`, y la fecha pasa por `toLocal()`: si llega con zona se muestra en la hora del teléfono y, si llega sin zona, ya es hora local.
- En los contratos, `guardar` conserva las etiquetas que ya tenía la entrada si `etiquetaIds` llega en null; `eliminar` sólo borra del teléfono (del servidor se encarga `SyncService.eliminarDelServidor`, RN07), y `dejarDeCompartir(uuid)` deja privada la entrada cuando el usuario borra su huella desde Explorar.

### 14.2 App: datos (lib/data)

#### diario_database.dart

- Abre la base una sola vez. `fabrica` y `ruta` sólo se cambian en las pruebas, que usan SQLite en la Mac con `sqflite_common_ffi`. Una instalación nueva crea directamente el esquema de la versión 2; una actualización migra paso a paso desde la versión instalada.
- En la migración, `uuid` se agrega con `DEFAULT ''` porque SQLite no deja agregar una columna `NOT NULL` sin valor por omisión. Ese `''` nunca se queda guardado: justo después cada fila recibe su UUID, y `DiarioRepositorySqlite.guardar` rechaza una entrada sin uuid.
- SQLite permite agregar una llave foránea con `ALTER TABLE` sólo si su valor por omisión es NULL, como el de `album_id`. Además, `AlbumRepositorySqlite` pone `album_id` en NULL antes de borrar un álbum, así RN11 se cumple igual en una base migrada que en una nueva.

#### Repositorios SQLite

- `obtenerTodas` arma el `WHERE` sólo con los filtros que llegan, y las etiquetas de todas las entradas se leen con un solo JOIN. Los resúmenes de álbumes usan `LEFT JOIN` para que también salgan los álbumes vacíos.
- `guardar` rechaza una entrada sin uuid (RN13) y más de 5 etiquetas sin contar ids repetidos (RN10). Si una etiqueta no existe, falla la llave foránea y la transacción no guarda nada. `eliminar` borra primero el registro y después la foto, que vive fuera de la base.
- Los nombres de álbumes y de etiquetas se comparan en Dart y no con `COLLATE NOCASE`, porque SQLite no iguala las letras con acento («Á» y «á», «Ñ» y «ñ»).

### 14.3 App: servicios (lib/services)

#### sync_service.dart

- `compartir` vuelve a leer la entrada de la base antes de enviarla, para usar el contador de intentos y el valor de «Compartir» más recientes. Si el usuario la borró mientras se enviaban otras (por ejemplo, durante «Reintentar envíos»), ya no se publica.
- Ni eso ni la falta de alias cuentan como intento fallido. Un error inesperado (que no es `AppException`) sí cuenta, queda en la bitácora y llega a la pantalla como `AppException`. Si ni siquiera se puede guardar el estado del fallo, la entrada queda como estaba y se reintentará.
- Un 409 al registrar significa que la huella ya llegó con otro alias. La foto se sube sólo si la entrada tiene una y el servidor todavía no, por ejemplo porque el envío anterior se cortó; la copia temporal se borra después y, si no se puede, iOS la limpia.
- `eliminarDelServidor` vuelve a leer la entrada porque el envío pudo terminar con el detalle abierto. Si nunca llegó al servidor no hay nada que borrar, un 404 cuenta como borrada y un 403 indica que se compartió con otro alias; no lanza excepciones. Escribir en la bitácora nunca interrumpe un envío ni un borrado.

#### api_service.dart

- `salud` acepta una URL para probar una dirección antes de guardarla. La fecha se envía en ISO 8601 con la hora local del teléfono, sin zona, como pide el contrato.
- Cada error tiene su mensaje: `TimeoutException` (más de 10 s); `SocketException`, `ClientException` y cualquier otro `IOException` (sin conexión); `TlsException` (https:// contra el servidor de la Mac, que sólo habla HTTP); `FileSystemException` (no se pudo leer la foto), y un JSON con otra forma, en lugar de un `TypeError`.
- La respuesta se decodifica como UTF-8 a mano, para que los acentos salgan bien aunque el encabezado no traiga `charset`. Si un error no es JSON (por ejemplo, la página de error de otro servidor), se muestra un mensaje genérico con el código.

#### media_service.dart y los demás servicios

- La imagen de `image_picker` vive en una carpeta temporal; por eso se copia a Documentos. `reducirFotoParaServidor` es una función pura (sin plugins) para correrla en un `Isolate` y probarla en la Mac: aplica la etiqueta de orientación (el iPhone guarda algunas fotos «acostadas»), sólo reduce, quita el EXIF y codifica en JPEG con calidad 85; si pasa de 2 MB, baja la calidad de 15 en 15 hasta 25.
- Si el GPS agota los 15 s no se usa la última posición conocida, porque puede ser de otro lugar; ante otro error del GPS sí, si la hay. «Abrir en Google Maps» usa la app si está instalada y, si no, Safari. El dictado prefiere español de México, después cualquier español y al final el idioma del sistema.
- Face ID usa `biometricOnly: false` para aceptar el código del iPhone como respaldo. La bitácora junta en un espacio los saltos de línea del título, que romperían el formato de una línea, y la exportación arma el contenido con funciones puras que se prueban sin escribir archivos.

### 14.4 App: presentación (lib/presentation)

#### Patrón común de las pantallas

- Para recargar, la consulta se asigna dentro de un bloque con llaves (`setState` no debe devolver un `Future`) y se espera ahí mismo: así un error nunca queda como un Future sin manejar, el `FutureBuilder` lo muestra y el `RefreshIndicator` gira hasta que termina. Mientras tanto se siguen viendo los datos anteriores, sin parpadeo.
- Las vistas vacías van dentro de un `ListView` con `AlwaysScrollableScrollPhysics`, para poder deslizar y recargar aunque no haya nada. Álbumes y el detalle de un álbum recargan al regresar, por si se borró una entrada.

#### lista_entradas_screen.dart

- Además de mostrar el diario, envía las entradas compartidas: la recién guardada, las pendientes en silencio (al abrir, después del primer cuadro para poder mostrar avisos, y al volver de segundo plano) y todas con «Reintentar envíos».
- Sólo cuenta como segundo plano el estado `paused`: los diálogos del sistema, como Face ID o los permisos, sólo pasan la app a `inactive`. Un contador de envíos en curso cambia el botón por un indicador y evita lanzar otro reenvío sobre las mismas entradas; se descuenta en un `finally`.
- Los filtros se aplican en la consulta SQL. La pantalla guarda los últimos álbumes que se leyeron bien, para que la barra no se quede sin opciones si una recarga falla; si el álbum filtrado se borró, se quita el filtro.

#### nueva_entrada_screen.dart y los campos del formulario

- Usa `SingleChildScrollView` y no `ListView` para que todos los campos existan aunque no se vean: así el `Form` valida también los que quedaron fuera de la pantalla. Después del primer intento fallido, el título y el texto se revisan mientras se escriben.
- Las etiquetas nuevas no se crean en SQLite hasta que se guarda la entrada, así no quedan sueltas si el usuario cancela. Si queda texto sin agregar, el campo avisa en lugar de perderlo. Se vacía con `clear()` y no con `reset()`, que regresaba al texto de la última reconstrucción del formulario y hacía reaparecer el aviso.
- El selector de álbum usa el valor -1 para «Nuevo álbum…» y, mientras el diálogo está abierto, sigue mostrando el álbum anterior. La fecha guarda el día elegido con la hora actual; el calendario sale en español sólo si están cargadas las traducciones de Material, porque si no, pedir `es_MX` haría fallar el diálogo.
- La calificación acepta sólo dígitos (dos como máximo) y, con el campo vacío, - y + parten de 5. El teclado numérico de iOS no tiene «Listo», así que se cierra al tocar fuera. Al activar «Compartir» se revisa si hay alias para avisar desde ese momento, sin impedir guardar.

#### Detalle, Explorar y Ajustes

- El detalle decide si también borra del servidor con `compartida` y no con el id remoto, porque el envío pudo terminar con la pantalla abierta. Con foto, el título va en blanco sobre un degradado, para que se lea sobre cualquier foto y al contraerse la barra.
- Explorar pide la página siguiente cuando faltan menos de 600 px para el final; si la última falló, espera a que el usuario toque «Reintentar». Si alguien comparte mientras tanto, una huella podría llegar repetida: se omiten las que ya están. Las columnas miden como máximo 220 px (2 en el iPhone), y cada celda mide la foto en 4:3 más el texto, que crece si se agranda la letra.
- Al borrar una huella propia desde Explorar, un 404 cuenta como borrada; el intento se anota en la bitácora y, si la huella también está en el diario (mismo uuid), la entrada se marca como privada. Si alguno de esos dos pasos falla, el borrado sigue.
- «Guardar y registrar» guarda la URL y el alias, registra el alias y envía las pendientes; si el registro falla, lo guardado se queda y el alias se registra al compartir la siguiente huella. Antes de cambiar el alias con huellas ya compartidas pide confirmar: ésas se quedan con el alias anterior y sólo él puede borrarlas (RN08).
- «Probar conexión» usa la URL escrita aunque no esté guardada. Si falla con 127.0.0.1 o localhost, agrega que en el iPhone esa dirección es el propio teléfono. La versión que muestra es la de la API (1.0), no la de la app (2.0).

#### Otras pantallas y widgets

- La pantalla de bloqueo se reemplaza por la lista (`pushReplacementNamed`), así «atrás» no regresa a ella. Para desactivar el bloqueo en Ajustes se pide verificar la identidad primero.
- Las fotos de la lista y del álbum llevan el mismo `Hero` que el detalle, para que la foto «vuele» a esa pantalla. El mapa es de OpenStreetMap, sin clave de API; con varios puntos la cámara se ajusta para que se vean todos y sin puntos se centra en Mérida.

### 14.5 Pruebas de la app (test/ e integration_test/)

#### Dobles de prueba y pruebas unitarias

- `ApiFalsa` responde como el servidor o falla a propósito (`fallarCon` en todas las llamadas, `fallarRegistroUnaVez` en el siguiente registro). `ApiQueRevienta` lanza un error que no es `AppException`, como el de escribir https:// contra un servidor HTTP, para revisar que la app no se atore. Los repositorios en memoria se comportan como los de SQLite.
- `reglas_negocio_test.dart`: un título de 2 emojis mide 4 en UTF-16 pero son 2 caracteres, y la app lo rechaza igual que el servidor; 60 emojis caben y 61 no.
- Las pruebas de migración parten del esquema exacto de la versión 1. Revisan fila por fila que no cambie ningún dato, que la llave foránea agregada con `ALTER TABLE` funcione, que la base se migre una sola vez aunque la lista y el reenvío automático la pidan al mismo tiempo, y que un fallo provocado al final deshaga toda la migración.
- `sync_service_test.dart`: manda la base aunque el objeto diga «compartida»; 409 y 422 dejan la entrada en «error» con 1 intento; el reenvío automático no toca las entradas en «error» y el botón sí; si el detalle se abrió antes de que terminara el envío, el DELETE sí se manda.
- `revision_ui_test.dart` y `revision_capturas_test.dart` reproducen, cada prueba, un hallazgo ya corregido de las revisiones: por ejemplo, los filtros cortados («Todos los án…»), el -1 que se veía detrás del diálogo de álbum o el aviso de etiqueta que reaparecía.

#### integracion_backend_test.dart

- No corre con `flutter test` normal: necesita la etiqueta `backend` y la URL del servidor (sección 8.5). Borra del servidor las huellas que crea. Quita el `HttpOverrides` del binding de pruebas, que responde 400 a toda petición para que ninguna prueba use la red por accidente.
- Genera una foto de 4000 x 3000 de más de 2 MB, que el servidor rechazaría (413) si la app no la redujera, y revisa que la copia reducida se borre y que la original quede intacta. Simula un corte justo después de `POST /huellas` y revisa que el reenvío no duplique la huella ni pierda la foto. Para el tiempo agotado usa un servidor que acepta la conexión y nunca responde.

#### Recorrido y video 1

- Los dobles dan tiempo a ver cada paso: en el recorrido, Face ID deja pasar después de unos 3.5 s, y el GPS hace una pausa antes de pedir la posición. Se dibujan todos los cuadros (`fullyLive`) para que el video muestre las animaciones completas.
- Las capturas viajan al driver todas juntas al final. El simulador las entrega en PNG de 16 bits por canal y la respuesta era tan grande que se cortaba la conexión, así que cada una se vuelve a guardar como PNG de 8 bits en otro `Isolate`.
- `video1_test.dart` imprime el inicio y el fin de cada escena con la hora de la Mac en microsegundos para cortar el video. El orquestador apaga y prende el servidor de verdad en las escenas 9 a 11, y la prueba espera a que `/salud` lo confirme. Las fotos de demostración son ilustraciones de Yucatán dibujadas con Pillow (`generar_demo_fotos.py`), no fotos de terceros.

### 14.6 Servicio web (backend/app)

#### config.py, database.py y errores.py

- Cualquier valor de la configuración se cambia con una variable de entorno o con `backend/.env`, que no se sube a git. `pool_pre_ping` revisa que la conexión siga viva, así la primera petición no falla si PostgreSQL se reinició. Los límites de 3 s y 5 s existen porque la app espera 10 s (RNF04) y debe recibir un 503 con mensaje, no quedarse colgada.
- Los servicios no saben de HTTP: lanzan excepciones de negocio y cada una trae su código. `ErrorDeRegla` es un `ValueError` para que Pydantic lo convierta en 422, y una clase propia distingue estos mensajes de los `ValueError` en inglés de FastAPI o Pydantic.
- El código nunca lanza `HTTPException`. Los errores que FastAPI genera por su cuenta (ruta inexistente, método no permitido, multipart mal formado) vienen en inglés y se reemplazan según el código; el 405 conserva el encabezado `Allow`.
- Redes de seguridad: un choque de integridad responde 409; un dato que PostgreSQL no admite (un número que no cabe en INTEGER) responde 422, porque es culpa de la petición; una consulta cancelada a los 5 s responde 503. La traza completa queda en la consola del servidor y al cliente sólo le llega el mensaje.

#### schemas.py

- Los textos se recortan antes de validarlos (`str_strip_whitespace`), así «  ab  » no cuenta como un título de 6 caracteres. Se rechaza el carácter NUL, que PostgreSQL no puede guardar (antes provocaba un 503).
- La fecha debe llegar como texto ISO 8601, no como número de segundos desde 1970; si trae zona horaria se pasa a la hora local del servidor, porque la columna es `TIMESTAMP` sin zona.
- Los ids se validan hasta 2 147 483 647, el máximo de INTEGER, para responder 422 en español y no un error de la base. `usuario_id` es estricto porque, en modo laxo, `true` valdría 1 y la huella quedaría a nombre del usuario 1. En `GET /huellas`, `?animo=` vacío significa «sin filtro».

#### servicios/ y routers/

- No hay contraseñas: si el alias ya existe se devuelve el mismo registro, así quien reinstala la app recupera su id. Si dos registros del mismo alias, o dos envíos del mismo UUID, llegan juntos, el índice único rechaza el segundo y se resuelve como si el registro ya existiera (RN09 y RN13).
- La lista trae el autor y la foto en una sola consulta (`joinedload`) y desempata por id para que la paginación no repita ni salte huellas. Al borrar se bloquea la fila, por si se está subiendo su foto, y el archivo se borra después del commit.
- Fotos: se aceptan JPEG, MPO (un JPEG con varias imágenes que producen algunos iPhone) y PNG. El límite de 50 megapíxeles evita que un PNG de 2 MB declare 30 000 x 30 000 píxeles y ocupe gigas de memoria (413). La ruta lee como máximo 2 MB más 1 byte, lo justo para saber si se pasa. Si el EXIF viene dañado, la foto se guarda sin girar.
- El guardado sigue un orden: archivo temporal con nombre único en la misma carpeta, commit y `os.replace` al nombre final, que es atómico. Si la base o el disco fallan, la foto anterior queda intacta y no quedan archivos sueltos. `GET /salud` usa `to_regclass` para detectar una base sin las tablas de `schema.sql`.
- `models.py` no crea tablas: `create_all()` las crearía sin los CHECK ni el índice sobre `lower(alias)`, que sólo están en `schema.sql`. `test_esquema.py` revisa que las columnas de los modelos y las de la base coincidan.

### 14.7 Scripts y pruebas del servidor (backend/)

- `run.sh` busca la IP de Wi-Fi en `en0` y, si no, en `en1`, y acepta `--reload`, `PUERTO` y `HUELLAS_VENV`. `sembrar.py` pasa los datos por los mismos servicios que la API, así que cumplen las reglas; cada huella tiene un UUID fijo, por eso se puede correr varias veces sin duplicar, y sus imágenes miden más de 800 px para que se vea la reducción.
- `conftest.py` sólo corre sobre una base cuyo nombre termina en `_test`, porque `schema.sql` borra las tablas. Un candado de PostgreSQL (advisory lock) hace que una segunda corrida de pytest espere a la primera en lugar de borrarle los datos. Cada prueba empieza con las tablas vacías y los ids desde 1.
- Peticiones simultáneas: se simula que otra petición guardó el mismo UUID o alias justo después de la consulta, para que el INSERT choque con el UNIQUE, y también se lanzan varias peticiones en hilos que salen a la vez.
- Fotos: se aceptan exactamente 2 MB pero no 2 MB más 3 bytes; 8000 x 8000 y 14 000 x 14 000 píxeles (pocos KB, cientos de MB al abrirlas) responden 413; un disco lleno a media escritura no deja ni la foto ni el temporal, y un archivo fuera de la carpeta de fotos nunca se sirve.
- Fechas: 23 horas en el futuro todavía entra, y una prueba fija la zona horaria de Mérida (UTC-6) para que el resultado sea el mismo en cualquier máquina. La base caída se simula con un puerto donde no hay nadie; una tabla bloqueada más de 5 s responde 503 antes de los 10 s de la app.

### 14.8 Base de datos (backend/sql/schema.sql)

- Las tablas se borran en orden inverso a sus dependencias (fotos, huellas y usuarios) con `CASCADE`. `GENERATED ALWAYS AS IDENTITY` es la forma estándar de SQL para un id autoincremental, equivalente a `SERIAL`.
- Un UNIQUE normal sobre `alias` distinguiría mayúsculas; por eso se usa un índice único sobre `lower(alias)` (RN09).
- `NUMERIC(6,3)` admite de -999.999 a 999.999, y los CHECK limitan la latitud a ±90 y la longitud a ±180. El CHECK del título cuenta los caracteres sin los espacios de los extremos (`btrim`). El índice por fecha evita ordenar toda la tabla en cada consulta de Explorar.
