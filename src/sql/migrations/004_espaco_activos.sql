-- Executar com psql --single-transaction -v ON_ERROR_STOP=1.
-- Não inferir limites de execuções antigas a partir dos terrenos atuais.
LOCK TABLE simulacao, cinematica, cinematica_hist, terreno IN ACCESS EXCLUSIVE MODE;
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM simulacao) THEN
        RAISE EXCEPTION 'Migração requer ausência de simulações anteriores; conservar a BD e criar outra de raiz';
    END IF;
END;
$$;
ALTER TABLE simulacao ADD COLUMN g_espaco geometry(Polygon,0) NOT NULL,
    ADD CONSTRAINT ck_simulacao_espaco CHECK (
        ST_SRID(g_espaco)=0 AND NOT ST_IsEmpty(g_espaco)
        AND ST_IsValid(g_espaco)
        AND ST_Area(g_espaco)>0 AND ST_Area(g_espaco)<'Infinity'::double precision
        AND ST_Equals(g_espaco,ST_Envelope(g_espaco))
    );
ALTER TABLE cinematica ADD COLUMN activo boolean NOT NULL DEFAULT true;
ALTER TABLE cinematica_hist ADD COLUMN activo boolean NOT NULL DEFAULT true;
\ir ../04_espaco.sql
\ir ../07_percepcao.sql
\ir ../08_comportamentos.sql
