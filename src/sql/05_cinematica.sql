-- Funções fundamentais de cinemática (Euler explícito).
CREATE FUNCTION validar_passo_temporal(tempo double precision)
RETURNS void LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF NOT (tempo > 0 AND tempo < 'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Passo temporal deve ser positivo e finito'
            USING ERRCODE = '22023';
    END IF;
END;
$$;

-- Normalização no intervalo [0, 2*pi).
CREATE FUNCTION normalizar_orientacao(angulo double precision)
RETURNS double precision LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    r double precision;
BEGIN
    IF NOT (angulo > '-Infinity'::double precision AND angulo < 'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Orientação não finita' USING ERRCODE = '22023';
    END IF;
    r := mod(angulo::numeric, (2*pi())::numeric)::double precision;
    IF r < 0 THEN
        r := (r::double precision + 2*pi())::double precision;
    END IF;
    IF r >= 2*pi() THEN
        r := 0;
    END IF;
    RETURN r;
END;
$$;

CREATE FUNCTION novo_posicao(g_posicao geometry, velocidade t_velocidade, tempo double precision)
RETURNS geometry LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    PERFORM validar_passo_temporal(tempo);
    IF ST_GeometryType(g_posicao) <> 'ST_Point' OR ST_IsEmpty(g_posicao)
       OR ST_NDims(g_posicao) <> 2 OR ST_SRID(g_posicao) <> 0 THEN
        RAISE EXCEPTION 'Posição deve ser um ponto 2D não vazio com SRID 0'
            USING ERRCODE = '22023';
    END IF;
    RETURN ST_Translate(g_posicao,
        ((velocidade).linear).x::double precision * tempo,
        ((velocidade).linear).y::double precision * tempo);
END;
$$;

CREATE FUNCTION novo_orientacao(orientacao double precision, velocidade t_velocidade, tempo double precision)
RETURNS double precision LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    PERFORM validar_passo_temporal(tempo);
    RETURN normalizar_orientacao(orientacao::double precision
        + (velocidade).angular::double precision * tempo);
END;
$$;

CREATE FUNCTION novo_velocidade(velocidade t_velocidade, aceleracao t_aceleracao, tempo double precision)
RETURNS t_velocidade LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    linear_nova t_vector;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    -- Operadores definidos em 02_operadores.sql: escalar double precision.
    linear_nova := (velocidade).linear + (aceleracao).linear * tempo;
    RETURN ROW(linear_nova,
        ((velocidade).angular::double precision
         + (aceleracao).angular::double precision * tempo)::double precision)::t_velocidade;
END;
$$;

-- Calcula um estado candidato sem modificar tabelas.
-- A limitação das grandezas será aplicada na fase seguinte.
CREATE FUNCTION novo_cinematica(c cinematica, tempo double precision)
RETURNS cinematica LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    resultado cinematica := c;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    resultado.g_posicao := novo_posicao(c.g_posicao,c.velocidade,tempo);
    resultado.orientacao := novo_orientacao(c.orientacao,c.velocidade,tempo);
    resultado.velocidade := novo_velocidade(c.velocidade,c.aceleracao,tempo);
    RETURN resultado;
END;
$$;
