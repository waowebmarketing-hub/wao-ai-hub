-- Migracion 1.1.0: idempotency_key en entradas. La corre el propietario UNA sola vez:
--   npx wrangler d1 execute wao-ai-hub --remote --file scripts/migracion-idempotencia.sql
--
-- Orden: PRIMERO esta migracion y DESPUES desplegar el worker 1.1.0. El worker nuevo necesita
-- la columna; el worker viejo la ignora (escribe NULL y el indice parcial no lo toca), asi que
-- correrla antes de desplegar no rompe nada. No la corra dos veces: la segunda vez el ALTER
-- TABLE falla porque la columna ya existe, y eso es la senal de que ya estaba aplicada.

ALTER TABLE entradas ADD COLUMN idempotency_key TEXT;

CREATE UNIQUE INDEX entradas_idempotencia
  ON entradas (tarea_id, autor, idempotency_key)
  WHERE idempotency_key IS NOT NULL;
