-- Fase 3.6.3: operações espaciais sem escritas nas tabelas.
-- O centro de rotação da figura original é (0,0).
CREATE FUNCTION raio_envolvente(figura geometry)
RETURNS double precision LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    r double precision;
BEGIN
    IF ST_GeometryType(figura)<>'ST_Polygon' OR ST_NDims(figura)<>2
       OR ST_SRID(figura)<>0 OR ST_IsEmpty(figura) OR NOT ST_IsValid(figura)
       OR NOT (ST_Area(figura)>0 AND ST_Area(figura)<'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Figura original inválida' USING ERRCODE='22023';
    END IF;
    r := ST_MaxDistance(figura,ST_MakePoint(0,0));
    IF NOT (r>0 AND r<'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Raio envolvente inválido' USING ERRCODE='22023';
    END IF;
    RETURN r;
END;
$$;

-- Retângulo admissível para o centro, incluindo a fronteira.
CREATE FUNCTION limites_objecto(espaco geometry, raio double precision)
RETURNS geometry LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    xmin double precision;
    xmax double precision;
    ymin double precision;
    ymax double precision;
BEGIN
    IF ST_GeometryType(espaco)<>'ST_Polygon' OR ST_NDims(espaco)<>2
       OR ST_SRID(espaco)<>0 OR ST_IsEmpty(espaco) OR NOT ST_IsValid(espaco)
       OR NOT (ST_Area(espaco)>0 AND ST_Area(espaco)<'Infinity'::double precision)
       OR NOT ST_Equals(espaco,ST_Envelope(espaco))
       OR NOT (raio>0 AND raio<'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Espaço ou raio inválido' USING ERRCODE='22023';
    END IF;
    xmin := ST_XMin(espaco)+raio;
    xmax := ST_XMax(espaco)-raio;
    ymin := ST_YMin(espaco)+raio;
    ymax := ST_YMax(espaco)-raio;
    IF NOT (xmin<xmax AND ymin<ymax) THEN
        RAISE EXCEPTION 'Objeto demasiado grande para o espaço' USING ERRCODE='22023';
    END IF;
    RETURN ST_MakeEnvelope(xmin,ymin,xmax,ymax,0);
END;
$$;

-- Reflexão unidimensional: dobra o percurso num período 2*largura.
-- No contacto exato, considera a direção do deslocamento para contar
-- a reflexão no próprio passo; sem deslocamento não há impacto.
CREATE FUNCTION reflectir_eixo(anterior double precision, candidato double precision,
    inferior double precision, superior double precision)
RETURNS TABLE(posicao double precision, sinal integer)
LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    largura numeric;
    fase numeric;
BEGIN
    IF NOT (inferior<superior AND inferior>'-Infinity'::double precision
        AND superior<'Infinity'::double precision
        AND anterior BETWEEN inferior AND superior
        AND candidato>'-Infinity'::double precision AND candidato<'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Limites ou posições inválidos' USING ERRCODE='22023';
    END IF;
    IF candidato=anterior OR (candidato>inferior AND candidato<superior) THEN
        posicao := candidato; sinal := 1; RETURN NEXT; RETURN;
    END IF;
    IF candidato=inferior OR candidato=superior THEN
        posicao := candidato; sinal := -1; RETURN NEXT; RETURN;
    END IF;
    largura := (superior-inferior)::numeric;
    fase := mod((candidato-inferior)::numeric,2*largura);
    IF fase<0 THEN fase := fase+2*largura; END IF;
    IF fase=0 THEN
        posicao := inferior;
        sinal := CASE WHEN candidato>anterior THEN 1 ELSE -1 END;
    ELSIF fase=largura THEN
        posicao := superior;
        sinal := CASE WHEN candidato>anterior THEN -1 ELSE 1 END;
    ELSIF fase<largura THEN
        posicao := inferior+fase::double precision; sinal := 1;
    ELSE
        posicao := superior-(fase-largura)::double precision; sinal := -1;
    END IF;
    -- Evita resíduos de arredondamento na fronteira.
    posicao := greatest(inferior,least(superior,posicao));
    RETURN NEXT;
END;
$$;

-- Reflete o estado candidato, conservando as normas dos vetores.
-- A orientação é refletida independentemente da direção da velocidade.
CREATE FUNCTION reflectir_cinematica(anterior cinematica, candidato cinematica,
    espaco geometry, raio double precision)
RETURNS cinematica LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    limites geometry;
    rx record;
    ry record;
    r cinematica := candidato;
    paridade integer;
BEGIN
    IF anterior.id_objecto IS DISTINCT FROM candidato.id_objecto THEN
        RAISE EXCEPTION 'Estados de objetos distintos' USING ERRCODE='22023';
    END IF;
    IF anterior.activo IS NOT TRUE THEN RETURN anterior; END IF;
    limites := limites_objecto(espaco,raio);
    SELECT * INTO STRICT rx FROM reflectir_eixo(ST_X(anterior.g_posicao),
        ST_X(candidato.g_posicao),ST_XMin(limites),ST_XMax(limites));
    SELECT * INTO STRICT ry FROM reflectir_eixo(ST_Y(anterior.g_posicao),
        ST_Y(candidato.g_posicao),ST_YMin(limites),ST_YMax(limites));
    r.g_posicao := ST_MakePoint(rx.posicao,ry.posicao);
    IF rx.sinal=1 AND ry.sinal=1 THEN RETURN r; END IF;
    paridade := rx.sinal*ry.sinal;
    r.velocidade := ROW(ROW(rx.sinal*((candidato.velocidade).linear).x,
        ry.sinal*((candidato.velocidade).linear).y)::t_vector,
        paridade*(candidato.velocidade).angular)::t_velocidade;
    r.aceleracao := ROW(ROW(rx.sinal*((candidato.aceleracao).linear).x,
        ry.sinal*((candidato.aceleracao).linear).y)::t_vector,
        paridade*(candidato.aceleracao).angular)::t_aceleracao;
    r.orientacao := normalizar_orientacao(atan2(
        ry.sinal*sin(candidato.orientacao),rx.sinal*cos(candidato.orientacao)));
    RETURN r;
END;
$$;

-- Teste geométrico de um par configurado pelo motor (não consulta PERSEGUIR).
-- Apenas estados activos distintos; contacto inclusivo.
CREATE FUNCTION captura_detectada(perseguidor cinematica, alvo cinematica,
    raio_perseguidor double precision, raio_alvo double precision)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF NOT (raio_perseguidor>0 AND raio_perseguidor<'Infinity'::double precision
        AND raio_alvo>0 AND raio_alvo<'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Raios inválidos' USING ERRCODE='22023';
    END IF;
    RETURN perseguidor.activo IS TRUE AND alvo.activo IS TRUE
        AND perseguidor.id_objecto<>alvo.id_objecto
        AND ST_DWithin(perseguidor.g_posicao,alvo.g_posicao,raio_perseguidor+raio_alvo);
END;
$$;
