-- Operações vetoriais: extensão do modelo relacional (Aula Prática 4).
CREATE FUNCTION soma_vector_vector(a t_vector, b t_vector)
RETURNS t_vector LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT ROW((a).x + (b).x, (a).y + (b).y)::t_vector;
$$;

CREATE FUNCTION subtraccao_vector_vector(a t_vector, b t_vector)
RETURNS t_vector LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT ROW((a).x - (b).x, (a).y - (b).y)::t_vector;
$$;

CREATE FUNCTION produto_vector_por_escalar(vec t_vector, v double precision)
RETURNS t_vector LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT ROW((vec).x * v, (vec).y * v)::t_vector;
$$;

CREATE FUNCTION produto_escalar_por_vector(v double precision, vec t_vector)
RETURNS t_vector LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT produto_vector_por_escalar(vec, v);
$$;

CREATE FUNCTION divisao_vector_por_escalar(vec t_vector, v double precision)
RETURNS t_vector LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF v = 0 THEN
        RAISE EXCEPTION 'Divisão de vetor por zero' USING ERRCODE = '22012';
    END IF;
    RETURN ROW((vec).x / v, (vec).y / v)::t_vector;
END;
$$;

CREATE OPERATOR + (LEFTARG = t_vector, RIGHTARG = t_vector,
    FUNCTION = soma_vector_vector);
CREATE OPERATOR - (LEFTARG = t_vector, RIGHTARG = t_vector,
    FUNCTION = subtraccao_vector_vector);
CREATE OPERATOR * (LEFTARG = t_vector, RIGHTARG = double precision,
    FUNCTION = produto_vector_por_escalar);
CREATE OPERATOR * (LEFTARG = double precision, RIGHTARG = t_vector,
    FUNCTION = produto_escalar_por_vector);
CREATE OPERATOR / (LEFTARG = t_vector, RIGHTARG = double precision,
    FUNCTION = divisao_vector_por_escalar);

-- Norma euclidiana em precisão dupla.
CREATE FUNCTION norma(vec t_vector)
RETURNS double precision LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT sqrt(power((vec).x::double precision, 2)
              + power((vec).y::double precision, 2))::double precision;
$$;

CREATE FUNCTION normalizar(vec t_vector)
RETURNS t_vector LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    n double precision := norma(vec);
BEGIN
    IF n IS NULL OR n = 0 THEN
        RETURN NULL;
    END IF;
    RETURN vec / n;
END;
$$;

CREATE FUNCTION produto_escalar(a t_vector, b t_vector)
RETURNS double precision LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT ((a).x::double precision * (b).x
          + (a).y::double precision * (b).y)::double precision;
$$;

CREATE FUNCTION limitar_vector(vec t_vector, limite double precision)
RETURNS t_vector LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    n double precision := norma(vec);
BEGIN
    IF limite < 0 OR limite >= 'Infinity'::double precision THEN
        RAISE EXCEPTION 'O limite deve ser finito e não negativo'
            USING ERRCODE = '22023';
    END IF;
    IF n IS NULL THEN
        RETURN NULL;
    END IF;
    IF n <= limite THEN
        RETURN vec;
    END IF;
    RETURN vec * (limite / n);
END;
$$;

-- Vetor orientado da origem para o destino, no espaço cartesiano SRID 0.
CREATE FUNCTION vector_entre_pontos(origem geometry, destino geometry)
RETURNS t_vector LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF ST_GeometryType(origem) <> 'ST_Point'
       OR ST_GeometryType(destino) <> 'ST_Point'
       OR ST_IsEmpty(origem) OR ST_IsEmpty(destino)
       OR ST_NDims(origem) <> 2 OR ST_NDims(destino) <> 2
       OR ST_SRID(origem) <> 0 OR ST_SRID(destino) <> 0 THEN
        RAISE EXCEPTION 'São necessários dois pontos 2D não vazios com SRID 0'
            USING ERRCODE = '22023';
    END IF;
    RETURN ROW(
        (ST_X(destino) - ST_X(origem))::double precision,
        (ST_Y(destino) - ST_Y(origem))::double precision
    )::t_vector;
END;
$$;
