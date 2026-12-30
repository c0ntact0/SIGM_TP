-- Executar com --single-transaction -v ON_ERROR_STOP=1.
-- Indicar explicitamente todos os IDs em duas listas separadas por vírgulas.
-- Uma lista vazia é permitida. Não inferir papéis pelos nomes.
SELECT pg_advisory_xact_lock(53471, 1);
ALTER TABLE tipo_objecto_movel ADD COLUMN perseguidor boolean;
UPDATE tipo_objecto_movel SET perseguidor = true
WHERE id = ANY(string_to_array(:'ids_perseguidores', ',')::integer[]);
UPDATE tipo_objecto_movel SET perseguidor = false
WHERE id = ANY(string_to_array(:'ids_presas', ',')::integer[])
  AND perseguidor IS NULL;
-- IDs sobrepostos são rejeitados.
SELECT 1 / CASE WHEN
    string_to_array(:'ids_perseguidores', ',')::integer[]
    && string_to_array(:'ids_presas', ',')::integer[]
    THEN 0 ELSE 1 END AS listas_disjuntas;
ALTER TABLE tipo_objecto_movel ALTER COLUMN perseguidor SET NOT NULL,
    ALTER COLUMN perseguidor SET DEFAULT false;
\ir ../04_papeis.sql
