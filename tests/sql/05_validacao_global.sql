-- Apenas na base de dados de validação criada de raiz.
-- Dados persistentes para os testes de COMMIT e concorrência.
BEGIN;
INSERT INTO tipo_objecto_movel(id,nome,velocidade_max,aceleracao_max,
    velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
VALUES (-1,'__validacao_global',10,5,2,1,15,1,4),(-2,'__validacao_presa',10,5,2,1,15,1,4);
UPDATE tipo_objecto_movel SET perseguidor=true WHERE id=-1;

INSERT INTO objecto_movel(id,nome,g_figura,cor,id_tipo_objecto)
SELECT i,'__validacao_' || i,
    ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0),'#FF0000',CASE WHEN i=-1 THEN -1 ELSE -2 END
FROM generate_series(-3,-1) i;

INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
SELECT id,ST_MakePoint(0,0),0,
    ROW(ROW(0,0)::t_vector,0)::t_velocidade,
    ROW(ROW(0,0)::t_vector,0)::t_aceleracao
FROM objecto_movel WHERE id BETWEEN -3 AND -1;

INSERT INTO simulacao(id,passo_temporal,g_espaco,inicio,fim) VALUES
    (-1,0.01,ST_MakeEnvelope(-10,-10,10,10,0),now(),now()),
    (-2,0.05,ST_MakeEnvelope(-10,-10,10,10,0),now(),now());
INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,
    g_posicao,orientacao,velocidade,aceleracao,estado)
SELECT c.id_objecto,s.id,n,n*s.passo_temporal,
    c.g_posicao,c.orientacao,c.velocidade,c.aceleracao,c.estado
FROM cinematica c CROSS JOIN simulacao s CROSS JOIN generate_series(0,2) n
WHERE c.id_objecto BETWEEN -3 AND -1 AND s.id IN (-1,-2);
UPDATE simulacao SET fim=clock_timestamp() WHERE id IN (-1,-2);
COMMIT;

DO $$
BEGIN
    IF (SELECT count(*) FROM cinematica_hist WHERE id_simulacao IN (-1,-2)) <> 18
       OR (SELECT count(*) FROM cinematica_hist WHERE id_objecto=-1 AND num_passo=2
           AND ((id_simulacao=-1 AND instante=0.02) OR (id_simulacao=-2 AND instante=0.10))) <> 2
    THEN
        RAISE EXCEPTION 'Falha na conservação do histórico';
    END IF;
    RAISE NOTICE 'Histórico de duas simulações após COMMIT: OK';
END;
$$;
