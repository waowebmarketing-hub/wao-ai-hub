-- wao-ai-hub (wao-mesa-mcp): schema D1. Sin datos de clientes ni claves. Las llaves viven solo como secretos del worker.

CREATE TABLE tareas (
  id          TEXT PRIMARY KEY,
  titulo      TEXT NOT NULL,
  estado      TEXT NOT NULL CHECK (estado IN ('PROPUESTA','EN ANÁLISIS','ESPERANDO AL PROPIETARIO','EN CONSTRUCCIÓN','EN REVISIÓN','CERRADA')),
  ronda       INTEGER NOT NULL DEFAULT 1 CHECK (ronda IN (1, 2)),
  turno_de    TEXT NOT NULL DEFAULT 'NINGUNO' CHECK (turno_de IN ('Claude','Rumi','Gemini','ChatGPT','Propietario','NINGUNO')),
  version     INTEGER NOT NULL DEFAULT 0,
  actualizado TEXT NOT NULL
);

-- Historial de solo agregar: cada seccion firmada y cada "termine" es una fila. Nadie edita ni borra.
CREATE TABLE entradas (
  id       INTEGER PRIMARY KEY AUTOINCREMENT,
  tarea_id TEXT NOT NULL REFERENCES tareas (id),
  autor    TEXT NOT NULL CHECK (autor IN ('Claude','Rumi','Gemini','ChatGPT')),
  tipo     TEXT NOT NULL CHECK (tipo IN ('seccion','termine')),
  texto    TEXT NOT NULL,
  creado   TEXT NOT NULL,
  idempotency_key TEXT
);

-- Un reintento con la misma idempotency_key de la misma IA en la misma tarea no duplica la
-- entrada. Sin llave (NULL) no hay limite: el historial sigue siendo de solo agregar.
CREATE UNIQUE INDEX entradas_idempotencia
  ON entradas (tarea_id, autor, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE TRIGGER entradas_no_editar BEFORE UPDATE ON entradas
BEGIN SELECT RAISE(ABORT, 'entradas es solo de agregar'); END;

CREATE TRIGGER entradas_no_borrar BEFORE DELETE ON entradas
BEGIN SELECT RAISE(ABORT, 'entradas es solo de agregar'); END;

CREATE TABLE registro (
  id          INTEGER PRIMARY KEY CHECK (id = 1),
  texto       TEXT NOT NULL,
  actualizado TEXT NOT NULL
);

-- Contador publico que lee el vigilante de Rumi (GET /version). Solo un numero.
CREATE TABLE meta (
  clave TEXT PRIMARY KEY,
  valor INTEGER NOT NULL
);

INSERT INTO meta (clave, valor) VALUES ('version', 0);
INSERT INTO registro (id, texto, actualizado) VALUES (1, '(vacio: cargalo con scripts/cargar-registro.sql)', '1970-01-01T00:00:00.000Z');
