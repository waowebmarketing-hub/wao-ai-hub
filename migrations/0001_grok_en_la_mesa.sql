-- Migracion 1.4.0: Grok en la mesa. La corre el propietario UNA sola vez, como migracion
-- versionada de D1 (no con "d1 execute --file", ver README, "Actualizar a 1.4.0"):
--   npx wrangler d1 migrations apply wao-ai-hub --remote
-- migrations/ contiene SOLO este archivo: apply aplica todo lo que no este registrado.
--
-- entradas.autor tiene un CHECK con cuatro IAs y SQLite no permite cambiar un CHECK:
-- esta migracion reconstruye solo entradas con CHECK de cinco IAs, conservando todos
-- los datos, todos los ids y el sqlite_sequence de entradas, y recrea el indice unico
-- de idempotencia y los dos triggers de solo agregar. tareas no se toca: desde 1.3.0
-- no tiene columna de autor ni de turno, y ninguna tabla referencia a entradas.
--
-- Orden (README, "Actualizar a 1.4.0"): primero las revisiones independientes
-- definidas en Puerta A (revision directa de Rumi del codigo/SQL/tests y auditoria
-- directa de ChatGPT del HEAD vigente, segun decision expresa del propietario), y las
-- puertas previas B/C, incluido el si de merge del propietario nombrando este PR.
-- La revision de solo lectura del 2026-12-20 identifico Time Travel disponible
-- para la D1 existente wao-ai-hub (backend production) y bookmarks devueltos por
-- Cloudflare. Antes de cualquier migracion, volver a verificar bookmark vigente,
-- ventana de retencion y restauracion disponible sobre ESTA misma D1. La retencion
-- depende del plan (7 dias Free / 30 dias Paid segun documentacion); el plan de la
-- cuenta no quedo confirmado. Restaurar es destructivo: sustituye el estado actual
-- por el del bookmark y puede perder escrituras posteriores; requiere pausa y decision
-- expresa del propietario. Esta ruta fue identificada, no ensayada: no prueba rollback
-- ni atomicidad de esta migracion y no cierra F-04.
-- Luego, y solo si se demuestra antes una ruta de recuperacion ejecutable para esta
-- D1 sin crear otra base, el propietario ordena la pausa de escrituras, captura y
-- verifica respaldo/linea base y da un SI separado y expreso para ejecutar ESTA
-- migracion. Despues se hacen las verificaciones posteriores con la pausa activa,
-- solo entonces puede ocurrir el merge (que despliega por Workers Builds). El si de
-- merge no autoriza la migracion y el si de migracion no autoriza el merge.
-- Decision #482 vigente: no staging, no borrar D1, no abrir cupo.
-- Si falla apply o una comprobacion posterior, no inferir que la base sigue en 1.3.0
-- por la mera presencia de entradas y sus objetos: consultar d1_migrations y comparar
-- esquema, filas, secuencia, indices y triggers con la linea base. No reintentar.
-- Si la restauracion in-place deja de estar disponible o no se puede verificar,
-- no iniciar la migracion.
-- La base migrada esta diseñada para ser compatible hacia atras: el worker 1.3.0
-- sigue escribiendo sobre ella (los autores viejos siguen validos y la llave extra
-- KEY_GROK la ignora, le responde 401), sujeto a las comprobaciones reales en D1.
-- Instalacion nueva: schema.sql ya trae cinco autores, no se aplica.
--
-- Verificaciones (F-04a):
-- 1. NO se apaga defer_foreign_keys al final. Cloudflare documenta que ponerlo en off
--    descarta las violaciones pendientes en vez de reportarlas. El diferido solo vale
--    dentro de una transaccion y termina solo con el COMMIT o el ROLLBACK.
-- 2. Tampoco se confia en la comprobacion del COMMIT: en las pruebas locales el DROP de
--    la tabla vieja cancela el conteo de una fila huerfana ya existente y el COMMIT pasa.
-- 3. Por eso hay una guardia explicita ANTES de borrar entradas_vieja. PRAGMA
--    foreign_key_check solo devuelve filas y no aborta nada, asi que la guardia inserta
--    en una tabla con CHECK: si algo no cuadra, el INSERT falla y el archivo se detiene
--    con entradas_vieja todavia intacta. La verificacion posterior con PRAGMA
--    foreign_key_check (vacio) esta en el README, paso 4.
-- Verificado en SQLite local (test/mesa.test.mjs). Contra D1 real no se ejecuto nada
-- al preparar este cambio: la atomicidad y el rollback en D1 estan sin probar aqui.

PRAGMA defer_foreign_keys = on;

ALTER TABLE entradas RENAME TO entradas_vieja;

CREATE TABLE entradas (
  id       INTEGER PRIMARY KEY AUTOINCREMENT,
  tarea_id TEXT NOT NULL REFERENCES tareas (id),
  autor    TEXT NOT NULL CHECK (autor IN ('Claude','Rumi','Gemini','ChatGPT','Grok')),
  tipo     TEXT NOT NULL CHECK (tipo IN ('seccion','termine')),
  texto    TEXT NOT NULL,
  creado   TEXT NOT NULL,
  idempotency_key TEXT
);

INSERT INTO entradas (id, tarea_id, autor, tipo, texto, creado, idempotency_key)
SELECT id, tarea_id, autor, tipo, texto, creado, idempotency_key FROM entradas_vieja;

-- El AUTOINCREMENT nuevo deja sqlite_sequence en el id mayor copiado. Si la secuencia vieja
-- iba mas adelante (huecos al final) se conserva la vieja para que ningun id se reutilice.
DELETE FROM sqlite_sequence WHERE name = 'entradas';
INSERT INTO sqlite_sequence (name, seq)
SELECT 'entradas', seq FROM sqlite_sequence WHERE name = 'entradas_vieja';

-- Guardia: mismo numero de filas, ninguna fila vieja distinta o ausente, ninguna entrada
-- sin su tarea y la misma secuencia. Si algo falla, el INSERT viola el CHECK y se aborta
-- antes de borrar entradas_vieja.
CREATE TABLE migracion_guardia (ok INTEGER NOT NULL CHECK (ok = 1));

INSERT INTO migracion_guardia (ok)
SELECT CASE
  WHEN (SELECT count(*) FROM entradas) <> (SELECT count(*) FROM entradas_vieja) THEN 0
  WHEN (SELECT count(*) FROM (
          SELECT id, tarea_id, autor, tipo, texto, creado, idempotency_key FROM entradas_vieja
          EXCEPT
          SELECT id, tarea_id, autor, tipo, texto, creado, idempotency_key FROM entradas)) > 0 THEN 0
  WHEN (SELECT count(*) FROM entradas e LEFT JOIN tareas t ON t.id = e.tarea_id
        WHERE t.id IS NULL) > 0 THEN 0
  WHEN (SELECT seq FROM sqlite_sequence WHERE name = 'entradas')
       IS NOT (SELECT seq FROM sqlite_sequence WHERE name = 'entradas_vieja') THEN 0
  ELSE 1
END;

DROP TABLE migracion_guardia;

DROP TABLE entradas_vieja;

CREATE UNIQUE INDEX entradas_idempotencia
  ON entradas (tarea_id, autor, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE TRIGGER entradas_no_editar BEFORE UPDATE ON entradas
BEGIN SELECT RAISE(ABORT, 'entradas es solo de agregar'); END;

CREATE TRIGGER entradas_no_borrar BEFORE DELETE ON entradas
BEGIN SELECT RAISE(ABORT, 'entradas es solo de agregar'); END;
