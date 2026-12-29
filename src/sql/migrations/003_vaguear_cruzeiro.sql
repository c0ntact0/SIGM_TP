-- Executar com psql --single-transaction -v ON_ERROR_STOP=1.
-- Não altera estados cinemáticos nem históricos existentes.
ALTER TABLE tipo_objecto_movel
    ADD COLUMN aceleracao_vaguear double precision NOT NULL DEFAULT 0,
    ADD COLUMN velocidade_vaguear double precision NOT NULL DEFAULT 0,
    ADD CONSTRAINT ck_aceleracao_vaguear CHECK (aceleracao_vaguear >= 0 AND aceleracao_vaguear <= aceleracao_max),
    ADD CONSTRAINT ck_velocidade_vaguear CHECK (velocidade_vaguear >= 0 AND velocidade_vaguear <= velocidade_max);

-- A assinatura antiga coincide com a nova; substituir a função.
\ir ../08_comportamentos.sql
