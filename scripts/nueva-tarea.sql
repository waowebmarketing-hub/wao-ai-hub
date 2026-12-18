-- Plantilla para abrir una tarea en la mesa. La corre el propietario (o Rumi con su visto bueno):
--   npx wrangler d1 execute wao-mesa-mcp --remote --file scripts/nueva-tarea.sql
-- Cambia los valores entre < >. La mesa no tiene herramienta para crear tareas a proposito.
INSERT INTO tareas (id, titulo, estado, ronda, turno_de, version, actualizado)
VALUES ('<HUB-000N>', '<titulo>', 'EN ANÁLISIS', 1, '<Claude|Rumi|Gemini|Propietario>', 0, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'));
UPDATE meta SET valor = valor + 1 WHERE clave = 'version';
