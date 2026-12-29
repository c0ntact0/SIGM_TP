-- Fase 3.6.4.1: congelar a configuração durante uma execução.
-- O motor deve adquirir o mesmo bloqueio antes de ler a configuração.
CREATE FUNCTION proteger_configuracao_activa()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF current_setting('transaction_isolation') <> 'read committed' THEN
        RAISE EXCEPTION 'As escritas do modelo requerem READ COMMITTED'
            USING ERRCODE='0A000';
    END IF;
    PERFORM pg_advisory_xact_lock(53471,1);
    IF EXISTS (SELECT 1 FROM simulacao WHERE fim IS NULL) THEN
        RAISE EXCEPTION 'Configuração imutável durante uma simulação: % (%)',
            TG_TABLE_NAME,TG_OP USING ERRCODE='23514';
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER tr_tipo_terreno_configuracao
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON tipo_terreno
FOR EACH STATEMENT EXECUTE FUNCTION proteger_configuracao_activa();

CREATE TRIGGER tr_tipo_objecto_movel_configuracao
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON tipo_objecto_movel
FOR EACH STATEMENT EXECUTE FUNCTION proteger_configuracao_activa();

CREATE TRIGGER tr_objecto_movel_configuracao
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON objecto_movel
FOR EACH STATEMENT EXECUTE FUNCTION proteger_configuracao_activa();

CREATE TRIGGER tr_mobilidade_terreno_configuracao
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON mobilidade_terreno
FOR EACH STATEMENT EXECUTE FUNCTION proteger_configuracao_activa();

CREATE TRIGGER tr_perseguir_configuracao
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON perseguir
FOR EACH STATEMENT EXECUTE FUNCTION proteger_configuracao_activa();
