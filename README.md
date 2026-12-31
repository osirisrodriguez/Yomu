# Yomu

Lector de manga para Android con soporte para **extensiones Mihon/Tachiyomi**,
**biblioteca local offline** (carpetas, PDF y CBZ) y metadatos de **AniList**,
**Jikan (MyAnimeList)** y **MangaUpdates**.

- **Versión:** `1.2.25+26`
- **Plataforma:** Android (Flutter)
- **Paquete:** `com.yomu.yomu`
- **Interfaz:** tema oscuro verde con acabados *liquid glass*

---

## Características

### Lectura
- Lector **vertical continuo** y **horizontal paginado**, con zoom.
- Toque en pantalla para ocultar/mostrar la interfaz.
- **Auto-avance** al siguiente capítulo y precarga de páginas.
- Guardado del progreso por página y por manga.
- Recuerda el **modo de lectura** elegido para cada manga.
- Capítulos externos se abren en el navegador.

### Explorar
- Búsqueda por texto, **etiquetas**, idioma (ES/EN), fuente y tipo
  (manga/manhwa/manhua).
- Filtros de clasificación de contenido.
- Sección **+18** separada, con verificación de edad y bloqueo de rutas.

### Biblioteca
- **Favoritos**, **historial**, **vistos**, **al día** y **continuar leyendo**.
- Los mangas en curso al día se mueven a **Al día** y vuelven a Continuar
  cuando tienen un capítulo nuevo.
- Marcar capítulos leídos, ocultar elementos y borrar historial.
- Mover mangas entre las secciones **General** y **+18**.
- Detección de **capítulos nuevos** con badges y banner de actualizaciones.

### Importación local
- Importar **carpetas con imágenes** o **archivos `.pdf` / `.cbz` / `.zip`**.
- Elegir una carpeta de descargas, como la de **Telegram**: los capítulos se
  separan por manga según el nombre del archivo.
- Si el manga ya estaba importado, se agregan sólo los capítulos que falten y
  se conserva el progreso de lectura.
- **Modo sin internet**: muestra sólo los mangas importados. Se activa solo al
  perder la conexión, o a mano con el interruptor de Inicio o Ajustes.
- Detección automática de portada, capítulos y páginas.
- Funciona **sin conexión**.
- Eliminación de mangas importados y su almacenamiento.

### Metadatos
- Sinopsis, personajes, recomendaciones y reseñas desde **AniList**,
  **Jikan** y **MangaUpdates**.
- Fuente de metadatos configurable (o consulta en paralelo).

### Extensiones
- Explorar el repositorio **Keiyoushi**.
- Instalar, actualizar y eliminar extensiones.
- Instalar desde **Descargas** y exportar los APKs instalados.

---

## Requisitos

- **Flutter 3.47.6** o superior (Dart 3.13.5).
- **Android SDK** configurado.
- Las extensiones Mihon/Tachiyomi solo funcionan en Android.

---

## Instalación y ejecución

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### Compilar el APK de release

```bash
flutter build apk --release --obfuscate --split-debug-info=build/flutter-release
```

Windows:

```powershell
flutter build apk --release --obfuscate --split-debug-info=build\flutter-release
```

Salida:

```
build/app/outputs/flutter-apk/app-release.apk
```

También se deja una copia en la raíz del proyecto como `Yomu-1.2.25.apk`.

### Firma

Sin configuración, el APK se firma con la clave de depuración de esta PC
(`~/.android/debug.keystore`). Guarda una copia: con otra clave Android no
permite actualizar la app instalada. Para usar una propia, crea
`android/key.properties` (Git lo ignora) con `storeFile`, `storePassword`,
`keyAlias` y `keyPassword`.

---

## Uso rápido

1. Instala el APK en tu dispositivo Android.
2. Abre **Extensiones**, elige el repositorio Keiyoushi e instala una fuente.
3. En **Explorar**, selecciona fuente, idioma y filtros, y abre un manga.
4. Añade mangas a **Favoritos** y empieza a leer desde **Biblioteca**.
5. Para leer contenido propio, entra en **Leer sin internet** e importa una
   carpeta o archivos CBZ.
6. Ajusta idioma de capítulos, modo de lectura, +18 y metadatos en **Ajustes**.

---

## Arquitectura

```text
lib/
  core/            constantes, tema, caché, rate limiter y utilidades
  domain/          contrato MangaSource y modelos de consulta
  data/
    api/           clientes AniList, Jikan, MangaUpdates y repositorio Mihon
    metadata/      enriquecimiento de metadatos
    models/        manga, capítulo, páginas, local, ajustes, etc.
    sources/       mihon_source, local_manga_source, hybrid_manga_source
    repositories/  manga, biblioteca, ajustes y almacén local
  presentation/
    providers/     estado con Riverpod
    router/        rutas con go_router
    screens/       inicio, explorar, biblioteca, detalle, lector, ajustes...
    widgets/       superficies glass, tarjetas, portadas, badges, estados
android/app/src/main/kotlin/com/yomu/yomu/
  MainActivity.kt
  extensions/      host y runtime para APKs Mihon/Tachiyomi
  local/           LocalImportHost (SAF, copia y escaneo de archivos)
```

Flujo principal:

```text
UI -> providers Riverpod -> MangaRepository -> HybridMangaSource
   -> MihonSource  -> MethodChannel -> extensiones instaladas
   -> LocalMangaSource -> LocalLibraryStore -> index.json
MetadataProvider -> AniList / Jikan / MangaUpdates
```

---

## Fuentes de contenido

- **Mihon/Tachiyomi:** fuente principal de contenido online. Descarga el APK
  de la extensión e instálalo desde **Extensiones**.
- **Biblioteca local:** contenido propio importado del dispositivo, sin
  conexión.
- **Metadatos:** se consultan solo cuando el manga incluye los IDs
  correspondientes en AniList, Jikan o MangaUpdates.

> Yomu no aloja contenido. Cada extensión consulta su propia fuente.

### Importación local

Estructura recomendada:

```text
MiManga/
  Capítulo 01/
    001.jpg
    002.jpg
  Capítulo 02/
    001.png
  Capítulo 03.cbz
```

- También vale una carpeta con imágenes sueltas (un solo capítulo).
- Una carpeta por manga; dentro, una subcarpeta o archivo por capítulo.
- Formatos de imagen: `.jpg`, `.jpeg`, `.png`, `.webp`.
- Formatos comprimidos: `.cbz`, `.zip`.
- Documentos: `.pdf` sin contraseña; se convierten en imágenes al importar.

El índice se guarda en el almacenamiento de la app (`index.json`) y cada manga
recibe un ID con prefijo `local:`.

---

## Contenido y seguridad

- El contenido **+18** requiere confirmar la mayoría de edad y está en una
  sección propia.
- Las rutas directas al lector validan la clasificación del manga antes de
  mostrar páginas.
- El contenido etiquetado como sexual con menores (`loli`, `shota`,
  `pedophilia`, `underage`) se bloquea siempre, en listados y al abrirlo.
- Las extensiones son software de terceros: se ejecutan dentro del proceso de
  la app con sus permisos. Al actualizar se exige la misma firma que la versión
  instalada, pero la primera instalación no se verifica: usa solo APKs de
  fuentes confiables.

---

## Datos locales y caché

Se guardan con `SharedPreferences`:

- Ajustes.
- Favoritos.
- Historial y lista de vistos.
- Capítulos leídos.
- Elementos ocultos, modos de lectura, tipos de manga y secciones +18.

Las respuestas de metadatos y las imágenes usan una caché en disco que puede
borrarse desde **Ajustes → Borrar caché**.

---

## Pruebas

```bash
flutter test
```

Cubren, entre otros: orden de capítulos, modelo de manga, títulos, tipos,
IDs de fuentes, filtros Mihon y ocultación de biblioteca.

---

## Limitaciones actuales

- Requiere internet para fuentes online y extensiones.
- **No descarga capítulos online para leer offline**; solo la biblioteca local
  importada funciona sin conexión.
- Sin cuentas, sincronización en la nube ni notificaciones push (las
  actualizaciones se ven al abrir la app).
- Solo Android (APK).
- Depende de la compatibilidad de las extensiones Mihon/Tachiyomi.

---

## Stack

- **Flutter / Dart** con Material 3.
- **Riverpod** para estado.
- **go_router** para navegación.
- **Dio** para HTTP, **cached_network_image** para portadas.
- **shared_preferences** para persistencia.
- **archive** para lectura de CBZ/ZIP.
- **Kotlin** para el host de extensiones y la importación local.

---

## Aviso legal

Yomu es un lector y no aloja, distribuye ni verifica el contenido al que se
accede mediante extensiones de terceros. El uso de cada fuente está sujeto a
sus propios términos. Usa la aplicación únicamente con contenido legal en tu
jurisdicción.
