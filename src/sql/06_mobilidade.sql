-- Mobilidade determinada pelo centroide no início de cada passo.
CREATE INDEX idx_terreno_geometria ON terreno USING gist (g_terreno);

CREATE FUNCTION terreno_na_posicao(posicao geometry)
RETURNS integer LANGUAGE sql STABLE STRICT AS $$
    SELECT t.id
    FROM terreno t JOIN tipo_terreno tt ON tt.id=t.id_tipo_terreno
    WHERE ST_Covers(t.g_terreno,posicao)
    ORDER BY tt.prioridade DESC,t.id ASC
    LIMIT 1;
$$;

CREATE FUNCTION factor_mobilidade_local(posicao geometry, tipo_objecto integer)
RETURNS double precision LANGUAGE sql STABLE STRICT AS $$
    SELECT COALESCE((
        SELECT m.factor_mobilidade
        FROM terreno t JOIN mobilidade_terreno m
          ON m.id_tipo_terreno=t.id_tipo_terreno
        WHERE t.id=terreno_na_posicao(posicao)
          AND m.id_tipo_objecto=tipo_objecto
    ),1::double precision);
$$;

CREATE FUNCTION limite_velocidade_local(limite double precision, factor double precision)
RETURNS double precision LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF NOT (factor >= 0 AND factor < 'Infinity'::double precision)
       OR NOT (limite >= 0 AND limite < 'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Limite e factor devem ser finitos e não negativos' USING ERRCODE='22023';
    END IF;
    IF factor=0 THEN RETURN 0; END IF;
    IF factor>=1 THEN RETURN limite; END IF;
    RETURN limite*(0.5+0.5*factor);
END;
$$;

-- A aceleração pretendida é uma entrada independente da aceleração
-- efetiva guardada no passo anterior, evitando multiplicação cumulativa.
CREATE FUNCTION novo_cinematica_mobilidade(
    c cinematica, t tipo_objecto_movel,
    pretendida t_aceleracao, factor double precision, tempo double precision
)
RETURNS cinematica LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    candidato cinematica := c;
    tipo_local tipo_objecto_movel := t;
    v t_vector := (pretendida).linear;
    m double precision;
    n double precision;
    escala double precision;
BEGIN
    tipo_local.velocidade_max := limite_velocidade_local(t.velocidade_max,factor);
    IF factor=0 OR t.aceleracao_max=0 THEN
        v := ROW(0,0)::t_vector;
    ELSE
        -- Escalar na direção pretendida e saturar antes de multiplicar
        -- componentes por factores potencialmente muito grandes.
        m := greatest(abs((v).x),abs((v).y));
        IF m>0 THEN
            n := sqrt(power((v).x/m,2)+power((v).y/m,2));
            IF m > (t.aceleracao_max/n)/factor THEN
                escala := t.aceleracao_max/n;
                v := limitar_vector(((v).x/m)*escala,((v).y/m)*escala,t.aceleracao_max);
            ELSE
                v := limitar_vector((v).x*factor,(v).y*factor,t.aceleracao_max);
            END IF;
        END IF;
    END IF;
    candidato.aceleracao := ROW(v,(pretendida).angular)::t_aceleracao;
    RETURN novo_cinematica_limitada(candidato,tipo_local,tempo);
END;
$$;

-- Variante que consulta o terreno e o tipo do objeto na base de dados.
CREATE FUNCTION novo_cinematica_mobilidade(
    c cinematica, pretendida t_aceleracao, tempo double precision
)
RETURNS cinematica LANGUAGE plpgsql STABLE STRICT AS $$
DECLARE
    t tipo_objecto_movel;
BEGIN
    SELECT tm.* INTO STRICT t
    FROM objecto_movel o JOIN tipo_objecto_movel tm ON tm.id=o.id_tipo_objecto
    WHERE o.id=c.id_objecto;
    RETURN novo_cinematica_mobilidade(c,t,pretendida,
        factor_mobilidade_local(c.g_posicao,t.id),tempo);
END;
$$;
