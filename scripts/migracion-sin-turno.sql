-- Migracion 1.3.0: eliminar el mecanismo de turno. La corre el propietario UNA sola vez:
--   npx wrangler d1 execute wao-ai-hub --remote --file scripts/migracion-sin-turno.sql
--
-- Orden (README, "Actualizar a 1.3.0"): pausa de escrituras, punto de restauracion y
-- exportacion, ESTA migracion y despues merge del PR (merge = despliegue). El worker 1.3.0
-- no lee turno_de; el worker 1.2.0 si lo lee en leer_estado, leer_tarea_en_analisis,
-- ver_turno y marcar_termine, asi que no se despliega 1.3.0 antes de migrar ni se revierte
-- a 1.2.0 despues sin restaurar la base o reponer la columna.
--
-- Reconstruye tareas sin turno_de y entradas sin cambiar sus datos: conserva tareas,
-- entradas historicas (incluidas las viejas tipo 'termine'), ids, sqlite_sequence, indice
-- de idempotencia y triggers de solo agregar. tipo conserva 'termine' solo como historial;
-- el worker 1.3.0 unicamente crea filas 'seccion'.
-- Verificado en SQLite local (test/mesa.test.mjs); contra D1 real no se ejecuto nada al
-- preparar este cambio.

PRAGMA defer_foreign_keys = on;

ALTER TABLE entradas RENAME TO entradas_vieja;
ALTER TABLE tareas RENAME TO tareas_vieja;

CREATE TABLE tareas (
  id          TEXT PRIMARY KEY,
  titulo      TEXT NOT NULL,
  estado      TEXT NOT NULL CHECK (estado IN ('PROPUESTA','EN ANÁLISIS','ESPERANDO AL PROPIETARIO','EN CONSTRUCCIÓN','EN REVISIÓN','CERRADA')),
  ronda       INTEGER NOT NULL DEFAULT 1 CHECK (ronda IN (1, 2)),
  version     INTEGER NOT NULL DEFAULT 0,
  actualizado TEXT NOT NULL
);

INSERT INTO tareas (id, titulo, estado, ronda, version, actualizado)
SELECT id, titulo, estado, ronda, version, actualizado FROM tareas_vieja;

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
