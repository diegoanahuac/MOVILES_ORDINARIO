# Huellas 2.0: diario personal con servicio web

Proyecto Final de Programación de Dispositivos Móviles (SIS3403), Universidad Anáhuac Mayab.
Equipo: Diego Kamil Olea Ruiz, Enrique López Cruz y Rodrigo Sánchez González.

Huellas es un diario privado con foto, voz y ubicación. La versión 2.0 agrega álbumes, etiquetas, calificación del día, exportación a CSV y JSON, y la función «Compartir huella»: las entradas que el usuario marca como compartidas se envían a un servicio web propio (FastAPI + SQLAlchemy + PostgreSQL) y aparecen en la pantalla Explorar, que las consulta desde la base de datos.

## Dónde está cada entregable

| Entregable | Ubicación |
|---|---|
| Documentación (PDF) | [docs/proyecto_final/Huellas2_Documentacion.pdf](docs/proyecto_final/Huellas2_Documentacion.pdf) (fuente: `DOCUMENTACION.md`) |
| Requisitos y reglas de negocio | [docs/proyecto_final/REQUISITOS.md](docs/proyecto_final/REQUISITOS.md) y su PDF |
| Guion de los videos | [docs/proyecto_final/Huellas2_Guion_Videos.pdf](docs/proyecto_final/Huellas2_Guion_Videos.pdf) |
| Código de la app (.dart) | [lib/](lib/), pruebas en [test/](test/) e [integration_test/](integration_test/) |
| Servicio web | [backend/](backend/) (instrucciones en [backend/README.md](backend/README.md)) |
| Script de la base de datos | [backend/sql/schema.sql](backend/sql/schema.sql) |
| Diagramas | `docs/proyecto_final/*.png` (fuentes `.dot` de Graphviz) |
| Capturas | [docs/capturas_v2/](docs/capturas_v2/) (simulador) y [docs/capturas_iphone_v2/](docs/capturas_iphone_v2/) (iPhone 13) |

## Arquitectura

```
lib/
  core/          rutas, tema, errores, Dependencias y AppScope (inyección de dependencias)
  domain/        modelos (EntradaDiario, Album, Etiqueta, HuellaCompartida), reglas de negocio y contratos
  data/          SQLite versión 2 (albumes, entradas, etiquetas, entrada_etiquetas) y repositorios
  services/      ApiService, SyncService, ExportService, BitacoraService, PreferenciasService y hardware
  presentation/  pantallas y widgets

backend/
  app/routers/   rutas HTTP (salud, usuarios, huellas, fotos)
  app/servicios/ reglas del servidor
  app/models.py  modelos SQLAlchemy sobre PostgreSQL 17
  sql/schema.sql script que crea las tablas
```

Cada servicio de la app es una interfaz con su implementación; las pantallas sólo conocen las interfaces.

## Cómo ejecutar

Servicio web (desde `backend/`, con PostgreSQL 17 en el puerto 5433):

```bash
python3.13 -m venv ~/.venvs/huellas-backend
~/.venvs/huellas-backend/bin/pip install -r requirements.txt
psql -h /tmp -p 5433 -U postgres -d huellas_db -v ON_ERROR_STOP=1 -f sql/schema.sql
~/.venvs/huellas-backend/bin/python -m scripts.sembrar   # datos de ejemplo, opcional
./run.sh                                                # http://0.0.0.0:8000, Swagger en /docs
```

App en el simulador (la URL por omisión, `http://127.0.0.1:8000`, es la propia Mac):

```bash
flutter pub get
flutter run -d "iPhone 17 Pro"
```

App en un iPhone en la misma red Wi-Fi que la Mac:

```bash
flutter run --release -d <nombre-del-iPhone> --dart-define=HUELLAS_URL=http://<IP-de-la-Mac>:8000
```

Pruebas:

```bash
flutter analyze && flutter test
cd backend && ~/.venvs/huellas-backend/bin/python -m pytest -q
```

Los pasos completos, con la guía de usuario, están en la sección 8 de la documentación.

## Versión anterior

La rama `main` conserva Huellas 1.0, entregada en el Parcial 2 por Diego Kamil Olea Ruiz (diario local con SQLite, Face ID, cámara, dictado y GPS). Su desglose está en [docs/DESGLOSE.md](docs/DESGLOSE.md) y sus capturas en `docs/capturas` y `docs/capturas_iphone`.
