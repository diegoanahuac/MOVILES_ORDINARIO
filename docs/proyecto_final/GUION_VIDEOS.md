# Huellas 2.0 · Guion de los videos

Proyecto Final de Programación de Dispositivos Móviles (SIS3403), Universidad Anáhuac Mayab.
Profesor: Fernando de Jesús Martínez Chacón.
Equipo: Diego Kamil Olea Ruiz, Enrique López Cruz y Rodrigo Sánchez González.
Versión 1.0 · 30 de noviembre de 2026 · Entrega final.

## 1. Cómo usar este guion

La rúbrica asigna 25 de 100 puntos a los videos: funcionamiento de la app, código del almacenamiento local y código de los artefactos web y la base de datos. Proponemos tres videos de 4 a 6 minutos, uno por parte, grabados con QuickTime (pantalla y micrófono) y con la voz de cada integrante.

| Video | Tema | Lo graba (sugerido) | Duración |
|---|---|---|---|
| 1 | Funcionamiento de la app: diario, compartir, Explorar, sin conexión y exportar | Diego Kamil Olea Ruiz | 6:00 aprox. |
| 2 | Código del almacenamiento local: SQLite, archivos planos y SharedPreferences | Enrique López Cruz | 5:45 aprox. |
| 3 | Código del servicio web (FastAPI) y de la base de datos (PostgreSQL) | Rodrigo Sánchez González | 6:00 aprox. |

La asignación es sólo una sugerencia y pueden cambiarla; lo importante es que cada quien grabe con su voz una parte. Si cambian a la persona, cambien también el nombre en la presentación de su video.

Cada escena trae tres cosas:

- **Tiempo aproximado**, en el título de la escena.
- **En pantalla:** qué se ve. Si es la app, la pantalla y lo que se toca; si es código, el archivo y el rango exacto de líneas. Para ir a una línea en VS Code: Ctrl + G.
- **Se dice:** el texto en recuadro, para leer en voz alta.

Los números de línea corresponden a la rama `proyecto-final` al 30 de noviembre de 2026. Junto a cada rango va el nombre de la función o clase: si alguien cambia el código antes de grabar y las líneas se mueven, búsquenla por su nombre con Cmd + Shift + O en VS Code.

Los tiempos están calculados a unas 140 palabras por minuto, un ritmo tranquilo. No hace falta leer palabra por palabra: si se traban, sigan con sus propias palabras. Es mejor hablar despacio y dejar que se vea lo que pasa en pantalla que correr para que quepa todo.

<!-- salto -->

## 2. Video 1 · Funcionamiento de la app

### Objetivo

Mostrar que la app cumple los requisitos funcionales: diario local con foto, GPS, álbumes y etiquetas; la cámara y el GPS en un iPhone real; compartir una entrada con el servidor; consultar en Explorar lo que hay en la base de datos; qué pasa cuando no hay conexión y cómo se recupera; y exportar el diario a archivos planos.

### Duración

6:00 aproximadamente. Si se pasan de 6 minutos, quiten los pasos opcionales de las escenas 7 y 10 y el filtro de ánimo de la escena 8. No quiten la escena 13: es la única que muestra la cámara, uno de los dos gadgets que pide la rúbrica.

### Preparación

- **Dónde se graba.** Recomendamos el simulador (iPhone 17 Pro): los datos y la ubicación son de demostración y se puede apagar el servidor sin tocar la red. La escena 13 se graba en el iPhone 13 real, por cable, porque el simulador no tiene cámara.
- **Servidor.** En una Terminal con letra grande y prompt corto (`PROMPT='%1~ $ '`, para que no salga el usuario), desde la carpeta del proyecto, corran `backend/run.sh` y déjenla visible junto al simulador; a mitad del video se detiene con Ctrl + C y se vuelve a arrancar.
- **Ubicación del simulador.** Features > Location > Custom Location… con un lugar público, por ejemplo 20.6896, -88.2017 (parque principal de Valladolid).
- **Face ID del simulador.** Features > Face ID > Enrolled activado. Cuando la app pida Face ID: Features > Face ID > Matching Face.
- **Ajustes de la app.** URL del servidor `http://127.0.0.1:8000` y un alias (por ejemplo `diego`) ya registrado.
- **Datos.** El recorrido de las capturas deja en el simulador 3 álbumes (Viaje a Valladolid, Pueblos mágicos y Playas de Yucatán) y 7 entradas con foto: 5 privadas de ejemplo (Ek Balam, Calzada de los Frailes, Chichén Itzá, Izamal y Progreso) y 2 compartidas, "Cenote Zací en Valladolid" y "Cena en el parque principal". Sirven para que la lista, los álbumes y el mapa no se vean vacíos. Para la foto nueva, arrastren un JPG a la ventana del simulador: se guarda en Fotos.
- **Nombres repetidos.** Las escenas 4 y 10 vuelven a crear las entradas "Cenote Zací en Valladolid" y "Cena en el parque principal". Antes de grabar, con el servidor encendido, borren esas dos entradas desde su detalle, con el bote de basura (así también se borran del servidor y no salen repetidas en Explorar). No borren el álbum "Viaje a Valladolid": la escena 7 lo abre. Quedan 5 entradas y 3 álbumes. Si ensayan la escena 5, borren después el álbum "Cenotes de Yucatán"; si no, al grabar sale "Ya tienes un álbum llamado...".
- **Huella del iPhone.** Con el alias `diego`, Explorar muestra como "Tuya" la huella "Prueba en el iPhone 13". Es la que se envió desde el iPhone 13 real en la prueba del 29 de noviembre y se queda como demostración: no la borren. Se puede abrir en el video.
- **Tamaño.** Simulador en Window > Physical Size, o lo bastante grande para leer los textos. Graben sólo la parte de la pantalla con el simulador y la Terminal.
- **Bloqueo al empezar.** La app sólo se bloquea al abrirse de cero. Con todo listo, ciérrenla (en una Terminal: `xcrun simctl terminate booted mx.anahuac.diegoolea.huellas`) y vuelvan a abrirla tocando su ícono justo antes de grabar: aparece "Tu diario es privado." con Face ID esperando. No elijan Matching Face hasta la escena 2.

### Escenas

#### Escena 1 · 0:00 a 0:25 · Presentación

**En pantalla:** el simulador con la pantalla de bloqueo de Huellas ("Tu diario es privado." y el aviso de Face ID esperando; no lo aprueben todavía). A un lado, la Terminal con `run.sh` corriendo.

**Se dice:**

> Hola, somos Diego Olea, Enrique López y Rodrigo Sánchez, y este es Huellas 2.0, nuestro Proyecto
> Final. Huellas es un diario personal con foto, voz y ubicación que se guarda en el teléfono; en esta
> versión también permite compartir algunas entradas con un servidor propio y ver las de otras
> personas.

#### Escena 2 · 0:25 a 0:45 · Bloqueo y menú

**En pantalla:** Features > Face ID > Matching Face; se abre "Mis entradas". Señalar los filtros "Ánimo: todos" y "Álbum: todos". Abrir el menú lateral (tres rayas): Mis entradas, Álbumes, Explorar, Mapa de recuerdos, Ajustes, Acerca de.

**Se dice:**

> Al abrir, la app pide Face ID o el código del teléfono, porque el diario es privado. Ya adentro
> vemos Mis entradas, de la más reciente a la más antigua, con filtros por ánimo y por álbum. El menú
> lateral lleva a las demás pantallas.

#### Escena 3 · 0:45 a 1:20 · Ajustes: servidor y alias

**En pantalla:** Ajustes, sección Servidor. "URL del servidor" con `http://127.0.0.1:8000` (debajo, la ayuda con la URL del simulador y la del iPhone) y "Alias" con `diego`. Tocar "Guardar y registrar": aparece "Registrado como @diego (usuario N)." y el aviso "Listo: compartes como @diego." Tocar "Probar conexión": diálogo "Conexión correcta" con "Servidor: en línea", "Base de datos: conectada" y "Versión de la API: 1.0". Tocar "Aceptar".

**Se dice:**

> Para compartir, primero le decimos a la app dónde está el servidor: en el simulador es la misma Mac;
> en un iPhone, la IP de la Mac en la red Wi-Fi. Escribimos nuestro alias, el nombre con el que nos
> ven los demás, y tocamos Guardar y registrar. Con Probar conexión confirmamos que el servidor y la
> base de datos responden.

#### Escena 4 · 1:20 a 1:55 · Nueva entrada: foto, texto, ánimo, calificación y fecha

**En pantalla:** "Mis entradas" > botón "Nueva entrada". Tocar "Guardar" con el formulario vacío para que se vean los errores en rojo ("Ponle un título", "Escribe o dicta algo"). Tocar "Agregar foto (cámara o galería)" > "Elegir de la galería" y elegir la foto. Escribir el título (por ejemplo "Cenote Zací en Valladolid") y el texto en "¿Qué pasó hoy?". Señalar el botón del micrófono. En "¿Cómo te sentiste?" elegir Feliz. "Calificación del día (1 a 10)": 9. Tocar "Fecha" y mostrar el calendario en español: si graban el 29, el 30 sale en gris; si graban el 30, la flecha al mes siguiente está desactivada. Elegir ayer o dejar hoy: con una fecha anterior a ayer, la entrada nueva ya no queda primera en la lista.

**Se dice:**

> Ahora escribimos una entrada. Si intentamos guardarla vacía, la app marca en rojo lo que falta.
> Agregamos una foto: aquí la elegimos de la galería; la cámara del iPhone la vemos al final. Ponemos el
> título y el texto, que también se puede dictar. Elegimos el ánimo, calificamos el día del 1 al 10 y
> escogemos la fecha en un calendario que no deja elegir días futuros.

#### Escena 5 · 1:55 a 2:30 · Álbum, etiquetas, compartir y guardar

**En pantalla:** en "Álbum" elegir "Nuevo álbum…", escribir el nombre "Cenotes de Yucatán" y la descripción "Fin de semana en Valladolid", y tocar "Crear". En "Agregar etiqueta" escribir "viaje" y "cenote". Activar "Compartir esta huella". Tocar "Guardar": se ve "Obteniendo tu ubicación GPS…" y luego "Guardando entrada…". De regreso en la lista aparece el aviso "Huella compartida" y la tarjeta con la nube verde.

**Se dice:**

> Desde el formulario creamos el álbum Cenotes de Yucatán y agregamos un par de etiquetas, hasta cinco
> por entrada. Activamos Compartir esta huella: sólo esta entrada sale del teléfono, con nuestro alias
> y una ubicación aproximada. Al guardar, la app obtiene el GPS, guarda la entrada en el teléfono y la
> envía al servidor: aparece Huella compartida y la nube verde.

#### Escena 6 · 2:30 a 2:50 · Detalle de la entrada

**En pantalla:** tocar la entrada nueva. Se ve la foto, el texto, los chips de ánimo, calificación, álbum y etiquetas, y la tarjeta "Compartida: Otras personas pueden verla en Explorar." Bajar hasta "Dónde estabas", con el mapa y el botón "Abrir en Google Maps".

**Se dice:**

> En el detalle vemos la foto, el texto, el ánimo, la calificación, el álbum y las etiquetas, y esta
> tarjeta indica que la entrada está compartida. Abajo está el mapa del lugar donde estábamos, con un
> botón para abrirlo en Google Maps.

#### Escena 7 · 2:50 a 3:10 · Álbumes

**En pantalla:** menú > Álbumes: cuatro tarjetas con portada y número de entradas (Viaje a Valladolid, Pueblos mágicos, Playas de Yucatán y el nuevo Cenotes de Yucatán). Abrir "Viaje a Valladolid": su descripción ("Puente de noviembre") y la cuadrícula con sus 3 fotos. Opcional: menú de tres puntos de una tarjeta > Eliminar álbum, mostrar el aviso de que sus entradas quedan "sin álbum" y tocar Cancelar.

**Se dice:**

> En Álbumes vemos cada álbum con su portada y cuántas entradas tiene, y al abrir uno, sus fotos en
> cuadrícula. Si borramos un álbum, sus entradas se quedan sin álbum, no se pierden.

#### Escena 8 · 3:10 a 3:40 · Explorar

**En pantalla:** menú > Explorar: cuadrícula con las huellas del servidor; las propias llevan "Tuya", entre ellas la que se acaba de compartir. Deslizar la cuadrícula hasta el final y volver arriba. Tocar un filtro de ánimo (por ejemplo Feliz) y regresar a "Todas". Abrir una huella del sembrado (por ejemplo "Atardecer en el malecón de Progreso"): foto, @alias, ánimo, calificación y "Ubicación aproximada" con el mapa y la nota "Se comparte redondeada a unos 100 m…". También pueden abrir "Prueba en el iPhone 13", la huella que llegó desde un teléfono real.

**Se dice:**

> Explorar consulta el servidor y muestra las huellas que compartieron todos los usuarios. Aquí está
> la que acabamos de compartir: dice Tuya. La cuadrícula se desplaza y arriba podemos filtrar por
> ánimo. Al tocar una vemos quién la compartió, su texto, su foto y un mapa con la ubicación
> aproximada: las coordenadas se guardan con tres decimales, unos cien metros, para no exponer el
> lugar exacto.

#### Escena 9 · 3:40 a 4:05 · Sin servidor: error en Explorar

**En pantalla:** en la Terminal de `run.sh`, Ctrl + C. En Explorar, tocar "Actualizar" (flecha circular, arriba a la derecha): aparece "No se pudo conectar con el servidor", el mensaje "No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes." y los botones "Reintentar" y "Revisar ajustes".

**Se dice:**

> Ahora veamos qué pasa si no hay conexión. Detenemos el servidor y actualizamos Explorar. La app no se
> cae: nos dice que no pudo conectar con el servidor, qué revisar, y nos da dos botones, Reintentar y
> Revisar ajustes.

#### Escena 10 · 4:05 a 4:40 · Entrada pendiente y tres intentos

**En pantalla:** menú > Mis entradas > "Nueva entrada". Título "Cena en el parque principal", un texto corto, "Compartir esta huella" activo, "Guardar". Aparece el aviso rojo "Sin conexión: se guardó y se enviará después." y arriba a la derecha la nube con el número 1. Tocar esa nube ("Reintentar envíos") dos veces; cada vez sale "No se pudo enviar: sin conexión con el servidor". Tras el tercer fallo, la tarjeta muestra la nube roja tachada. Opcional: abrir la entrada para ver "Error al enviar: No se pudo enviar (3 intentos)…".

**Se dice:**

> Escribimos otra entrada con Compartir activo. Se guarda en el teléfono de todos modos, y el aviso
> dice que se enviará después. Arriba aparece un botón con los envíos pendientes. Cada
> vez que lo tocamos sin servidor cuenta un intento; tras tres, la entrada pasa a Error al enviar y
> espera a que pidamos reintentar.

#### Escena 11 · 4:40 a 5:10 · Se recupera la conexión y bitácora

**En pantalla:** en la Terminal, flecha arriba y Enter para arrancar `run.sh` otra vez. En la app, tocar la nube: aviso "Se envió 1 huella" y la tarjeta cambia a nube verde. En Ajustes > "Bitácora de sincronización": "Envío" con PENDIENTE intento 1 y 2, ERROR intento 3 y OK con el id remoto.

**Se dice:**

> Encendemos de nuevo el servidor y tocamos Reintentar envíos: ahora sí se envió. La app también
> reintenta sola las pendientes al abrirse y al volver del segundo plano. Todo queda en la bitácora de
> sincronización, en Ajustes: los tres intentos fallidos con su motivo y el envío correcto con el id
> que le dio el servidor.

#### Escena 12 · 5:10 a 5:35 · Exportar y Mapa de recuerdos

**En pantalla:** Ajustes > "Exportar a CSV": se abre la hoja de compartir de iOS. Cerrarla: aviso "N entradas exportadas a Documentos/exportaciones/huellas_AAAAMMDD.csv". Lo mismo con "Exportar a JSON". Después, menú > Mapa de recuerdos: arriba dice cuántos recuerdos hay en el mapa y que al tocar un marcador se abre la entrada.

**Se dice:**

> En Ajustes también exportamos el diario a archivos planos. Exportar a CSV escribe el archivo y abre
> la hoja de compartir de iOS, para mandarlo por AirDrop o correo o guardarlo en Archivos; JSON hace
> lo mismo con una copia completa. Y el Mapa de recuerdos junta nuestras entradas con ubicación.

#### Escena 13 · 5:35 a 6:00 · En un iPhone 13 real: cámara y GPS

**En pantalla:** la grabación del iPhone 13 por cable (paso 6 de "Cómo grabar con QuickTime"). Antes de pulsar Grabar, desbloqueen la app y abran "Nueva entrada": después de Face ID la app siempre abre en Mis entradas, que en el iPhone tiene el diario personal. Si iOS todavía no tiene los permisos de cámara y ubicación de Huellas, denlos en un ensayo sin grabar. Ya grabando: tocar "Agregar foto (cámara o galería)" > "Tomar foto", fotografiar algo neutro (por ejemplo una taza) y tocar "Usar foto"; escribir un título y un texto corto, sin bajar hasta Álbum ni Etiquetas, y dejar "Compartir esta huella" apagado, como viene. Tocar "Guardar" y dejar que se vea "Obteniendo tu ubicación GPS…". La app vuelve a Mis entradas en un segundo, así que no intenten detener la grabación a tiempo: después, con Edición > Recortar, corten el clip en el último cuadro con "Obteniendo tu ubicación GPS…" o "Guardando entrada…" y revisen cuadro por cuadro (pausa y flechas) que no quede nada de Mis entradas. Sin grabar, borren esa entrada. Si sobra tiempo, cierren con la captura `docs/capturas_iphone_v2/01_conexion_correcta_iphone.jpg` en Vista Previa.

**Se dice:**

> En un iPhone 13 real la foto se toma con la cámara y, al guardar, la app obtiene la ubicación con
> el GPS del teléfono. También comprobamos que se conservaron las entradas del Parcial 2 y que, por
> Wi-Fi, la app se conecta con el servidor y Explorar muestra sus fotos. Gracias por ver este video.

Si de plano no pueden grabar el iPhone, cierren la escena 12 con: "Eso es Huellas 2.0 funcionando. Gracias por ver este video." En ese caso, la cámara sólo queda descrita en el documento.

<!-- salto -->

## 3. Video 2 · Código del almacenamiento local

### Objetivo

Explicar con el código cómo guarda datos la app dentro del teléfono: la base SQLite versión 2 (tablas, migración desde el Parcial 2, repositorios, transacción de etiquetas y las reglas RN10 y RN11), los archivos planos (exportación a CSV y JSON y la bitácora `sync_log.txt`, mostrando los archivos reales) y SharedPreferences.

### Duración

5:45 aproximadamente. Si se pasan de 6 minutos, en la escena 7 no muestren la línea 70 y en la 9 muestren sólo el CSV en la Terminal.

### Preparación

- **VS Code** con el proyecto abierto y la letra grande: Cmd + = dos o tres veces, o `editor.fontSize` en 18 a 20. Cierren las pestañas que no se usan y oculten la barra lateral cuando muestren código (Cmd + B).
- **Simulador** con la app abierta y algunas entradas, al menos una compartida (si ya grabaron el video 1, sirve tal como quedó). La bitácora debe tener líneas.
- **Terminal** con letra grande (Cmd + = varias veces) y un prompt corto, para que no salga el usuario ni la ruta completa: `PROMPT='%1~ $ '`. Antes de grabar, dejen la Terminal ya en la carpeta de la app del simulador:

```
APP=$(xcrun simctl get_app_container booted mx.anahuac.diegoolea.huellas data)
cd "$APP/Documents"
ls
```

Deben verse `huellas.db`, `sync_log.txt`, `exportaciones` y `fotos`. Ahí, en Documentos, sqflite guarda la base en iOS.

### Escenas

#### Escena 1 · 0:00 a 0:20 · Presentación

**En pantalla:** VS Code con el árbol de `lib/`: `core`, `domain`, `data`, `services`, `presentation`.

**Se dice:**

> Hola, soy Enrique López. En este video explicamos el código del almacenamiento local de Huellas, es
> decir, lo que se guarda dentro del teléfono: una base de datos SQLite para el diario, archivos
> planos para exportar y para la bitácora, y SharedPreferences para los ajustes.

#### Escena 2 · 0:20 a 0:45 · Capas: interfaz del repositorio y dependencias

**En pantalla:** `lib/domain/repositories/diario_repository.dart`, líneas 8 a 44 (interfaz `DiarioRepository`). Después `lib/core/dependencias.dart`, líneas 62 a 73 (`Dependencias.produccion`).

**Se dice:**

> El código está por capas. Las pantallas no usan SQLite directamente: usan interfaces como
> DiarioRepository, que sólo dice qué operaciones hay. La implementación con SQLite está en la capa de
> datos, y en dependencias.dart se crea una sola base de datos que comparten los repositorios de
> entradas, álbumes y etiquetas.

#### Escena 3 · 0:45 a 1:25 · Esquema de SQLite, versión 2

**En pantalla:** `lib/data/datasources/diario_database.dart`, líneas 13 a 50 (clase `DiarioDatabase`: versión 2, `onCreate`, `onUpgrade` y `PRAGMA foreign_keys`). Luego líneas 52 a 80 (`_crear`, tabla `entradas`) y 131 a 163 (`_crearTablaAlbumes` y `_crearTablasEtiquetas`).

**Se dice:**

> DiarioDatabase abre la base huellas.db una sola vez; el esquema está en la versión 2. Al abrir,
> SQLite llama a onCreate en una instalación nueva, o a onUpgrade si había una versión anterior, y en
> cada conexión encendemos las llaves foráneas.
>
> Hay cuatro tablas. Entradas agrega en esta versión el uuid, la calificación, si está compartida, el
> álbum, el estado de sincronización, el id remoto y cuántos intentos de envío fallaron. Además están
> álbumes, etiquetas y
> entrada_etiquetas, la relación de muchos a muchos, que se limpia sola con ON DELETE CASCADE.

#### Escena 4 · 1:25 a 2:10 · Migración de la versión 1 a la 2

**En pantalla:** `diario_database.dart`, líneas 82 a 129 (`_migrar` y `_migrarDe1a2`). Señalar el `ALTER TABLE` (línea 114), el lote de UUID (líneas 118 a 124) y el índice al final (línea 127). Al final, `test/migracion_test.dart`.

**Se dice:**

> Lo más delicado fue la migración. En el Parcial 2 la base estaba en la versión 1, sólo con la tabla
> de entradas, y al actualizar nadie debe perder su diario. migrarDe1a2 crea la tabla de álbumes y
> agrega las columnas nuevas con ALTER TABLE, que pone un valor por omisión en las filas viejas. Luego
> genera un UUID distinto para cada entrada, en un solo lote, y al final crea el índice único. Lo
> probamos en un iPhone 13 real con entradas del Parcial 2 y se conservaron todas; además, la
> migración tiene sus propias pruebas automáticas.

#### Escena 5 · 2:10 a 2:40 · Repositorio de entradas: consultas

**En pantalla:** `lib/data/repositories/diario_repository_sqlite.dart`, líneas 24 a 55 (`obtenerTodas`) y 208 a 226 (`_etiquetasPorEntrada`, con el JOIN).

**Se dice:**

> El repositorio traduce entre objetos de Dart y filas de la tabla. obtenerTodas arma el WHERE sólo
> con los filtros que llegan, usa parámetros con signo de interrogación en lugar de pegar texto en el
> SQL y ordena por fecha. Las etiquetas se leen con un JOIN. Si SQLite falla, el error se convierte en
> un mensaje en español.

#### Escena 6 · 2:40 a 3:10 · Transacción de etiquetas (RN10)

**En pantalla:** `diario_repository_sqlite.dart`, líneas 72 a 110 (`guardar`, con `db.transaction` en la línea 87). Después `lib/data/repositories/etiqueta_repository_sqlite.dart`, líneas 28 a 48 (`crearOObtener`).

**Se dice:**

> Para guardar usamos una transacción. Primero se revisa la regla 10, máximo cinco etiquetas. Dentro
> de la transacción se inserta o actualiza la entrada y se reemplazan sus etiquetas; si algo falla a
> la mitad, no se guarda nada. Antes, crearOObtener reutiliza una etiqueta si ya existe con el mismo
> nombre, sin importar mayúsculas; eso se compara en Dart porque SQLite sólo iguala mayúsculas y
> minúsculas sin acento: para SQLite, Ñ y ñ son letras distintas.

#### Escena 7 · 3:10 a 3:30 · Borrar un álbum sin borrar sus entradas (RN11)

**En pantalla:** `lib/data/repositories/album_repository_sqlite.dart`, líneas 97 a 112 (`eliminar`). Si da tiempo, `diario_database.dart`, línea 70 (`ON DELETE SET NULL`).

**Se dice:**

> La regla 11 dice que al borrar un álbum sus entradas no se borran. En una transacción, el
> repositorio primero deja esas entradas sin álbum y después borra el álbum; además, la llave foránea
> tiene ON DELETE SET NULL.

#### Escena 8 · 3:30 a 3:50 · La base real del simulador

**En pantalla:** la Terminal, en la carpeta Documentos de la app:

```
sqlite3 -readonly huellas.db ".tables"
sqlite3 -readonly huellas.db "PRAGMA user_version;"
sqlite3 -readonly -header -column huellas.db \
  "SELECT id, titulo, compartida, estado_sync, remote_id FROM entradas;"
```

**Se dice:**

> Esta es la base real del simulador. Con sqlite3 vemos las cuatro tablas, que la versión del esquema
> es la 2, y las entradas con su estado de sincronización y el id que les dio el servidor.

#### Escena 9 · 3:50 a 4:30 · Archivos planos: CSV y JSON

**En pantalla:** `lib/services/export_service.dart`, líneas 36 a 41 (`encabezadosCsv`), 68 a 105 (`generarCsv` y `campoCsv`), 107 a 133 (`generarJson`) y 138 a 149 (`_escribir`). Después, en la app, Ajustes > "Exportar a CSV" y "Exportar a JSON" (cerrar la hoja de compartir). En la Terminal:

```
ls exportaciones
head -3 exportaciones/huellas_$(date +%Y%m%d).csv
head -20 exportaciones/huellas_$(date +%Y%m%d).json
```

**Se dice:**

> El segundo mecanismo son los archivos planos. El CSV tiene quince columnas; un campo con comas,
> comillas o saltos de línea va entre comillas, y al inicio hay una marca BOM para que Excel lea bien
> los acentos. El JSON es una lista de objetos con el álbum y las etiquetas. Los dos quedan en
> Documentos, carpeta exportaciones, con la fecha en el nombre. Aquí están los archivos reales.

#### Escena 10 · 4:30 a 5:00 · Bitácora de sincronización

**En pantalla:** `lib/services/bitacora_service.dart`, líneas 55 a 95 (`formatearLinea` y `registrar` con `FileMode.append` en la línea 91). En la Terminal: `cat sync_log.txt`. En la app: Ajustes > "Bitácora de sincronización".

**Se dice:**

> La bitácora es otro archivo plano, sync_log.txt. Cada intento de enviar o borrar en el servidor
> agrega, en modo append, una línea con la fecha, la acción, el uuid, el título y el resultado. Aquí
> está el archivo real, y la pantalla Bitácora de la app lo muestra de lo más reciente a lo más
> antiguo.

#### Escena 11 · 5:00 a 5:25 · SharedPreferences

**En pantalla:** `lib/services/preferencias_service.dart`, líneas 32 a 78 (`PreferenciasServiceLocal`); `lib/services/auth_service.dart`, líneas 15 a 38 (`AuthServiceLocal`). En la Terminal:

```
plutil -p ../Library/Preferences/mx.anahuac.diegoolea.huellas.plist | grep flutter
```

Se ven `flutter.alias`, `flutter.url_servidor` y `flutter.usuario_id` (`flutter.bloqueo_biometrico` sólo aparece si alguna vez se cambió el interruptor de Face ID).

**Se dice:**

> El tercer mecanismo es SharedPreferences, para datos simples: la URL del servidor, el alias, el id
> de usuario y el bloqueo con Face ID. Si cambia la URL o el alias, borramos el id guardado, porque ya
> es otro usuario. En iOS se guarda en un archivo plist, y aquí vemos las claves.

#### Escena 12 · 5:25 a 5:45 · Cierre

**En pantalla:** VS Code con el árbol de `lib/data/` o la pantalla Bitácora.

**Se dice:**

> En resumen: el diario vive en SQLite, la exportación y la bitácora son archivos de texto, y los
> ajustes van en SharedPreferences. La app tiene 131 pruebas automáticas que pasan, incluidas las de
> la migración. Gracias.

<!-- salto -->

## 4. Video 3 · Código del servicio web y la base de datos

### Objetivo

Explicar con el código el artefacto web y la base de datos: la arquitectura del backend, el script `schema.sql` ejecutándose en psql, los modelos de SQLAlchemy, un router con su servicio (POST /huellas con RN13), la consulta (GET /huellas), la subida de la foto (RN12), el manejo de errores con `detalle`, la documentación en Swagger probando un endpoint, la huella que la app registró en el video 1 ya guardada en PostgreSQL y, del lado de la app, ApiService y SyncService.

### Duración

6:00 aproximadamente. Si se pasan de 6 minutos, en la escena 4 omitan `\d huellas` y en la 3 muestren sólo las tablas `huellas` y `fotos`.

### Preparación

- **Orden.** Graben este video después del video 1: la escena 4 muestra en PostgreSQL la huella que la app registró en ese video.
- **Servidor** corriendo con `backend/run.sh` en una Terminal (puede quedar minimizada).
- **Segunda Terminal** con letra grande y `PROMPT='%1~ $ '`, ya en la carpeta `backend/`, con `export PATH="/Library/PostgreSQL/17/bin:$PATH"`.
- **VS Code** con letra grande y la carpeta del proyecto abierta: se usa `backend/` y, en las escenas 11 y 12, `lib/services/`.
- **Navegador** en `http://127.0.0.1:8000/docs`, con zoom al 125 o 150 % (Cmd + =). Swagger descarga sus estilos de internet: sin internet se ve en blanco.
- **Un UUID nuevo** para la prueba en Swagger, copiado al portapapeles: `uuidgen | tr A-Z a-z | tr -d '\n' | pbcopy` (se pega con Cmd + V; sin el `tr -d '\n'` se pegaría también un salto de línea y el JSON quedaría inválido).
- **Swagger listo.** Antes de grabar, dejen abiertos POST /huellas y DELETE /huellas/{huella_id} con Try it out, el `usuario_id` de rodrigo ya puesto y la fecha revisada; durante la escena 10 sólo peguen el UUID, escriban el id de la huella en DELETE y toquen Execute.
- **Imagen** `docs/proyecto_final/arquitectura.png` abierta en Vista Previa.

### Escenas

#### Escena 1 · 0:00 a 0:25 · Presentación

**En pantalla:** `docs/proyecto_final/arquitectura.png` en Vista Previa.

**Se dice:**

> Hola, soy Rodrigo Sánchez. En este video explicamos el servicio web y la base de datos de Huellas.
> El diario se guarda en el teléfono; sólo las entradas que el usuario decide compartir llegan a
> nuestro servidor, hecho con FastAPI en Python, que las guarda en PostgreSQL 17 y se las ofrece a la
> pantalla Explorar.

#### Escena 2 · 0:25 a 0:50 · Arquitectura del backend

**En pantalla:** `backend/README.md`, líneas 8 a 32 (estructura de carpetas y flujo de una petición). Después `backend/app/main.py`, líneas 48 a 60 (`app = FastAPI(...)` y los `include_router`).

**Se dice:**

> El backend está por capas: los routers reciben la petición y validan los datos con Pydantic, los
> servicios aplican las reglas de negocio, y los modelos de SQLAlchemy representan las tablas. En
> main.py se crea la aplicación, se registran los manejadores de errores y se conectan los routers.

#### Escena 3 · 0:50 a 1:30 · El script schema.sql

**En pantalla:** `backend/sql/schema.sql`, líneas 16 a 21 (DROP TABLE), 26 a 40 (`usuarios` y el índice único sobre `lower(alias)`), 45 a 90 (`huellas`: `uuid_cliente UNIQUE` en la línea 51, `NUMERIC(6,3)` en la 57, los CHECK y los índices) y 96 a 112 (`fotos`).

**Se dice:**

> La base se crea con un solo script, schema.sql, el que entregamos. Primero borra las tablas, para
> poder correrlo varias veces. Usuarios guarda el alias, con un CHECK de formato y un índice único
> sobre el alias en minúsculas. En huellas, uuid_cliente es UNIQUE, base de la regla 13; las
> coordenadas llevan tres decimales y los CHECK repiten las reglas del título, la calificación y el
> ánimo. Fotos tiene una fila por huella, se borra en cascada y limita la imagen a 800 píxeles y 2
> megas.

#### Escena 4 · 1:30 a 2:15 · schema.sql ejecutándose en psql

**En pantalla:** la segunda Terminal, en `backend/`:

```
psql -h /tmp -p 5433 -U postgres -d huellas_test -v ON_ERROR_STOP=1 -f sql/schema.sql
psql -h /tmp -p 5433 -U postgres -d huellas_db -P pager=off
```

El primer comando imprime 3 DROP TABLE, 3 CREATE TABLE, 3 CREATE INDEX y 21 COMMENT. En el segundo, `-P pager=off` evita que psql se detenga en un paginador cuando la salida no cabe en la ventana. Dentro del segundo:

```
\dt
\d huellas
SELECT h.id, u.alias, h.titulo, f.ancho, f.alto, f.bytes
FROM huellas h JOIN usuarios u ON u.id = h.usuario_id
LEFT JOIN fotos f ON f.huella_id = h.id
WHERE u.alias IN ('enrique', 'rodrigo', 'diego_demo') ORDER BY h.id;
SELECT h.id, u.alias, h.titulo, h.latitud, h.longitud, f.ancho, f.bytes
FROM huellas h JOIN usuarios u ON u.id = h.usuario_id
LEFT JOIN fotos f ON f.huella_id = h.id
WHERE h.titulo = 'Cenote Zací en Valladolid' ORDER BY h.id DESC LIMIT 1;
\q
```

La última consulta trae la huella que la app registró en el video 1. Filtra por su título y no por el alias `diego`, porque ese alias también tiene la huella de prueba del iPhone 13; así sale una sola fila.

**Se dice:**

> Lo ejecutamos con psql sobre huellas_test, la base de las pruebas, para no borrar los datos de la
> demo. Salen los DROP, los CREATE TABLE, los índices y los comentarios, sin errores; las pruebas
> automáticas corren este mismo script. En la base de la demo vemos las tres tablas, las restricciones
> y las huellas con su autor y su foto de 800 píxeles. Y esta es la huella que registramos desde la
> app en el video 1, con su foto y con las coordenadas redondeadas a tres decimales.

#### Escena 5 · 2:15 a 2:30 · Modelos de SQLAlchemy

**En pantalla:** `backend/app/models.py`, líneas 33 a 54 (clase `Huella`). Si da tiempo, antes `backend/app/database.py`, líneas 19 a 40 (`engine`, `get_db` y `SesionBD`).

**Se dice:**

> En models.py cada tabla es una clase de SQLAlchemy: Huella tiene sus columnas y sus relaciones con
> el usuario y la foto. Las tablas se crean con schema.sql, no desde aquí.

#### Escena 6 · 2:30 a 2:55 · Router y validación: POST /huellas

**En pantalla:** `backend/app/routers/huellas.py`, líneas 26 a 53 (`registrar_huella`). Después `backend/app/schemas.py`, líneas 84 a 141 (`HuellaEntrada`).

**Se dice:**

> El endpoint principal es POST /huellas. El router declara la ruta, el código 201 y las respuestas
> posibles. Recibe un HuellaEntrada, donde Pydantic valida el título, la calificación de 1 a 10 y que
> la fecha no sea posterior a hoy, y redondea las coordenadas. Si algo no cumple, responde 422 antes
> de tocar la base.

#### Escena 7 · 2:55 a 3:35 · Servicio: sin duplicados (RN13) y la consulta de Explorar

**En pantalla:** `backend/app/servicios/huellas.py`, líneas 31 a 68 (`revisar_reenvio` y `registrar_huella`). Después `backend/app/routers/huellas.py`, líneas 56 a 86 (`listar_huellas`, GET /huellas), y de vuelta en `servicios/huellas.py`, líneas 71 a 99 (`listar_huellas`: el SELECT con filtros, orden y paginación).

**Se dice:**

> El servicio aplica la regla 13: si ya existe una huella con ese uuid y es del mismo usuario, la
> devuelve con código 200 en lugar de crear otra; si es de otro usuario, responde 409. Si dos envíos
> iguales llegan al mismo tiempo, el UNIQUE rechaza el segundo y lo tratamos como un reenvío.
>
> Para Explorar, GET /huellas recibe el límite, el desplazamiento y el ánimo. El servicio arma el
> SELECT con esos filtros, cuenta el total, ordena por fecha y pagina con LIMIT y OFFSET; joinedload
> trae el autor y la foto en la misma consulta.

#### Escena 8 · 3:35 a 4:10 · Subida de la foto (RN12)

**En pantalla:** `backend/app/routers/fotos.py`, líneas 16 a 49 (`subir_foto`). Después `backend/app/servicios/fotos.py`, líneas 31 a 65 (`guardar_foto`), 68 a 89 (`preparar_imagen`) y 116 a 124 (`codificar_jpeg`, sin EXIF).

**Se dice:**

> La foto se sube aparte, en multipart. El router lee como máximo un byte más que el límite, para
> saber si pasa de 2 megas sin cargar todo. El servicio aplica la regla 12: 413 si pesa demasiado, 415
> si no es JPEG o PNG; la reduce a 800 píxeles y la guarda sin metadatos, así se borra el GPS exacto.
> El nombre sale del uuid de la huella, nunca del cliente.

#### Escena 9 · 4:10 a 4:30 · Manejo de errores con "detalle"

**En pantalla:** `backend/app/errores.py`, líneas 30 a 61 (`ErrorDeNegocio` y sus subclases), 173 a 193 (`respuesta_error`, `manejar_error_de_negocio` y `manejar_validacion`) y 214 a 242 (`manejar_base_de_datos` y `registrar_manejadores`).

**Se dice:**

> Todos los errores regresan JSON con un campo detalle en español, que la app muestra tal cual. Los
> servicios lanzan excepciones como NoEncontrado o SinPermiso, cada una con su código HTTP, y estos
> manejadores las convierten. Si la base no responde, el cliente recibe un 503.

#### Escena 10 · 4:30 a 5:10 · Swagger: probar POST /huellas

**En pantalla:** el navegador en `http://127.0.0.1:8000/docs`, con las secciones Salud, Usuarios, Huellas y Fotos. Pasos:

1. POST /huellas > Try it out. En el cuerpo, pegar el UUID nuevo en `uuid_cliente` y poner `usuario_id` de rodrigo (2 en la base sembrada; si no están seguros, ejecuten antes POST /usuarios con `{"alias": "rodrigo"}`, que devuelve su id sin crear otro). Revisar que la fecha no sea posterior a hoy. Execute: código 201 y el `id` de la huella.
2. Execute otra vez sin cambiar nada: código 200 y el mismo `id`.
3. Cambiar `calificacion` a 11 y Execute: código 422 con `"detalle": "Datos no válidos: calificacion debe ser menor o igual a 10"`.
4. DELETE /huellas/{huella_id} > Try it out, con el `id` de la prueba y el mismo `usuario_id`: código 204. Así la huella de prueba no se queda en Explorar.

**Se dice:**

> FastAPI documenta la API automáticamente con Swagger, en la ruta docs. Probamos POST /huellas con un
> uuid nuevo: responde 201 y nos da el id. Si lo ejecutamos otra vez con los mismos datos, responde
> 200 con el mismo id: no se duplicó. Con una calificación de 11 responde 422, con el detalle en
> español. Al final borramos la huella de prueba.

#### Escena 11 · 5:10 a 5:40 · En la app: ApiService

**En pantalla:** `lib/services/api_service.dart`, líneas 101 a 118 (`registrarHuella`), 131 a 146 (`listarHuellas`) y 175 a 239 (`_ejecutar` y `_detalleDeError`).

**Se dice:**

> En la app, ApiService tiene un método por cada ruta que necesita. Para consultar, Explorar llama a
> listarHuellas, que hace GET /huellas, y muestra la página en la cuadrícula. Todas las llamadas pasan
> por ejecutar: ninguna espera más de 10 segundos, cada falla de red se convierte en un mensaje en
> español, y si el servidor responde con error, se muestra su campo detalle.

#### Escena 12 · 5:40 a 6:00 · En la app: SyncService y cierre

**En pantalla:** `lib/services/sync_service.dart`, líneas 62 a 112 (`compartir`), 114 a 135 (`_registrarFallo`) y 210 a 237 (`_registrar`, con el redondeo de RN05).

**Se dice:**

> SyncService coordina el envío: revisa que la entrada siga compartida, redondea las coordenadas,
> registra la huella, sube la foto, guarda el id remoto y lo anota en la bitácora; si falla, suma un
> intento. El backend tiene 213 pruebas con pytest y la app 13 más contra este servidor. Gracias.

<!-- salto -->

## 5. Antes de grabar

### Lista de revisión

- El servidor está corriendo: `backend/run.sh` muestra las direcciones para el simulador, para el iPhone y para `/docs`, y `http://127.0.0.1:8000/salud` responde `{"estado":"ok",...}`.
- La base `huellas_db` tiene los datos de ejemplo. Si hace falta, desde `backend/`: `~/.venvs/huellas-backend/bin/python -m scripts.sembrar` (se puede correr varias veces sin duplicar).
- La app está instalada en el simulador. Si se usa el iPhone: instalada y firmada (con una cuenta gratuita de Apple la firma vence a los 7 días; si no abre, vuelvan a instalarla) y en la misma red Wi-Fi que la Mac. Algunas redes, como la de la universidad, no dejan que los equipos se vean entre sí; en ese caso usen Compartir Internet del iPhone (Ajustes > Compartir Internet).
- Hay internet: los mapas (OpenStreetMap) y la página de Swagger lo necesitan.
- Revisen Explorar: la huella "Prueba en el iPhone 13" se queda como demostración de la prueba en un teléfono real; no hace falta borrarla.
- En el iPhone, la lista y el Mapa de recuerdos muestran las entradas personales del Parcial 2, que se conservaron con la migración. No las graben; para esas pantallas usen el simulador.
- Nada de datos personales en pantalla: cierren correo, mensajes y navegadores con sesiones abiertas, y activen No molestar (Centro de control > Concentración) en la Mac y en el iPhone para que no salgan notificaciones.
- La letra se lee bien: VS Code, la Terminal y el navegador con zoom.
- Graben una prueba de 10 segundos y escúchenla para revisar el volumen del micrófono.

### Cómo grabar con QuickTime

1. Abran QuickTime Player y elijan Archivo > Nueva grabación de pantalla. Aparece la barra de captura de pantalla.
2. En Opciones, en la sección Micrófono, elijan el micrófono de la Mac (o uno externo, si tienen).
3. Elijan "Grabar la parte seleccionada" y encuadren el simulador y la ventana que vayan a usar, o "Grabar toda la pantalla".
4. Hagan clic en Grabar. Para terminar, usen el botón de detener en la barra de menús (o Cmd + Control + Esc).
5. La primera vez, macOS pide permiso para grabar la pantalla (Ajustes del Sistema > Privacidad y seguridad); hay que darlo y volver a abrir QuickTime.
6. Para grabar el iPhone (escena 13 del video 1), conéctenlo con el cable y usen Archivo > Nueva grabación de película; en la flecha junto al botón rojo elijan el iPhone como cámara y el micrófono de la Mac. Antes de pulsar Grabar, dejen la app ya en la pantalla que van a mostrar: después de Face ID la app siempre abre en Mis entradas, que en el iPhone tiene las entradas personales del Parcial 2. Al terminar, quiten el final con Edición > Recortar para que no quede ningún cuadro de Mis entradas, y revísenlo cuadro por cuadro antes de exportar (escena 13).

Si una escena sale mal, no hace falta repetir todo el video: graben las partes por separado y únanlas en QuickTime con Edición > Agregar clip al final (en algunos idiomas del sistema dice "Añadir clip al final"). Para quitar el principio o el final, usen Edición > Recortar.

### Cómo exportar

1. Con el video abierto en QuickTime, Archivo > Exportar como > 1080p.
2. Guárdenlo con un nombre claro: `Huellas2_Video1_Funcionamiento.mov`, `Huellas2_Video2_Almacenamiento_local.mov` y `Huellas2_Video3_Servicios_web_y_BD.mov`.
3. Revisen el archivo exportado completo, con audio, antes de subirlo.

## 6. Archivos y líneas que se muestran

El video 1 no muestra código. Para los videos 2 y 3:

| Video | Archivo | Líneas |
|---|---|---|
| 2 | `lib/domain/repositories/diario_repository.dart` | 8-44 |
| 2 | `lib/core/dependencias.dart` | 62-73 |
| 2 | `lib/data/datasources/diario_database.dart` | 13-50, 52-80, 82-129, 131-163 |
| 2 | `lib/data/repositories/diario_repository_sqlite.dart` | 24-55, 72-110, 208-226 |
| 2 | `lib/data/repositories/etiqueta_repository_sqlite.dart` | 28-48 |
| 2 | `lib/data/repositories/album_repository_sqlite.dart` | 97-112 |
| 2 | `lib/services/export_service.dart` | 36-41, 68-105, 107-133, 138-149 |
| 2 | `lib/services/bitacora_service.dart` | 55-95 |
| 2 | `lib/services/preferencias_service.dart` | 32-78 |
| 2 | `lib/services/auth_service.dart` | 15-38 |
| 3 | `backend/README.md` | 8-32 |
| 3 | `backend/app/main.py` | 48-60 |
| 3 | `backend/sql/schema.sql` | 16-21, 26-40, 45-90, 96-112 |
| 3 | `backend/app/database.py` | 19-40 |
| 3 | `backend/app/models.py` | 33-54 |
| 3 | `backend/app/routers/huellas.py` | 26-53, 56-86 |
| 3 | `backend/app/schemas.py` | 84-141 |
| 3 | `backend/app/servicios/huellas.py` | 31-68, 71-99 |
| 3 | `backend/app/routers/fotos.py` | 16-49 |
| 3 | `backend/app/servicios/fotos.py` | 31-65, 68-89, 116-124 |
| 3 | `backend/app/errores.py` | 30-61, 173-193, 214-242 |
| 3 | `lib/services/api_service.dart` | 101-118, 131-146, 175-239 |
| 3 | `lib/services/sync_service.dart` | 62-112, 114-135, 210-237 |
