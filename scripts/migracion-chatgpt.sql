-- Migracion 1.2.0: ChatGPT en la mesa. La corre el propietario UNA sola vez:
--   npx wrangler d1 execute wao-ai-hub --remote --file scripts/migracion-chatgpt.sql
--
-- entradas.autor y tareas.turno_de tienen un CHECK con tres IAs y SQLite no permite cambiar
-- un CHECK: esta migracion reconstruye tareas y entradas con CHECK de cuatro IAs, conservando
-- todos los datos, todos los ids y el sqlite_sequence de entradas, y recrea el indice unico
-- de idempotencia y los dos triggers de solo agregar.
--
-- Orden (README, "Actualizar a 1.2.0"): paso 0 confirmar el plan de ChatGPT, pausa de
-- escrituras del equipo, KEY_CHATGPT creada, punto de restauracion y exportacion, ESTA
-- migracion y despues desplegar el worker 1.2.0. La base migrada es compatible hacia atras:
-- el worker 1.1.0 sigue escribiendo sobre ella (autores y turnos viejos siguen validos y la
-- llave extra KEY_CHATGPT la ignora), asi que si el despliegue falla se puede volver al
-- worker viejo sin restaurar la base. Correrla de nuevo reconstruiria las tablas otra vez
-- sin cambiar el resultado, pero no hace falta: una sola vez, con la pausa de escrituras.
-- Verificado en SQLite local (test/mesa.test.mjs); contra D1 real
-- no se ejecuto nada al preparar este cambio.

PRAGMA defer_foreign_keys = on;

ALTER TABLE entradas RENAME TO entradas_vieja;
ALTER TABLE tareas RENAME TO tareas_vieja;

CREATE TABLE tareas (
  id          TEXT PRIMARY KEY,
  titulo      TEXT NOT NULL,
  estado      TEXT NOT NULL CHECK (estado IN ('PROPUESTA','EN ANÁLISIS','ESPERANDO AL PROPIETARIO','EN CONSTRUCCIÓN','EN REVISIÓN','CERRADA')),
  ronda       INTEGER NOT NULL DEFAULT 1 CHECK (ronda IN (1, 2)),
  turno_de    TEXT NOT NULL DEFAULT 'NINGUNO' CHECK (turno_de IN ('Claude','Rumi','Gemini','ChatGPT','Propietario','NINGUNO')),
  version     INTEGER NOT NULL DEFAULT 0,
  actualizado TEXT NOT NULL
);

INSERT INTO tareas (id, titulo, estado, ronda, turno_de, version, actualizado)
SELECT id, titulo, estado, ronda, turno_de, version, actualizado FROM tareas_vieja;

CREATE TABLE entradas (
  id       INTEGER PRIMARY KEY AUTOINCREMENT,
  tarea_id TEXT NOT NULL REFERENCES tareas (id),
  autor    TEXT NOT NULL CHECK (autor IN ('Claude','Rumi','Gemini','ChatGPT')),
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
DROP TABLE tareas_vieja;

CREATE UNIQUE INDEX entradas_idempotencia
  ON entradas (tarea_id, autor, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE TRIGGER entradas_no_editar BEFORE UPDATE ON entradas
BEGIN SELECT RAISE(ABORT, 'entradas es solo de agregar'); END;

CREATE TRIGGER entradas_no_borrar BEFORE DELETE ON entradas
BEGIN SELECT RAISE(ABORT, 'entradas es solo de agregar'); END;

PRAGMA defer_foreign_keys = off;
