-- Perceção baseada nos centroides e na orientação (+X, anti-horário).
CREATE INDEX IF NOT EXISTS idx_cinematica_posicao ON cinematica USING gist (g_posicao);

CREATE OR REPLACE FUNCTION desvio_angular(orientacao double precision, direccao double precision)
RETURNS double precision LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT abs(atan2(sin(direccao-orientacao),cos(direccao-orientacao)));
$$;

-- Avalia um par de estados sem consultar tabelas.
-- Para posições coincidentes, a direção é indefinida (NULL) e a visão
-- não exige teste angular. Os limites de distância são inclusivos.
CREATE OR REPLACE FUNCTION avaliar_percepcao(
    observador cinematica, observado cinematica, tipo tipo_objecto_movel
)
RETURNS TABLE (
    distancia double precision,
    desvio double precision,
    visivel boolean,
    proximo boolean,
    percepcionado boolean
)
LANGUAGE sql IMMUTABLE STRICT AS $$
    WITH medidas AS (
        SELECT ST_Distance(observador.g_posicao,observado.g_posicao) AS d,
               CASE WHEN ST_Equals(observador.g_posicao,observado.g_posicao)
                    THEN NULL::double precision
                    ELSE desvio_angular(observador.orientacao,
                        atan2(ST_Y(observado.g_posicao)-ST_Y(observador.g_posicao),
                              ST_X(observado.g_posicao)-ST_X(observador.g_posicao)))
               END AS delta
    ), deteccao AS (
        SELECT d,delta,
               observador.activo IS TRUE AND observado.activo IS TRUE
                   AND observador.id_objecto<>observado.id_objecto
                   AND d<=tipo.distancia_visao
                   AND (delta IS NULL OR delta<=tipo.angulo_visao/2+1e-12) AS v,
               observador.activo IS TRUE AND observado.activo IS TRUE
                   AND observador.id_objecto<>observado.id_objecto
                   AND d<=tipo.distancia_proximidade AS p
        FROM medidas
    )
    SELECT d,delta,v,p,v OR p FROM deteccao;
$$;

-- Lista apenas objetos percecionados, com indicação do mecanismo.
-- ST_DWithin permite pré-seleção espacial pelo índice GiST.
CREATE OR REPLACE FUNCTION objectos_percepcionados(id_observador integer)
RETURNS TABLE (
    id_objecto integer,
    distancia double precision,
    desvio double precision,
    visivel boolean,
    proximo boolean
)
LANGUAGE sql STABLE STRICT AS $$
    SELECT b.id_objecto,p.distancia,p.desvio,p.visivel,p.proximo
    FROM cinematica a
    JOIN objecto_movel o ON o.id=a.id_objecto
    JOIN tipo_objecto_movel t ON t.id=o.id_tipo_objecto
    JOIN cinematica b ON b.id_objecto<>a.id_objecto
        AND ST_DWithin(a.g_posicao,b.g_posicao,
                       greatest(t.distancia_visao,t.distancia_proximidade))
    CROSS JOIN LATERAL avaliar_percepcao(a,b,t) p
    WHERE a.id_objecto=id_observador AND a.activo AND b.activo AND p.percepcionado
    ORDER BY p.distancia,b.id_objecto;
$$;
