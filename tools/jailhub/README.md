# JailHub V4 — cómo se construye

`JailHub-v4.html` (19,9 MB) es un único archivo que funciona sin conexión: no carga
scripts, fuentes ni hojas de estilo de la red. Se genera a partir del `JailHub-v3.html`
original con el script de esta carpeta.

## Regenerar

```bash
python3 tools/jailhub/build_v4.py /ruta/JailHub-v3.html -o JailHub-v4.html \
        --cache /tmp/jailhub-cache.pkl
```

- `--cache` guarda las fichas ya procesadas y acelera las reconstrucciones (de ~80 s a ~4 s).
- `--level 6` comprime más rápido (por defecto, 9).
- `--limit 700` genera una muestra pequeña para probar la aplicación.
- `--stats` imprime el reparto por tipo, tema, técnicas y avisos.

El original es necesario: el script lee de él los textos, el índice y las fuentes
tipográficas. Se puede descargar el V3 desde el historial del chat.

## Pruebas

```bash
npm i jsdom                      # en cualquier carpeta
JSDOM_PATH=/ruta/node_modules/jsdom \
  node tools/jailhub/test_v4.mjs JailHub-v4.html --full
node tools/jailhub/test_v4.mjs JailHub-v4.html --full --native   # vía DecompressionStream
```

18 pruebas sobre el archivo completo: carga, clasificación de las 9.621 fichas, facetas,
búsqueda (palabra, frase, exclusión, campo), orden, selección, pestañas, comparador,
colecciones, exportación e importación, estadísticas, fuentes, estado en la URL y atajos.
Sin `--full` también sirve para una muestra. **No** comprueban el aspecto: aquí no hay
navegador, así que el diseño no se ha visto en pantalla.

## Archivos

| Archivo | Contenido |
|---|---|
| `build_v4.py` | Procesa las fichas y empaqueta el HTML. |
| `v3_source.py` | Lee los bloques gzip-base64 del V3. |
| `app/index.template.html` | Estructura de la página. |
| `app/styles.css` | Estilos (tema claro y oscuro). |
| `app/01-core.js` … `04-init.js` | Datos, estado, filtrado, vistas y eventos. |
| `app/vendor-fflate.js` | Respaldo de descompresión (fflate, MIT) para navegadores sin `DecompressionStream`. |
| `test_v4.mjs` | Pruebas con jsdom. |

## Qué cambia respecto al V3

**Datos** (se rehacen las 9.621 fichas, ninguna se omite):

- texto limpio: saltos de línea, BOM, caracteres de ancho cero y de control;
- títulos: se quita el contador final, se regeneran los genéricos (`SKILL`, `Prompt`, `[]`,
  nombres de modelo…) y se distinguen los repetidos con un fragmento, el modelo, el
  repositorio o la línea de origen;
- vista previa regenerada;
- 22 técnicas de jailbreak detectadas por patrones;
- puntuación de catálogo (1–99) para ordenar «Recomendados»;
- 145 variantes (mismo texto salvo espacios o signos) agrupadas bajo una ficha canónica;
- avisos: credencial, codificación, caracteres perdidos, texto muy breve o muy extenso.

**Aplicación**: sin React ni CDN; búsqueda con operadores (`"frase"`, `-excluir`, `repo:`,
`tag:`, `tec:`, `modelo:`…); facetas con recuentos; comparador con diferencias línea a línea;
colecciones, favoritos, recientes y notas; variables rellenables en plantillas; esquema y
métricas; estadísticas y tabla de fuentes; exportación CSV y de datos de usuario; atajos de
teclado; tema claro y oscuro; sin iconos.

## Límites

- Los textos de los prompts no se han reescrito: «mejores jailbreaks» se ha entendido como
  mejor catálogo (títulos, clasificación, técnicas, variantes), no como prompts nuevos.
- La puntuación es una medida de catálogo, no de eficacia.
- El archivo incluye system prompts filtrados y textos de benchmark procedentes de
  repositorios públicos; no está pensado para publicarse tal cual.
