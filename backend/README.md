# Huellas API · servicio web del Proyecto Final

Servicio web de **Huellas 2.0** hecho con **FastAPI** y **PostgreSQL**. Recibe las
entradas del diario que el usuario decide compartir, las guarda con su foto y las
ofrece a la pantalla **Explorar** de la app. Requisitos, reglas de negocio (RN01–RN13)
y contrato: [`docs/proyecto_final/REQUISITOS.md`](../docs/proyecto_final/REQUISITOS.md).

## Estructura (por capas)

```
backend/
  run.sh                arranca el servidor en 0.0.0.0:8000
  requirements.txt      dependencias con versión fijada
  sql/schema.sql        SCRIPT DE BASE DE DATOS (tablas, llaves, CHECK, índices, comentarios)
  scripts/sembrar.py    datos de ejemplo para la demo (3 usuarios, 6 huellas con foto)
  app/
    main.py             crea la aplicación FastAPI y conecta routers y manejadores de error
    config.py           configuración (URL de la base, carpeta de fotos, límites de RN12)
    database.py         engine, sesiones y la dependencia get_db
    models.py           tablas como clases de SQLAlchemy (Usuario, Huella, Foto)
    schemas.py          qué entra y sale de la API (Pydantic) + validación de RN01, RN02, RN03, RN05, RN09
    errores.py          excepciones de negocio y respuestas de error {"detalle": "..."} en español
    routers/            capa HTTP: salud, usuarios, huellas, fotos
    servicios/          reglas de negocio y acceso a datos: usuarios, huellas, fotos (RN08, RN12, RN13)
  tests/                pruebas automáticas con pytest (base huellas_test)
  uploads/              fotos guardadas (se crea sola; no se sube a git)
```

Flujo de una petición: **router** (recibe HTTP y valida con los esquemas) →
**servicio** (aplica las reglas y usa la base) → **modelo** (SQLAlchemy) → PostgreSQL.
Si un servicio lanza un error de negocio (`NoEncontrado`, `SinPermiso`...), `errores.py`
lo convierte en la respuesta JSON con el código HTTP que corresponde.

## Requisitos previos

**Todos los comandos de este README se escriben desde la carpeta `backend/`:**

```bash
cd backend
```

- Python 3.13 con un entorno virtual **fuera del repo** (la carpeta Documents se
  sincroniza con iCloud):

  ```bash
  python3.13 -m venv ~/.venvs/huellas-backend
  ~/.venvs/huellas-backend/bin/pip install -r requirements.txt
  ```

- PostgreSQL 17 del proyecto: socket en `/tmp`, puerto **5433**, usuario `postgres`
  sin contraseña. Bases: `huellas_db` (desarrollo y demo) y `huellas_test` (pruebas).
  Los programas están en `/Library/PostgreSQL/17/bin` (`psql`, `createdb`...). El
  `export` sólo dura en esa terminal: en una terminal nueva hay que repetirlo (o
  escribir la ruta completa, p. ej. `/Library/PostgreSQL/17/bin/psql`).

  ```bash
  export PATH="/Library/PostgreSQL/17/bin:$PATH"
  createdb -h /tmp -p 5433 -U postgres huellas_db     # sólo si no existen
  createdb -h /tmp -p 5433 -U postgres huellas_test
  ```

## 1. Crear la base de datos

El script borra y vuelve a crear las tablas (se pierden los datos):

```bash
/Library/PostgreSQL/17/bin/psql -h /tmp -p 5433 -U postgres -d huellas_db -v ON_ERROR_STOP=1 -f sql/schema.sql
```

Si te saltas este paso, `GET /salud` responde 503 con el mensaje
"La base de datos no tiene las tablas: ejecuta sql/schema.sql".

## 2. Sembrar datos de ejemplo (opcional, para la demo)

```bash
~/.venvs/huellas-backend/bin/python -m scripts.sembrar
```

Crea los usuarios `enrique`, `rodrigo` y `diego_demo` y 6 huellas en lugares de Yucatán
(Progreso, Paseo de Montejo, Celestún, Uxmal, Plaza Grande e Izamal), con fotos
dibujadas con Pillow. Se puede correr varias veces: no duplica nada (UUID fijos, RN13).

## 3. Arrancar el servidor

```bash
./run.sh            # o: ./run.sh --reload  para que se reinicie al editar el código
PUERTO=8001 ./run.sh                           # si el puerto 8000 ya está ocupado
HUELLAS_VENV=/otra/ruta/al/venv ./run.sh       # si el entorno virtual está en otro lado
```

Para detenerlo: `Ctrl+C` en esa terminal.

| Desde | URL del servidor en Ajustes de la app |
|---|---|
| Simulador de iOS (misma Mac) | `http://127.0.0.1:8000` |
| iPhone por Wi-Fi (misma red que la Mac) | `http://<IP-de-la-Mac>:8000` |

**IP de la Mac.** `run.sh` la muestra al arrancar. Si sale `<IP-de-la-Mac>`, búscala
en *Ajustes del Sistema > Wi-Fi > Detalles* de la red conectada, o con
`ipconfig getifaddr en0` (o `en1`, según la Mac).

**Conectar el iPhone, paso a paso:**

1. La Mac y el iPhone deben estar en la misma red Wi-Fi.
2. La primera vez, macOS puede preguntar si permite conexiones entrantes a Python:
   hay que aceptar.
3. En Safari del iPhone abre `http://<IP-de-la-Mac>:8000/salud`. Debe verse
   `{"estado":"ok",...}`. Si no carga, el problema es de red, no de la app.
4. La primera vez que la app se conecta, iOS pide permiso de **Red local**: hay que
   aceptarlo (se puede cambiar en *Ajustes > Privacidad y seguridad > Red local*).
5. Algunas redes (como la de la universidad) no dejan que los equipos se vean entre
   sí. En ese caso, activa el **hotspot** del iPhone y conecta la Mac a él.

Documentación interactiva (Swagger, RNF06): <http://127.0.0.1:8000/docs>. La página
de Swagger descarga sus estilos de internet (cdn.jsdelivr.net): sin internet se ve en
blanco, aunque la API funciona igual.

## 4. Correr las pruebas

```bash
~/.venvs/huellas-backend/bin/python -m pytest -q
```

Las pruebas usan la base `huellas_test` y una carpeta temporal para las fotos. Antes
de empezar ejecutan `sql/schema.sql` completo, así que también prueban el script de
base de datos. Hay pruebas de cada endpoint, de cada regla de negocio aplicable, de las
restricciones del esquema y de peticiones simultáneas (RN09, RN13 y fotos).

- Para usar otra base, define `HUELLAS_TEST_DATABASE_URL`. Su nombre **debe terminar
  en `_test`**: las pruebas borran las tablas y se niegan a correr sobre cualquier
  otra (así nunca tocan `huellas_db`).
- Si se lanzan dos corridas a la vez sobre la misma base, la segunda espera a que
  termine la primera (un candado de PostgreSQL), para que no se borren datos entre sí.

## Servicios web

| Método y ruta | Uso | Respuestas |
|---|---|---|
| `GET /salud` | Probar la conexión desde Ajustes | 200, 503 sin base de datos o sin tablas |
| `POST /usuarios` | Registrar o recuperar el alias (RN09) | 201 creado, 200 ya existía, 422 |
| `POST /huellas` | Registrar una huella compartida | 201, 200 ya existía (RN13), 404 sin usuario, 409 UUID de otro usuario, 422 |
| `POST /huellas/{id}/foto` | Subir la foto (multipart, campo `archivo`) | 201, 403, 404, 413 más de 2 MB o demasiados píxeles, 415 no es JPEG/PNG, 422 falta el archivo |
| `GET /huellas?limite=&desplazamiento=&animo=&usuario_id=` | Consultar huellas para Explorar | 200, 422 |
| `GET /huellas/{id}` | Detalle de una huella | 200, 404 |
| `DELETE /huellas/{id}?usuario_id=` | Borrar una huella propia (RN08) | 204, 403, 404 |
| `GET /fotos/{archivo}` | Descargar la imagen | 200 `image/jpeg`, 404 |

Todos los errores son JSON con un campo `detalle` en español, que la app muestra tal cual
(también los 400 de un JSON o multipart mal formado, los 503 de la base de datos y los
500). Los 422 traen además la lista `errores` con el campo y el mensaje. Un id que no es
un número entero de 1 a 2147483647 (lo que cabe en `INTEGER`) también es 422:

```json
{
  "detalle": "Datos no válidos: titulo debe tener al menos 3 caracteres",
  "errores": [{"campo": "titulo", "mensaje": "debe tener al menos 3 caracteres"}]
}
```

### Ejemplos con curl

Suponen que acabas de hacer los pasos 1 y 2 (esquema nuevo y sembrado): así
`diego_demo` tiene el id 3 y la huella que crea el ejemplo recibe el id 7. Si tu base
tiene otros datos, usa el `id` que devuelven `POST /usuarios` y `POST /huellas`.

```bash
curl http://127.0.0.1:8000/salud

# Una foto para el ejemplo de subida: se descarga una de las del sembrado.
curl -o foto.jpg http://127.0.0.1:8000/fotos/8f1c2a10-0000-4000-8000-000000000001.jpg

curl -X POST http://127.0.0.1:8000/usuarios \
     -H 'Content-Type: application/json' -d '{"alias": "diego_demo"}'

curl -X POST http://127.0.0.1:8000/huellas -H 'Content-Type: application/json' -d '{
  "uuid_cliente": "3f0e7c1a-5b2d-4a8e-9c61-0d2f4b7a9e10", "usuario_id": 3,
  "titulo": "Mi primera huella", "contenido": "Hola desde Mérida.",
  "fecha": "2026-11-28T10:30:00", "latitud": 20.96712, "longitud": -89.62378,
  "animo": "feliz", "calificacion": 9}'

curl -X POST "http://127.0.0.1:8000/huellas/7/foto?usuario_id=3" -F "archivo=@foto.jpg"

curl "http://127.0.0.1:8000/huellas?limite=5&animo=feliz"

curl -X DELETE "http://127.0.0.1:8000/huellas/7?usuario_id=3"
```

## Dónde se cumple cada regla en el servidor

| Regla | Dónde |
|---|---|
| RN01 título 3–60 y texto no vacío | `schemas.HuellaEntrada` + CHECK en `schema.sql` |
| RN02 calificación entera 1–10 | `schemas.HuellaEntrada` + CHECK |
| RN03 fecha no posterior a hoy (tolerancia de 1 día por zona horaria) | `schemas.HuellaEntrada.validar_fecha` |
| RN05 coordenadas a 3 decimales | `schemas.HuellaEntrada.redondear_coordenada` + `NUMERIC(6,3)`/`NUMERIC(7,3)`; además la foto se guarda sin EXIF (sin GPS exacto) |
| RN08 sólo el autor borra | `servicios/huellas.eliminar_huella` (403) |
| RN09 alias 3–20 y único sin mayúsculas | `schemas.UsuarioEntrada` + CHECK e índice único sobre `lower(alias)` |
| RN12 foto ≤ 2 MB y 800 px | `servicios/fotos.py` (413/415) + CHECK en `fotos`; dos subidas simultáneas de la misma huella se hacen una tras otra (`SELECT ... FOR UPDATE`) |
| RN13 sin duplicados por UUID | `servicios/huellas.registrar_huella` (200) + `uuid_cliente UNIQUE`; si dos envíos llegan a la vez, el segundo también recibe 200 |

## Configuración

Valores por omisión en `app/config.py`. Se pueden cambiar con variables de entorno o un
archivo `backend/.env` (no se sube a git):

```
DATABASE_URL=postgresql+psycopg://postgres@/huellas_db?host=/tmp&port=5433
CARPETA_FOTOS=/ruta/a/uploads
```
