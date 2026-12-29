-- Fase 3.7.1: vistas espaciais para visualização no QGIS.
CREATE VIEW v_espaco AS
SELECT id, inicio, fim, passo_temporal, g_espaco AS geo
FROM simulacao
ORDER BY inicio DESC,id DESC
LIMIT 1;

CREATE VIEW v_terrenos AS
SELECT t.id,t.nome,tt.nome AS tipo_terreno,tt.prioridade,
    t.g_terreno AS geo
FROM terreno t JOIN tipo_terreno tt ON tt.id=t.id_tipo_terreno;

CREATE VIEW v_objectos_moveis AS
SELECT o.id,o.nome,o.cor,tm.nome AS tipo_objecto,o.presa_activa,
    c.estado::text AS estado,c.orientacao,
    norma((c.velocidade).linear) AS velocidade_linear,
    norma((c.aceleracao).linear) AS aceleracao_linear,
    (c.velocidade).angular AS velocidade_angular,
    (c.aceleracao).angular AS aceleracao_angular,
    ST_Translate(ST_Rotate(o.g_figura,c.orientacao),
        ST_X(c.g_posicao),ST_Y(c.g_posicao))::geometry(Polygon,0) AS geo
FROM objecto_movel o JOIN cinematica c ON c.id_objecto=o.id
JOIN tipo_objecto_movel tm ON tm.id=o.id_tipo_objecto
WHERE c.activo;

-- Uma linha por objeto na última execução; não unir execuções distintas.
-- Excluir trajetórias sem deslocamento (incluindo o passo zero isolado).
CREATE VIEW v_trajectorias AS
SELECT o.id,o.nome,o.cor,h.id_simulacao,
    min(h.instante) AS instante_inicial,max(h.instante) AS instante_final,
    ST_MakeLine(h.g_posicao ORDER BY h.num_passo)::geometry(LineString,0) AS geo
FROM cinematica_hist h JOIN objecto_movel o ON o.id=h.id_objecto
JOIN v_espaco e ON e.id=h.id_simulacao
GROUP BY o.id,o.nome,o.cor,h.id_simulacao
HAVING count(DISTINCT ST_AsEWKB(h.g_posicao))>1;
