-- Fase 3.7.1: geometrias derivadas e seleção da última execução.
BEGIN;
DO $$
DECLARE
    e geometry := ST_MakeEnvelope(0,0,100,70,0);
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    tt integer;
    tm integer;
    p integer;
    a integer;
    s1 integer;
    s2 integer;
    g geometry;
    v t_velocidade := ROW(ROW(3,4)::t_vector,0)::t_velocidade;
    ac t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
BEGIN
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__vistas',0) RETURNING id INTO tt;
    INSERT INTO terreno(g_terreno,id_tipo_terreno) VALUES (e,tt);
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__vistas',10,5,2,1,10,1,2) RETURNING id INTO tm;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__vistas_p',figura,'#FF0000',tm) RETURNING id INTO p;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__vistas_a',figura,'#00FF00',tm) RETURNING id INTO a;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao,activo)
    VALUES (p,ST_MakePoint(10,20),pi()/2,v,ac,true),
           (a,ST_MakePoint(30,40),0,v,ac,false);
    SELECT geo INTO STRICT g FROM v_objectos_moveis WHERE id=p;
    IF ST_SRID(g)<>0 OR ST_GeometryType(g)<>'ST_Polygon'
       OR ST_Distance(ST_Centroid(g),ST_MakePoint(10,20))>1e-9
       OR ST_Distance(ST_PointN(ST_ExteriorRing(g),1),ST_MakePoint(10,22))>1e-9
       OR (SELECT count(*) FROM v_objectos_moveis)<>1
       OR NOT EXISTS (SELECT 1 FROM v_objectos_moveis WHERE id=p AND cor='#FF0000' AND velocidade_linear=5)
       OR NOT EXISTS (SELECT 1 FROM v_terrenos WHERE tipo_terreno='__vistas' AND prioridade=0 AND ST_Equals(geo,e))
    THEN RAISE EXCEPTION 'Vista de objetos ou terrenos incorrecta'; END IF;
    RAISE NOTICE 'Figuras posicionadas, atributos e exclusão de inactivos: OK';

    INSERT INTO simulacao(g_espaco,passo_temporal,fim)
    VALUES (e,1,clock_timestamp()+interval '1 second') RETURNING id INTO s1;
    INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,
        g_posicao,orientacao,velocidade,aceleracao,estado,activo)
    VALUES (p,s1,0,0,ST_MakePoint(2,2),0,v,ac,'vaguear',true),
           (p,s1,1,1,ST_MakePoint(3,3),0,v,ac,'vaguear',true);
    INSERT INTO simulacao(g_espaco,passo_temporal) VALUES (e,1) RETURNING id INTO s2;
    INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,
        g_posicao,orientacao,velocidade,aceleracao,estado,activo)
    VALUES (p,s2,2,2,ST_MakePoint(10,20),0,v,ac,'vaguear',true),
           (p,s2,0,0,ST_MakePoint(8,20),0,v,ac,'vaguear',true),
           (p,s2,1,1,ST_MakePoint(9,20),0,v,ac,'vaguear',true),
           (a,s2,0,0,ST_MakePoint(30,40),0,v,ac,'vaguear',true),
           (a,s2,1,1,ST_MakePoint(31,40),0,v,ac,'vaguear',false);
    SELECT geo INTO STRICT g FROM v_trajectorias WHERE id=p;
    IF ST_SRID(g)<>0 OR ST_AsText(g)<>'LINESTRING(8 20,9 20,10 20)'
       OR (SELECT count(*) FROM v_trajectorias)<>2
       OR EXISTS (SELECT 1 FROM v_trajectorias WHERE id_simulacao<>s2)
       OR NOT EXISTS (SELECT 1 FROM v_espaco WHERE id=s2 AND ST_Equals(geo,e))
    THEN RAISE EXCEPTION 'Trajectória ou selecção da execução incorrecta'; END IF;
    PERFORM terminar_simulacao(s2);
    IF (SELECT count(*) FROM v_trajectorias)<>2
       OR NOT EXISTS (SELECT 1 FROM v_espaco WHERE id=s2 AND fim IS NOT NULL)
    THEN RAISE EXCEPTION 'Visualização após término incorrecta'; END IF;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Trajectórias ordenadas e última execução: OK';
    RAISE NOTICE 'Vistas espaciais: OK';
END;
$$;
ROLLBACK;
