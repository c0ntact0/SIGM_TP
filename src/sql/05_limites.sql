-- Saturação cinemática; mantém os CHECK e triggers estritos.
-- Limitação de vetores em precisão dupla.
CREATE FUNCTION limitar_vector(x double precision, y double precision, limite double precision)
RETURNS t_vector LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    m double precision;
    n double precision;
    r t_vector;
    anterior t_vector;
    margem constant double precision := 1 - power(2::double precision,-52);
BEGIN
    IF NOT (limite >= 0 AND limite < 'Infinity'::double precision)
       OR NOT (x > '-Infinity'::double precision AND x < 'Infinity'::double precision)
       OR NOT (y > '-Infinity'::double precision AND y < 'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Componentes e limite devem ser finitos; limite não negativo'
            USING ERRCODE = '22023';
    END IF;
    m := greatest(abs(x),abs(y));
    IF m = 0 OR limite = 0 THEN
        RETURN ROW(0,0)::t_vector;
    END IF;
    -- Norma escalada para evitar overflow no quadrado de componentes grandes.
    n := sqrt(power(x/m,2)+power(y/m,2));
    IF m > limite::double precision/n THEN
        x := (x/m)*(limite::double precision/n);
        y := (y/m)*(limite::double precision/n);
    END IF;
    r := ROW(x,y)::t_vector;
    -- Verificação com a mesma expressão dos triggers de integridade.
    WHILE sqrt(power((r).x::double precision,2)+power((r).y::double precision,2)) > limite LOOP
        anterior := r;
        r := ROW((r).x*margem,(r).y*margem)::t_vector;
        -- Caso extremo subnormal: a margem pode não alterar o valor armazenado.
        IF r IS NOT DISTINCT FROM anterior THEN
            r := ROW((r).x*0.5,(r).y*0.5)::t_vector;
        END IF;
    END LOOP;
    RETURN r;
END;
$$;

CREATE OR REPLACE FUNCTION limitar_vector(vec t_vector, limite double precision)
RETURNS t_vector LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF NOT (limite >= 0 AND limite < 'Infinity'::double precision) THEN
        RAISE EXCEPTION 'O limite deve ser finito e não negativo' USING ERRCODE = '22023';
    END IF;
    IF (vec).x IS NULL OR (vec).y IS NULL THEN
        RETURN NULL;
    END IF;
    RETURN limitar_vector((vec).x::double precision,(vec).y::double precision,limite);
END;
$$;

CREATE FUNCTION limitar_escalar(valor double precision, limite double precision)
RETURNS double precision LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF NOT (limite >= 0 AND limite < 'Infinity'::double precision)
       OR NOT (valor > '-Infinity'::double precision AND valor < 'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Valor e limite devem ser finitos; limite não negativo'
            USING ERRCODE = '22023';
    END IF;
    RETURN greatest(-limite,least(valor,limite));
END;
$$;

CREATE FUNCTION limitar_velocidade(v t_velocidade, limite_linear double precision, limite_angular double precision)
RETURNS t_velocidade LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT ROW(limitar_vector((v).linear,limite_linear),
               limitar_escalar((v).angular::double precision,limite_angular))::t_velocidade;
$$;

CREATE FUNCTION limitar_aceleracao(a t_aceleracao, limite_linear double precision, limite_angular double precision)
RETURNS t_aceleracao LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT ROW(limitar_vector((a).linear,limite_linear),
               limitar_escalar((a).angular::double precision,limite_angular))::t_aceleracao;
$$;

-- Euler explícito: limitar aceleração antes da integração e velocidade após.
-- A posição e orientação usam a velocidade inicial, já limitada.
CREATE FUNCTION novo_cinematica_limitada(c cinematica, t tipo_objecto_movel, tempo double precision)
RETURNS cinematica LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    r cinematica := c;
    v t_velocidade;
    a t_aceleracao;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    v := limitar_velocidade(c.velocidade,t.velocidade_max,t.velocidade_angular_max);
    a := limitar_aceleracao(c.aceleracao,t.aceleracao_max,t.aceleracao_angular_max);
    r.g_posicao := novo_posicao(c.g_posicao,v,tempo);
    r.orientacao := novo_orientacao(c.orientacao,v,tempo);
    r.aceleracao := a;
    -- Saturar a velocidade candidata antes de devolver o estado.
    r.velocidade := ROW(
        limitar_vector(((v).linear).x::double precision + ((a).linear).x::double precision*tempo,
                       ((v).linear).y::double precision + ((a).linear).y::double precision*tempo,
                       t.velocidade_max),
        limitar_escalar((v).angular::double precision + (a).angular::double precision*tempo,
                        t.velocidade_angular_max)
    )::t_velocidade;
    RETURN r;
END;
$$;
