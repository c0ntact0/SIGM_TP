-- Migração única da fase 2.5.3 anterior.
-- Executar com psql -v ON_ERROR_STOP=1 --single-transaction.
-- Apenas para histórico vazio: não inventa números de ordem para dados antigos.
LOCK TABLE cinematica_hist IN ACCESS EXCLUSIVE MODE;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM cinematica_hist) THEN
        RAISE EXCEPTION 'Histórico não vazio: é necessário definir a correspondência entre instantes e iterações antes de migrar';
    END IF;
END;
$$;

ALTER TABLE cinematica_hist
    DROP CONSTRAINT cinematica_hist_pkey,
    DROP CONSTRAINT cinematica_hist_instante_check,
    ADD COLUMN num_ordem bigint NOT NULL CHECK (num_ordem >= 0),
    ALTER COLUMN instante TYPE double precision
        USING (instante::double precision / 1000.0);

ALTER TABLE cinematica_hist
    ADD CHECK (instante >= 0 AND instante < 'Infinity'::double precision),
    ADD PRIMARY KEY (id_objecto, num_ordem);
