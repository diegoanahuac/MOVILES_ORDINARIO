# Huellas 2.0 · Requisitos y reglas de negocio

Proyecto Final de Programación de Dispositivos Móviles (SIS3403), Universidad Anáhuac Mayab.
Profesor: Fernando de Jesús Martínez Chacón.
Equipo: Diego Kamil Olea Ruiz, Enrique López Cruz y Rodrigo Sánchez González.
Versión 1.1 · 28 de noviembre de 2026 · Fase F1 del plan del proyecto.

## 1. Resumen

### Motivación

Huellas nació en el Parcial 2 como un diario personal: el usuario dicta su día, agrega una foto y la app guarda dónde estaba, todo protegido con Face ID y sin salir del teléfono. Muchas personas quieren además mostrar algunos momentos a otros (un viaje, un lugar que recomiendan) sin publicar todo su diario. Hoy eso obliga a copiar la foto y el texto a otra app.

### Objetivo

Extender Huellas para que el usuario pueda **compartir** las entradas que elija con un servidor propio y **explorar** las huellas que comparten otros usuarios, sin perder la privacidad del resto del diario.

### Alcance

Dentro del alcance:

- App iOS en Flutter con diario local (SQLite), álbumes, etiquetas, exportación a archivos planos y bloqueo biométrico.
- Servicio web propio (FastAPI) con base de datos PostgreSQL para registrar, consultar y borrar huellas compartidas y sus fotos.
- Pantalla Explorar que consulta y muestra la información de la base de datos.
- Servidor en la Mac, al que la app se conecta por la red local (simulador y iPhone por Wi-Fi).

Si sobra tiempo (no se compromete en esta versión):

- Editar una entrada ya guardada.
- Buscar entradas por texto y filtrar por etiqueta.
- Renombrar álbumes y asignar un color a cada etiqueta.
- Publicar el servicio web y la base de datos en la nube, con HTTPS.

Fuera del alcance:

- Cuentas con contraseña, inicio de sesión con redes sociales y recuperación de cuenta (se usa un alias).
- Comentarios, "me gusta" y mensajes entre usuarios.
- Versión de Android publicada en tienda (el código es multiplataforma, pero se prueba en iOS).

## 2. Actores y sistemas

| Nombre | Tipo | Descripción |
|---|---|---|
| Usuario | Actor | Persona que lleva su diario en el iPhone y decide qué compartir |
| Servicio web | Sistema | API FastAPI que valida y guarda las huellas compartidas |
| Base de datos | Sistema | PostgreSQL con usuarios, huellas y fotos |
| Hardware del teléfono | Sistema | Cámara, GPS, micrófono y Face ID |

## 3. Requisitos funcionales

| ID | Requisito | Prioridad |
|---|---|---|
| RF01 | Al abrir, la app pide Face ID (o el código del iPhone) si el bloqueo está activo | Alta |
| RF02 | Crear una entrada con título, texto, foto, ánimo, **calificación del día** (número), **fecha** (selector), álbum, etiquetas y **"Compartir esta huella"** (interruptor) | Alta |
| RF03 | Escribir el texto o **dictarlo** con el micrófono | Alta |
| RF04 | Tomar la foto con la **cámara** o elegirla de la galería | Alta |
| RF05 | Guardar la ubicación **GPS** al crear la entrada, con indicador de progreso | Alta |
| RF06 | Ver la lista de entradas con desplazamiento, ordenada por fecha, con filtro por ánimo y por álbum | Alta |
| RF07 | Ver el detalle de una entrada: foto, texto, datos, mapa y botón "Abrir en Google Maps" | Alta |
| RF08 | Eliminar una entrada, con confirmación | Media |
| RF09 | Crear y eliminar álbumes, y ver las fotos de un álbum en cuadrícula | Alta |
| RF10 | Crear etiquetas desde el formulario y asignarlas a las entradas | Alta |
| RF11 | Exportar el diario a un **archivo plano** CSV y JSON y compartir el archivo | Alta |
| RF12 | Registrar cada envío al servidor en una **bitácora de sincronización** (archivo de texto) | Alta |
| RF13 | Al guardar una entrada con "Compartir" activo, **registrarla en la base de datos** por medio del servicio web, con su foto | Alta |
| RF14 | Pantalla **Explorar**: consultar las huellas compartidas desde la base de datos y mostrarlas en cuadrícula, con su detalle y mapa | Alta |
| RF15 | Si no hay conexión, dejar la entrada como pendiente y reintentar después (automático y con botón) | Alta |
| RF16 | Ajustes: URL del servidor, alias, probar conexión, bloqueo con Face ID | Alta |
| RF17 | Mapa de recuerdos con todas las entradas propias que tienen ubicación | Media |

## 4. Requisitos no funcionales

| ID | Requisito |
|---|---|
| RNF01 | iOS 15 o superior; Flutter 3.47 y Dart 3.13 |
| RNF02 | Arquitectura por capas (presentación, servicios, datos, dominio) con interfaces, siguiendo SOLID, igual que en el Parcial 2 |
| RNF03 | Privacidad: las entradas no compartidas nunca salen del teléfono |
| RNF04 | Tiempos de espera: 10 s para llamadas al servidor, 15 s para el GPS, con mensaje claro si se agotan |
| RNF05 | Todos los errores de red, servidor, base de datos y permisos se muestran en español con una acción posible (reintentar, revisar ajustes) |
| RNF06 | La API está documentada automáticamente con OpenAPI (Swagger en `/docs`) |
| RNF07 | La app usa HTTP sólo en la red local (la excepción de seguridad de iOS se limita a la red local); si el servicio se publica en la nube, será por HTTPS |
| RNF08 | La base de datos se puede crear desde cero con el script `backend/sql/schema.sql` |
| RNF09 | Pruebas automáticas: unitarias en la app y en el servidor, e integración con capturas en el simulador |
| RNF10 | La migración de SQLite de la versión 1 a la 2 conserva las entradas que ya existen |

## 5. Reglas de negocio

| ID | Regla |
|---|---|
| RN01 | El título lleva de 3 a 60 caracteres y el texto no puede ir vacío |
| RN02 | La calificación del día es un número entero de 1 a 10 |
| RN03 | La fecha de una entrada no puede ser posterior al día de hoy |
| RN04 | Sólo se envían al servidor las entradas con "Compartir" activo |
| RN05 | Al compartir, la latitud y la longitud se redondean a 3 decimales (unos 100 m) para no exponer la ubicación exacta |
| RN06 | Si el envío falla, la entrada queda "pendiente" y se reintenta; tras 3 fallos queda en "error" hasta que el usuario reintente |
| RN07 | Al eliminar una entrada compartida, la app intenta borrarla también del servidor; si no hay conexión o el servidor falla, la entrada se borra del teléfono, se avisa al usuario y el intento queda en la bitácora |
| RN08 | Sólo el autor (mismo alias) puede borrar una huella del servidor |
| RN09 | El alias lleva de 3 a 20 letras, números o guion bajo, y es único en el servidor |
| RN10 | Una etiqueta no se repite (sin distinguir mayúsculas) y una entrada lleva como máximo 5 etiquetas |
| RN11 | Al eliminar un álbum, sus entradas no se borran: quedan "sin álbum" |
| RN12 | La foto que se sube al servidor se reduce a 800 px de lado mayor y no puede pasar de 2 MB |
| RN13 | Una misma entrada no se registra dos veces en el servidor: cada entrada lleva un identificador único (UUID) y reenviarla no crea un duplicado |

## 6. Modelo de datos

### En el teléfono (SQLite, versión 2)

| Entidad | Campos principales | Relación |
|---|---|---|
| `albumes` | id, nombre (único), descripcion, creado_en | 1 álbum tiene muchas entradas |
| `entradas` | id, uuid, titulo, contenido, fecha, foto, latitud, longitud, precision, animo, dictado, **calificacion**, **compartida**, **album_id**, **estado_sync**, **remote_id** | Pertenece a 0 o 1 álbum |
| `etiquetas` | id, nombre (único sin mayúsculas) | Muchas a muchas con entradas |
| `entrada_etiquetas` | entrada_id, etiqueta_id | Tabla de relación |

`estado_sync` vale `local` (no compartida), `pendiente`, `sincronizada` o `error`.

Otros mecanismos de almacenamiento en el teléfono:

- **Archivos planos:** `exportaciones/huellas_AAAAMMDD.csv` y `.json`, y `sync_log.txt` (una línea por envío: fecha, entrada, resultado).
- **Archivos de imagen:** `fotos/` (sólo el nombre del archivo se guarda en la base, como en el Parcial 2).
- **SharedPreferences:** bloqueo biométrico, URL del servidor, alias e id de usuario.

### En el servidor (PostgreSQL)

| Tabla | Campos principales |
|---|---|
| `usuarios` | id, alias (único), creado_en |
| `huellas` | id, usuario_id, uuid_cliente (único), titulo, contenido, fecha, latitud, longitud, animo, calificacion, creado_en |
| `fotos` | id, huella_id (único), ruta, ancho, alto, bytes, creado_en |

## 7. Servicios web (contrato inicial)

| Método y ruta | Uso | Respuestas |
|---|---|---|
| `GET /salud` | Probar la conexión desde Ajustes | 200 |
| `POST /usuarios` | Registrar o recuperar el alias | 201 creado, 200 ya existía, 422 alias inválido |
| `POST /huellas` | Registrar una huella compartida | 201 creada, 200 ya existía (mismo UUID), 422 datos inválidos |
| `POST /huellas/{id}/foto` | Subir la foto (multipart) | 201, 404, 413 foto muy grande, 415 formato no permitido |
| `GET /huellas?limite=&desplazamiento=&animo=` | Consultar huellas para Explorar | 200 con la lista paginada |
| `GET /huellas/{id}` | Detalle de una huella | 200, 404 |
| `DELETE /huellas/{id}?usuario_id=` | Borrar una huella propia | 204, 403 no es el autor, 404 |
| `GET /fotos/{archivo}` | Descargar la imagen | 200, 404 |

Los errores siempre regresan JSON con un campo `detalle` en español, que la app muestra al usuario.

## 8. Casos de uso principales

1. **Escribir mi día:** el usuario crea una entrada, dicta el texto, toma una foto, elige álbum, etiquetas, calificación y fecha, y guarda; la app obtiene el GPS y la guarda en SQLite.
2. **Compartir una huella:** con "Compartir" activo, al guardar la app redondea la ubicación, envía la huella al servidor, sube la foto, guarda el id remoto y anota el resultado en la bitácora.
3. **Explorar:** el usuario abre Explorar; la app consulta el servidor y muestra una cuadrícula de huellas; al tocar una, ve el detalle y el mapa.
4. **Sin conexión:** si el envío falla, la entrada queda pendiente; al volver la conexión o al tocar "Reintentar" se envía.
5. **Exportar:** el usuario exporta su diario a CSV o JSON y lo comparte por AirDrop, correo o Archivos.

## 9. Correspondencia con la rúbrica

| Criterio | Cómo se cubre |
|---|---|
| Diseño UI | Imágenes (fotos, íconos), ListView y GridView, rutas con nombre, paso de id y resultados entre pantallas, formulario con texto, número, interruptor y fecha |
| Funcionalidad (2 gadgets) | Cámara y GPS (además micrófono y Face ID) |
| Integración con servicios web | API propia con registro, consulta y borrado, tiempos de espera, reintentos y mensajes de error |
| Almacenamiento interno | SQLite con 3 entidades más la tabla de relación, archivos planos CSV/JSON y bitácora, SharedPreferences |
| Documentación | Este documento, guía de usuario y diagramas en el PDF final |
| Videos | Funcionamiento, código de almacenamiento local, código de los servicios web y la base de datos |

## 10. Diagramas

- `arquitectura.png`: vista de implementación (app, servicio web, base de datos).
- `modelo_datos.png`: entidades del teléfono y del servidor.
- `secuencia_compartir.png`: flujo de "Compartir una huella".

## 11. Historial de versiones

| Versión | Fecha | Cambios |
|---|---|---|
| 1.0 | 22 nov 2026 | Versión inicial |
| 1.1 | 28 nov 2026 | Se agrega a Rodrigo Sánchez González al equipo. El alcance se ajusta al tiempo de entrega: editar entradas, búsqueda por texto, filtro por etiqueta, renombrar álbumes, color de etiquetas y publicación en la nube pasan a "si sobra tiempo". Se simplifica el borrado de huellas compartidas (RN07) |
