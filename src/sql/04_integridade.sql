-- Integridade inter-relacional. Executar numa única transação.
-- Serializa escritas relevantes; leituras QGIS não adquirem este bloqueio.
CREATE FUNCTION bloquear_integridade()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF current_setting('transaction_isolation') <> 'read committed' THEN
        RAISE EXCEPTION 'As escritas do modelo requerem READ COMMITTED'
            USING ERRCODE = '0A000';
    END IF;
    PERFORM pg_advisory_xact_lock(53471, 1);
    IF TG_OP = 'TRUNCATE' AND TG_TABLE_NAME = 'cinematica' THEN
        RAISE EXCEPTION 'TRUNCATE de cinematica não permitido; utilizar DELETE'
            USING ERRCODE = '23514';
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER tr_integridade_bloqueio_objecto
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON objecto_movel
FOR EACH STATEMENT EXECUTE FUNCTION bloquear_integridade();
CREATE TRIGGER tr_integridade_bloqueio_cinematica
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON cinematica
FOR EACH STATEMENT EXECUTE FUNCTION bloquear_integridade();
CREATE TRIGGER tr_integridade_bloqueio_tipo
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON tipo_objecto_movel
FOR EACH STATEMENT EXECUTE FUNCTION bloquear_integridade();
CREATE TRIGGER tr_integridade_bloqueio_perseguir
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON perseguir
FOR EACH STATEMENT EXECUTE FUNCTION bloquear_integridade();
CREATE TRIGGER tr_integridade_bloqueio_simulacao
BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON simulacao
FOR EACH STATEMENT EXECUTE FUNCTION bloquear_integridade();

-- RI01: a FK existente assegura o sentido cinematica -> objecto.
CREATE FUNCTION verificar_cinematica_obrigatoria()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    objecto integer;
BEGIN
    IF TG_TABLE_NAME = 'objecto_movel' THEN
        objecto := NEW.id;
    ELSE
        objecto := OLD.id_objecto;
    END IF;
    IF EXISTS (SELECT 1 FROM objecto_movel WHERE id = objecto)
       AND NOT EXISTS (SELECT 1 FROM cinematica WHERE id_objecto = objecto) THEN
        RAISE EXCEPTION 'Objeto % sem cinemática', objecto USING ERRCODE = '23514';
    END IF;
    RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER ct_objecto_cinematica
AFTER INSERT OR UPDATE OF id ON objecto_movel
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION verificar_cinematica_obrigatoria();

CREATE CONSTRAINT TRIGGER ct_cinematica_objecto
AFTER DELETE OR UPDATE OF id_objecto ON cinematica
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION verificar_cinematica_obrigatoria();

-- RI02: um objeto não pode acumular os dois papéis.
CREATE FUNCTION verificar_papeis_perseguir()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM perseguir p
        WHERE p.id_alvo = NEW.id_perseguidor
           OR p.id_perseguidor = NEW.id_alvo
    ) THEN
        RAISE EXCEPTION 'Objeto não pode ser simultaneamente perseguidor e alvo'
            USING ERRCODE = '23514';
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER tr_perseguir_papeis
AFTER INSERT OR UPDATE OF id_perseguidor, id_alvo ON perseguir
FOR EACH ROW EXECUTE FUNCTION verificar_papeis_perseguir();

-- RI03-RI06: precisão dupla nos cálculos da magnitude.
CREATE FUNCTION verificar_limites_cinematicos(c cinematica, t tipo_objecto_movel)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF sqrt(power(((c.velocidade).linear).x::double precision, 2)
          + power(((c.velocidade).linear).y::double precision, 2)) > t.velocidade_max THEN
        RAISE EXCEPTION 'Objeto %: velocidade linear excede limite', c.id_objecto USING ERRCODE = '23514';
    END IF;
    IF sqrt(power(((c.aceleracao).linear).x::double precision, 2)
          + power(((c.aceleracao).linear).y::double precision, 2)) > t.aceleracao_max THEN
        RAISE EXCEPTION 'Objeto %: aceleração linear excede limite', c.id_objecto USING ERRCODE = '23514';
    END IF;
    IF abs((c.velocidade).angular) > t.velocidade_angular_max THEN
        RAISE EXCEPTION 'Objeto %: velocidade angular excede limite', c.id_objecto USING ERRCODE = '23514';
    END IF;
    IF abs((c.aceleracao).angular) > t.aceleracao_angular_max THEN
        RAISE EXCEPTION 'Objeto %: aceleração angular excede limite', c.id_objecto USING ERRCODE = '23514';
    END IF;
END;
$$;

CREATE FUNCTION verificar_limites_estado()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    t tipo_objecto_movel;
BEGIN
    SELECT tm.* INTO STRICT t
    FROM objecto_movel o JOIN tipo_objecto_movel tm ON tm.id = o.id_tipo_objecto
    WHERE o.id = NEW.id_objecto;
    PERFORM verificar_limites_cinematicos(NEW, t);
    RETURN NULL;
END;
$$;

CREATE TRIGGER tr_cinematica_limites
AFTER INSERT OR UPDATE OF id_objecto, velocidade, aceleracao ON cinematica
FOR EACH ROW EXECUTE FUNCTION verificar_limites_estado();

CREATE FUNCTION verificar_limites_classificacao()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    c cinematica;
    t tipo_objecto_movel;
BEGIN
    SELECT * INTO c FROM cinematica WHERE id_objecto = NEW.id;
    IF FOUND THEN
        SELECT * INTO STRICT t FROM tipo_objecto_movel WHERE id = NEW.id_tipo_objecto;
        PERFORM verificar_limites_cinematicos(c, t);
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER tr_objecto_limites
AFTER UPDATE OF id_tipo_objecto ON objecto_movel
FOR EACH ROW EXECUTE FUNCTION verificar_limites_classificacao();

CREATE FUNCTION verificar_limites_tipo()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    c cinematica;
BEGIN
    FOR c IN SELECT cin.* FROM cinematica cin
        JOIN objecto_movel o ON o.id = cin.id_objecto
        WHERE o.id_tipo_objecto = NEW.id
    LOOP
        PERFORM verificar_limites_cinematicos(c, NEW);
    END LOOP;
    RETURN NULL;
END;
$$;

CREATE TRIGGER tr_tipo_limites
AFTER UPDATE OF velocidade_max, aceleracao_max, velocidade_angular_max, aceleracao_angular_max
ON tipo_objecto_movel
FOR EACH ROW EXECUTE FUNCTION verificar_limites_tipo();

-- RI07: não alterar a figura original enquanto houver uma execução aberta.
CREATE FUNCTION verificar_figura_original()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF ST_AsEWKB(NEW.g_figura) IS DISTINCT FROM ST_AsEWKB(OLD.g_figura)
       AND EXISTS (SELECT 1 FROM simulacao WHERE fim IS NULL) THEN
        RAISE EXCEPTION 'Figura original imutável durante uma simulação'
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER tr_objecto_figura
BEFORE UPDATE OF g_figura ON objecto_movel
FOR EACH ROW EXECUTE FUNCTION verificar_figura_original();

-- Validar também os dados existentes, sem os modificar.
DO $$
DECLARE
    r record;
BEGIN
    IF EXISTS (SELECT 1 FROM objecto_movel o
               WHERE NOT EXISTS (SELECT 1 FROM cinematica c WHERE c.id_objecto = o.id)) THEN
        RAISE EXCEPTION 'Existem objetos sem cinemática' USING ERRCODE = '23514';
    END IF;
    IF EXISTS (SELECT 1 FROM perseguir p JOIN perseguir q ON p.id_alvo = q.id_perseguidor) THEN
        RAISE EXCEPTION 'Existem objetos com papéis de perseguição incompatíveis' USING ERRCODE = '23514';
    END IF;
    FOR r IN SELECT c AS estado, t AS tipo FROM cinematica c
        JOIN objecto_movel o ON o.id = c.id_objecto
        JOIN tipo_objecto_movel t ON t.id = o.id_tipo_objecto
    LOOP
        PERFORM verificar_limites_cinematicos(r.estado, r.tipo);
    END LOOP;
END;
$$;
