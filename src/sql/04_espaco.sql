-- Restrições espaciais e de execução (fase 3.6.2).
CREATE UNIQUE INDEX idx_simulacao_activa ON simulacao ((1)) WHERE fim IS NULL;

-- Chamar no início da execução, sob o bloqueio de integridade.
-- A preparação do cenário pode conter lacunas temporárias.
CREATE FUNCTION validar_cobertura_espaco(espaco geometry)
RETURNS void LANGUAGE plpgsql STABLE AS $$
DECLARE
    uniao geometry;
BEGIN
    SELECT ST_Union(g_terreno) INTO uniao FROM terreno;
    IF espaco IS NULL OR uniao IS NULL OR ST_Equals(espaco,uniao) IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'A união dos terrenos deve coincidir com o espaço de simulação'
            USING ERRCODE='23514';
    END IF;
END;
$$;

CREATE FUNCTION proteger_terrenos_activos()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF current_setting('transaction_isolation') <> 'read committed' THEN
        RAISE EXCEPTION 'As escritas do modelo requerem READ COMMITTED' USING ERRCODE='0A000';
    END IF;
    PERFORM pg_advisory_xact_lock(53471,1);
    IF EXISTS (SELECT 1 FROM simulacao WHERE fim IS NULL) THEN
        RAISE EXCEPTION 'Terrenos imutáveis durante uma simulação' USING ERRCODE='23514';
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER tr_terreno_proteger
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON terreno
FOR EACH STATEMENT EXECUTE FUNCTION proteger_terrenos_activos();

CREATE FUNCTION proteger_parametros_simulacao()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF ST_AsEWKB(NEW.g_espaco) IS DISTINCT FROM ST_AsEWKB(OLD.g_espaco)
       OR NEW.passo_temporal IS DISTINCT FROM OLD.passo_temporal THEN
        RAISE EXCEPTION 'Espaço e passo temporal imutáveis por execução' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER tr_simulacao_parametros
BEFORE UPDATE OF g_espaco,passo_temporal ON simulacao
FOR EACH ROW EXECUTE FUNCTION proteger_parametros_simulacao();
