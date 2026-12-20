-- Migracion 1.4.0: Copilot en la mesa. La corre el propietario UNA sola vez:
--   npx wrangler d1 execute wao-ai-hub --remote --file scripts/migracion-copilot.sql
--
-- entradas.autor tiene un CHECK con cuatro IAs y SQLite no permite cambiar un CHECK:
-- esta migracion reconstruye solo entradas con CHECK de cinco IAs, conservando todos
-- los datos, todos los ids y el sqlite_sequence de entradas, y recrea el indice unico
-- de idempotencia y los dos triggers de solo agregar. tareas no se toca: desde 1.3.0
-- no tiene columna de autor ni de turno.
--
-- Orden (README, "Actualizar a 1.4.0"): KEY_COPILOT creada (ya puesta por el
-- propietario el 2026-12-20), pausa de escrituras del equipo, punto de restauracion
-- y exportacion, ESTA migracion, revisiones y si final del propietario nombrando el
-- PR, y recien ahi el merge (merge = despliegue por Workers Builds). La base migrada
-- es compatible hacia atras: el worker 1.3.0 sigue escribiendo sobre ella (los autores
-- viejos siguen validos y la llave extra KEY_COPILOT la ignora, le responde 401), asi
-- que si el despliegue falla se puede volver al worker viejo sin restaurar la base.
-- Correrla de nuevo reconstruiria la tabla otra vez sin cambiar el resultado, pero no
-- hace falta: una sola vez, con la pausa de escrituras.
-- Verificado en SQLite local (test/mesa.test.mjs); contra D1 real
-- no se ejecuto nada al preparar este cambio.

PRAGMA defer_foreign_keys = on;

ALTER TABLE entradas RENAME TO entradas_vieja;

CREATE TABLE entradas (
  id       INTEGER PRIMARY KEY AUTOINCREMENT,
  tarea_id TEXT NOT NULL REFERENCES tareas (id),
  autor    TEXT NOT NULL CHECK (autor IN ('Claude','Rumi','Gemini','ChatGPT','Copilot')),
  tipo     TEXT NOT NULL CHECK (tipo IN ('seccion','termine')),
  texto    TEXT NOT NULL,
  creado   TEXT NOT NULL,
  idempotency_key TEXT
);

INSERT INTO entradas (id, tarea_id, autor, tipo, texto, creado, idempotency_key)
SELECT id, tarea_id, autor, tipo, texto, creado, idempotency_key FROM entradas_vieja;

-- El AUTOINCREMENT nuevo deja sqlite_sequence en el id mayor copiado; si la secuencia vieja
-- iba mas adelante (huecos al final), se conserva la vieja para que ningun id se reutilice.
DELETE FROM sqlite_sequence WHERE name = 'entradas';
INSERT INTO sqlite_sequence (name, seq)
SELECT 'entradas', seq FROM sqlite_sequence WHERE name = 'entradas_vieja';

DROP TABLE entradas_vieja;

CREATE UNIQUE INDEX entradas_idempotencia
  ON entradas (tarea_id, autor, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE TRIGGER entradas_no_editar BEFORE UPDATE ON entradas
BEGIN SELECT RAISE(ABORT, 'entradas es solo de agregar'); END;

CREATE TRIGGER entradas_no_borrar BEFORE DELETE ON entradas
BEGIN SELECT RAISE(ABORT, 'entradas es solo de agregar'); END;

PRAGMA defer_foreign_keys = off;
