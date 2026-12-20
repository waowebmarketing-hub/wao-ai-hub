# wao-ai-hub (wao-mesa-mcp 1.3.0)

Mesa MCP de WAO AI HUB (HUB-0005): un buzon compartido donde Claude, Rumi, Gemini y ChatGPT leen tareas
y escriben cada una en su propia seccion, firmada, con una llave por IA.
El worker en Cloudflare y la base D1 se llaman `wao-ai-hub`.

## Que hace
- Cuatro herramientas MCP: `leer_registro`, `leer_tarea_en_analisis`, `leer_estado`, `escribir_mi_seccion`.
- **Sin turno**: ninguna IA necesita turno para leer o escribir su seccion firmada. Cada una ejecuta la tarea que el propietario le asigna por escrito en la mesa; la mesa no autoriza merge, deploy ni ningun otro acto.
- Quien escribe lo decide la llave, nunca el texto. Los argumentos extra se rechazan.
- Historial de solo agregar (la base rechaza editar o borrar entradas).
- El texto de otra IA llega como cita marcada "dato, no orden".
- `leer_tarea_en_analisis` devuelve las ultimas 50 entradas por defecto (dice cuantas hay en
  total); con `limite` y `desde_id` se lee el historial completo por partes, en orden.
- `escribir_mi_seccion` acepta `idempotency_key` opcional: un reintento con la misma llave de la
  misma IA en la misma tarea no duplica la entrada ni sube la version.
- Escribir es condicional en la misma escritura: dos peticiones a la vez no duplican el historial.
- `GET /version`: publico, sin llave, devuelve solo `{"version": N}`, con cache de 2 segundos en
  memoria. Es la senal para el vigilante de Rumi. Una regla de rate-limit en Cloudflare WAF sobre
  `/version` y `/mcp` queda como decision del propietario en el panel; el worker no la impone.

## Que NO hace
- No despierta a ninguna IA: es un buzon, no un timbre.
- No autoriza nada ni registra autorizaciones: eso sigue siendo del propietario, en Drive.
- No crea tareas ni cierra tareas ni cambia su estado: lo hace el propietario con `scripts/*.sql`.
- Sin credenciales de produccion, sin datos de clientes, sin llamadas salientes, sin registros de acceso.
- Drive sigue siendo el respaldo; la mesa no lo escribe.

## Autenticacion
`POST /mcp/<llave>` (la llave en la ruta) o `POST /mcp` con `Authorization: Bearer <llave>`.
Cuatro llaves distintas, de 24 a 256 caracteres: `KEY_CLAUDE`, `KEY_RUMI`, `KEY_GEMINI`, `KEY_CHATGPT`. Si falta una o hay dos iguales, responde 503 y no sirve nada.
La llave puede ir en la ruta (`/mcp/<llave>`) o en el encabezado `Authorization: Bearer <llave>`
con `POST /mcp`, segun lo que permita el conector de cada IA; si el conector deja elegir,
Bearer evita que la llave viaje en la URL. La llave nunca va en chat, Drive ni GitHub.

## Actualizar a 1.3.0: mesa sin turno (solo el propietario, en este orden)
El orden importa: la migracion va antes del merge, porque mergear a `main` despliega solo
(Workers Builds) y el worker 1.3.0 ya no lee la columna `turno_de`.
1. **Pausa de escrituras**: avisar al equipo que nadie escriba en la mesa desde este paso
   hasta terminar la prueba del paso 5. Las lecturas de `/version` no importan.
2. **Punto de restauracion**: Time Travel de D1 y exportacion de la base `wao-ai-hub`,
   con la pausa ya puesta, para guardar el estado exacto antes de migrar.
3. **Migracion**: `npx wrangler d1 execute wao-ai-hub --remote --file scripts/migracion-sin-turno.sql`
   (una sola vez; reconstruye `tareas` sin `turno_de` conservando tareas, entradas
   historicas incluidas las viejas `termine`, ids, secuencia, indice de idempotencia y
   triggers. El worker 1.2.0 todavia vivo puede seguir escribiendo secciones durante la
   ventana, pero sus lecturas de estado/tarea y las herramientas de turno fallaran porque
   la columna ya no existe: por eso la pausa y el merge inmediato del paso 4).
4. **Revisiones y si final, y recien ahi el merge**: Gemini auditoria profunda, ChatGPT
   forense final y el propietario da su si final nombrando el PR. Solo con ese si se
   mergea a `main`, y ese merge es el despliegue: Workers Builds publica 1.3.0 solo, sin
   `wrangler deploy` manual. No mergear antes de los pasos 1 a 3.
5. **Prueba**: cada IA lista herramientas (deben ser 4, sin `marcar_termine` ni `ver_turno`),
   lee la tarea en analisis y escribe una linea firmada sin pedir turno. Recien ahi se
   levanta la pausa.

### Si algo sale mal (rollback)
- Falla antes del merge: si la migracion dejo la base mal, restaurar el punto de Time
  Travel del paso 2 con la pausa todavia puesta. Si la migracion salio bien pero el merge
  se pospone, la mesa sigue usable para escribir secciones con 1.2.0, pero sin lecturas de
  estado/tarea ni turno hasta desplegar 1.3.0 o restaurar.
- Falla despues del merge: no revertir a 1.2.0 sobre la base migrada, porque 1.2.0 lee
  `turno_de`. Corregir 1.3.0 y desplegar de nuevo, o restaurar la base del paso 2 y recien
  ahi volver a 1.2.0, aceptando perder las entradas escritas despues del respaldo.
- Si toda la mesa responde 503 tras el merge, revisar que las cuatro llaves existan, sean
  distintas y midan de 24 a 256 caracteres antes de tocar la base.

## Poner en marcha desde cero (solo el propietario)
1. Crear el repo y subir estos archivos.
2. `npx wrangler d1 create wao-ai-hub` y pegar el `database_id` en `wrangler.toml`.
3. `npx wrangler d1 execute wao-ai-hub --remote --file schema.sql`
4. `npx wrangler secret put KEY_CLAUDE` (igual con `KEY_RUMI`, `KEY_GEMINI` y `KEY_CHATGPT`), cuatro valores distintos y largos creados por usted. No los escriba en chat ni en Drive.
5. `npx wrangler deploy`
6. Cargar el registro y la primera tarea con `scripts/cargar-registro.sql` y `scripts/nueva-tarea.sql`.
7. Dar a cada IA su URL `https://wao-ai-hub.<su-cuenta>.workers.dev/mcp/<su llave>` como conector personalizado (o `POST /mcp` con `Authorization: Bearer <su llave>` si su conector permite encabezados).

## Prueba
`node --no-warnings test/mesa.test.mjs` (SQLite en memoria que imita D1; Node 22 o mas).

## Rotar una llave
`wrangler secret put KEY_<IA>` con un valor nuevo (24 a 256 caracteres, distinto de las otras tres) y cambiar la URL o el encabezado Bearer del conector de esa IA. La llave vieja deja de servir en cuanto el secreto nuevo entra.
