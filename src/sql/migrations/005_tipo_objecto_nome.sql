-- Executar com psql --single-transaction -v ON_ERROR_STOP=1.
-- Resolver previamente nomes duplicados sem perder referências.
ALTER TABLE tipo_objecto_movel
    ADD CONSTRAINT uq_tipo_objecto_nome UNIQUE (nome);
