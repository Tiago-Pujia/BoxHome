# Requerimientos, Flujo QR/PDF y Ejemplo de Uso

## 1. Propósito y Objetivos

### Problema que Resuelve

En un hogar es habitual guardar artículos, herramientas o cables en cajas cerradas distribuidas por distintos espacios (armarios, garaje, altillo, etc.). Sin un registro accesible, saber dónde está un objeto implica abrir múltiples cajas o depender de la memoria de una sola persona.

### Objetivos Principales

* **Inventario jerárquico simple:** Organizar el hogar en **Almacenes → Cajas → Productos**, registrando cantidades de unidades, nombres, descripciones, fotos y fechas de ciclo de vida.
* **Acceso instantáneo vía QR o búsqueda manual:** Escanear el código QR pegado en una caja física abre directamente la aplicación en la ficha de esa caja, y también se puede ubicar manualmente ingresando su ID o nombre.
* **Operación ágil:** Alta, baja (envío a papelera), modificación y búsqueda de cajas y artículos en pocos toques o clics.
* **Portabilidad total de datos sin servidores propios:** Toda la información del inventario (archivo **SQLite**, archivo de bloqueo y subcarpeta de fotos) vive dentro de una **carpeta dedicada y compartida en Google Drive**.
* **Asistencia inteligente (etapa final):** Permitir consultas en lenguaje natural sobre el inventario mediante IA usando la propia API Key del usuario.

---

## 2. Requerimientos Funcionales (RF)

* **RF-01 Gestión de Almacenes:** Crear, listar, editar y enviar a papelera ubicaciones del hogar con descripción, fotos y trazabilidad de fechas.
* **RF-02 Gestión de Cajas:** Crear, editar, reubicar entre almacenes y enviar a papelera cajas, visualizando su historial de fechas.
* **RF-03 Gestión de Productos y Contenido:** Cargar cualquier artículo directamente dentro de una caja indicando su `nombre`, `descripcion`/notas, múltiples fotografías adjuntas en JSON (`fotos`, mostrando únicamente la primera como miniatura predeterminada en la vista de caja y habilitando la galería completa y vista en pantalla completa al expandir) y, opcionalmente, su cantidad exacta (`cantidad`, asumiendo `1` por defecto y ocultando la cantidad salvo cuando el usuario decida especificarla vía `mostrar_cantidad`), sin obligación de catalogarlo antes en `tbl_catalogo`, o vinculándolo opcionalmente a un producto del catálogo.
* **RF-04 Movimiento rápido entre cajas:** Permitir transferir unidades de un artículo de una caja a otra en una sola acción atómica.
* **RF-05 Generación y exportación de etiquetas PDF/QR con plantillas:** Generar etiquetas listas para imprimir en hojas **A4 / Carta** (plancha en grilla o etiqueta grande individual) y en **rollo térmico portátil de 57 mm**, mostrando código QR (`ID_CAJA`), número `#ID` legible, nombre de la caja y ubicación opcional.
* **RF-06 Escáner QR y acceso por ID/Nombre:** Escanear desde la cámara para abrir la caja o buscarla manualmente escribiendo su ID o nombre.
* **RF-07 Buscador global instantáneo:** Buscar por texto en tiempo real usando el índice virtual `FTS5` entre productos activos, descripciones, cajas y almacenes.
* **RF-08 Enlace y QR para compartir la carpeta del inventario:** Generar y leer un **código QR** o **enlace compartible** (`boxhome://conectar?folder=<ID_CARPETA_DRIVE>&db=<ID_INVENTARIO_DB>`) para vincular cualquier nuevo dispositivo a la carpeta compartida del inventario en Google Drive, pensado para cualquier usuario general sin cuentas internas.
* **RF-09 Pantalla de Archivados / Papelera:** Listar almacenes, cajas y artículos dados de baja (`fecha_baja IS NOT NULL`) para restaurarlos o eliminarlos definitivamente junto con sus imágenes en Google Drive.
* **RF-10 Búsqueda en lenguaje natural con IA (Fase final - BYOK):** Consultar el inventario mediante frases cotidianas utilizando una API Key propia de Gemini configurada en el dispositivo.

---

## 3. Requerimientos No Funcionales (RNF)

* **RNF-01 Soporte multiplataforma y alcance por etapas:** Una única base de código Flutter con distribución activa mediante instaladores/paquetes nativos (sin modo portable) para **Android** (`.apk`), **Windows** (`.exe`) y **Linux** (Arch `.pkg.tar.zst`, `.deb`, Fedora `.rpm`). El soporte para **iOS (iPhone)** (así como distribución firmada en ecosistema Apple) queda **documentado y marcado para implementación a futuro**, sin pago de tiendas oficiales.
* **RNF-02 Consistencia ante concurrencia y migraciones:** Cero corrupción del archivo `.db` gracias al archivo `.lock` único actualizado con `If-Match` (`etag`), verificación de integridad, transacciones SQLite y control de versiones de esquema mediante `PRAGMA user_version`.
* **RNF-03 Eficiencia de red y almacenamiento:** Archivo `.db` compacto, compresión automática de fotos (`máx. 1600 px`, JPEG `80%`) referenciadas por `fileId` y descarga únicamente bajo demanda.
* **RNF-04 Conectividad obligatoria (sin interacción offline):** La aplicación exige conexión activa a Internet para interactuar; ante falta de red, bloquea las acciones de interfaz e informa al usuario para garantizar que nunca se consulte ni modifique un estado desincronizado.
* **RNF-05 Licencia libre y distribución sin costo:** Código publicado bajo licencia **GPL** y distribuido gratuitamente de forma directa en GitHub Releases, sin publicar en tiendas comerciales pagas.
* **RNF-06 Ergonomía y navegación tipo navegador web en ventana única:** En el producto final (`app/`), soportar historial unificado Back/Forward (`Mouse 4/5`, `Alt + ←/→`, `Cmd + [/]` y botón/gesto Atrás nativo vía `PopScope`), restauración instantánea de vista/scroll desde sesión local, recarga contextual (`F5` / `Ctrl + R` / `Ctrl + Shift + R`), búsqueda en página (`Ctrl + F`), zoom persistido (`80%`–`150%`), navegación por teclado sin interferir en campos de texto enfocados, menús contextuales (`boxhome://caja/<id>`), protección de formularios con cambios sin guardar y controles opcionales en la barra superior (`←`, `→`, `↻`) ocultos por defecto para mantener limpia la barra superior, y deslizar hacia abajo para recargar en móvil.

---

## 4. Acceso mediante QR, Búsqueda Manual y Etiquetas PDF

En **BoxHome** existen dos usos principales de códigos QR y enlaces: **vincular dispositivos a la carpeta compartida del inventario** y **abrir directamente cada caja física**.

### 4.1 Compartir la Carpeta del Inventario por QR o Enlace

* Desde los ajustes de **BoxHome**, cualquier usuario puede tocar *"Compartir inventario"* para gestionar el permiso compartido en Google Drive y generar un **código QR** junto con un **enlace compartible** (ej. `boxhome://conectar?folder=<ID_CARPETA_DRIVE>&db=<ID_INVENTARIO_DB>`).
* Al compartir la **carpeta completa del inventario** (y no solo el archivo `.db` aislado), todos los integrantes del hogar obtienen acceso coordinado tanto a `inventario.db` como a `inventario.db.lock` y a la subcarpeta `/fotos/`.
* Para sumar otro teléfono o PC, el nuevo usuario escanea ese QR o abre el enlace, autoriza el acceso a Google Drive en su dispositivo y queda conectado automáticamente al inventario compartido.

### 4.2 Identificación de Cajas y Etiquetas PDF

Cada caja física debe poder identificarse tanto de forma automática (escaneo) como de forma manual (lectura directa de la etiqueta):

* **Datos visibles en toda caja y etiqueta:**
  1. **Código QR:** Codifica el enlace directo hacia la aplicación (ej. `boxhome://caja/14`) para apertura inmediata al escanear con la cámara.
  2. **ID de la caja (`id_caja`):** Número corto y muy visible (ej. `#14`) para buscar la caja a mano en la app sin necesidad de usar la cámara.
  3. **Nombre de la caja (`nombre`):** Título descriptivo claro (ej. *"Cosas de Navidad"*) para identificarla a simple vista y buscarla por texto.
  4. **Ubicación (opcional):** Nombre del almacén asignado (ej. *"Galpón - Piso de arriba"*) para saber dónde devolverla al terminar.
* **Plantillas PDF listas para imprimir (A4 / Carta / Térmica portátil 57 mm):**
  * **Plancha en grilla (múltiples etiquetas por hoja):** Disposición compacta (`2 × 4` o `3 × 7` etiquetas por página con líneas guía de corte), ideal al organizar o mudar varias cajas a la vez.
  * **Etiqueta grande individual:** Tipografía y código QR de gran tamaño para cajas grandes ubicadas en estanterías altas, bauleras o depósitos.
  * **Mini impresora térmica portátil (`57 mm`):** Formato continuo angosto (compatible con rollos térmicos estándar de `57/58 mm`) con 1 etiqueta por corte.
* **Comportamiento al abrir la caja:**
  * Con conexión activa, la app verifica que la copia local esté sincronizada con Drive, muestra el listado de contenido de inmediato (sin descargar fotos hasta que el usuario toque para verlas) y, si la caja se encuentra en **Archivados / Papelera** (`fecha_baja IS NOT NULL`), lo advierte permitiendo restaurarla en un toque.

---

## 5. Ejemplo Completo de Uso

Caso práctico de extremo a extremo: guardar las cosas de Navidad en el **galpón del piso de arriba**.

### Parte 1: Organización, Etiqueta y Carga Inicial

![Ejemplo Parte 1 — Registro de almacén, caja y etiqueta PDF](imgs/ejemplo_1_registro.png)

1. **Registrar el almacén (`tbl_almacen`):**
   * **Ubicación (`ubicacion`):** `Galpón - Piso de arriba` (`id_almacen = 1`)
   * **Descripción (`descripcion`):** *Estantería metálica del fondo, estante superior.*
   * **Foto (`fotos`):** Se toma una foto del espacio; la app la redimensiona a `1600 px` máx., la comprime en JPEG (`80%`), la sube a `/fotos/` en la carpeta compartida de Drive y guarda su `fileId` en formato JSON.
2. **Crear la caja e imprimir su etiqueta (`tbl_caja`):**
   * **ID / Nombre (`id_caja` / `nombre`):** `#14` — `Cosas de Navidad`
   * **Descripción (`descripcion`):** *Caja plástica grande, tapa roja.*
   * **Etiqueta PDF:** Se elige la plantilla deseada (hoja **A4**, **Carta** o rollo **térmico portátil de 57 mm**) y se genera el **PDF listo para imprimir** con el código **QR** (`boxhome://caja/14?folder=…&db=…`, que identifica también el inventario), el **ID `#14`** y el nombre **`Cosas de Navidad`**, pegándolo por fuera de la caja cerrada.
3. **Cargar el contenido (`tbl_producto_x_caja` y, opcionalmente, `tbl_catalogo`):**
   * **Cargados directo en la caja (sin catálogo previo, `id_catalogo = NULL`):**
     * `nombre`: `Árbol de Navidad` · `descripcion`: *Plegable 1.8m, con pie metálico* (cantidad no especificada; guarda `cantidad = 1` y `mostrar_cantidad = 0`, por lo que no se muestra cantidad en pantalla).
     * `nombre`: `Decoraciones y esferas` · `descripcion`: *Bolas rojas/doradas y estrella de punta* (`cantidad = 24` unidades).
   * **Vinculado opcionalmente al catálogo (`tbl_catalogo`):**
     * `nombre`: `Luces LED cálidas` (`cantidad = 3` unidades; en `tbl_producto_x_caja.descripcion` se anota *"Guirnaldas de 10m, todas probadas"*).

### Parte 2: Búsqueda, Apertura y Actualización Compartida

![Ejemplo Parte 2 — Búsqueda, apertura por QR y sincronización con bloqueo](imgs/ejemplo_2_uso.png)

1. **Buscar sin abrir cajas:** Otro integrante de la familia abre **BoxHome** con conexión a Internet y escribe **`"luces"`** en el buscador. El índice `FTS5` muestra al instante que están en la **Caja `#14` (*Cosas de Navidad*)** ubicada en el **`Galpón - Piso de arriba`**.
2. **Abrir la caja directamente:** Escanea el QR de la etiqueta (`boxhome://caja/14`) o busca manualmente `#14` / `"Cosas de Navidad"`. Las fotos permanecen sin descargar hasta que el usuario toque para verlas.
3. **Retirar un artículo y actualizar el stock:** Saca **1 juego de luces LED** y resta `1` unidad en la app: `cantidad` pasa de `3` a **`2`**.
4. **Guardado seguro sin pisar cambios:** BoxHome toma el bloqueo sobre `inventario.db.lock` validando su `etag` (`If-Match`), descarga el último `inventario.db`, verifica `PRAGMA user_version`, guarda el cambio en SQLite, sube el archivo actualizado y libera `inventario.db.lock` a `"free"`. Desde ese momento, cualquier otro dispositivo del hogar ve que quedan **2 juegos de luces LED**.
