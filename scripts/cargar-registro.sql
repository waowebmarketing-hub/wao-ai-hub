-- Carga o reemplaza el texto del registro que leen las IA. Sin claves ni datos de clientes.
--   npx wrangler d1 execute wao-mesa-mcp --remote --file scripts/cargar-registro.sql
UPDATE registro
SET texto = '<pega aqui el texto del REGISTRO MAESTRO, sin comillas simples>',
    actualizado = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
WHERE id = 1;
UPDATE meta SET valor = valor + 1 WHERE clave = 'version';
