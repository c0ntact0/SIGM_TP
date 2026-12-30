-- Fase 3.6.4.4: término manual, automático e consulta histórica.
BEGIN;
DO $$
DECLARE
    e geometry := ST_MakeEnvelope(-10,-10,10,10,0);
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    tt integer;
    tm integer;
    tipo_presa integer;
    p integer;
    a integer;
    s1 integer;
    s2 integer;
    st record;
    zero_v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    zero_a t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
BEGIN
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__gestao',0) RETURNING id INTO tt;
    INSERT INTO terreno(g_terreno,id_tipo_terreno) VALUES (e,tt);
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__gestao',20,5,2,1,100,2*pi(),100) RETURNING id INTO tm;
    UPDATE tipo_objecto_movel SET perseguidor=true WHERE id=tm;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,perseguidor)
        SELECT nome || '_presa',velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,false
        FROM tipo_objecto_movel WHERE id=tm RETURNING id INTO tipo_presa;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__gestao_p',figura,'#FF0000',tm) RETURNING id INTO p;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__gestao_a',figura,'#00FF00',tipo_presa) RETURNING id INTO a;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (p,ST_MakePoint(-8,0),0,zero_v,zero_a),
           (a,ST_MakePoint(0,0),0,zero_v,zero_a);
    INSERT INTO perseguir VALUES (p,a,2,4);

    s1 := iniciar_simulacao(e,0.1);
    SELECT * INTO STRICT st FROM estado_simulacao(s1);
    IF NOT st.aberta OR st.num_passo IS DISTINCT FROM 0::bigint
       OR st.instante IS DISTINCT FROM 0::double precision
       OR st.total_objectos<>2 OR st.objectos_activos<>2 OR st.objectos_capturados<>0
    THEN RAISE EXCEPTION 'Estado inicial incorrecto'; END IF;
    IF terminar_simulacao(s1) IS DISTINCT FROM true
    THEN RAISE EXCEPTION 'Término manual falhou'; END IF;
    SELECT * INTO STRICT st FROM estado_simulacao(s1);
    IF st.aberta OR st.fim IS NULL OR st.fim<st.inicio OR st.num_passo<>0
       OR st.objectos_activos<>2 OR st.objectos_capturados<>0
       OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s1)<>2
    THEN RAISE EXCEPTION 'Término manual alterou o histórico ou estado'; END IF;
    IF terminar_simulacao(s1) IS DISTINCT FROM false
    THEN RAISE EXCEPTION 'Execução encerrada novamente'; END IF;
    RAISE NOTICE 'Consulta inicial e término manual: OK';

    -- Segundo cenário com passo zero determinístico: captura aos 0.25 s.
    UPDATE cinematica SET g_posicao=ST_MakePoint(-8,0),orientacao=0,
        velocidade=ROW(ROW(16,0)::t_vector,0)::t_velocidade WHERE id_objecto=p;
    UPDATE cinematica SET g_posicao=ST_MakePoint(0,0),orientacao=0,
        velocidade=zero_v WHERE id_objecto=a;
    INSERT INTO simulacao(g_espaco,passo_temporal) VALUES (e,0.5) RETURNING id INTO s2;
    INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,
        g_posicao,orientacao,velocidade,aceleracao,estado,activo)
    SELECT id_objecto,s2,0,0,g_posicao,orientacao,velocidade,aceleracao,estado,activo
    FROM cinematica;
    IF avancar_simulacao(s2) IS DISTINCT FROM 1::bigint
    THEN RAISE EXCEPTION 'Passo de captura incorrecto'; END IF;
    SELECT * INTO STRICT st FROM estado_simulacao(s2);
    IF st.aberta OR st.fim IS NULL OR st.num_passo IS DISTINCT FROM 1::bigint
       OR st.instante IS DISTINCT FROM 0.5::double precision
       OR st.total_objectos<>2 OR st.objectos_activos<>0 OR st.objectos_capturados<>2
       OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s2)<>4
       OR EXISTS (SELECT 1 FROM cinematica WHERE activo)
    THEN RAISE EXCEPTION 'Término automático incorrecto'; END IF;
    BEGIN
        PERFORM avancar_simulacao(s2);
        RAISE EXCEPTION 'Avanço após término aceite';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;
    RAISE NOTICE 'Término automático e último passo histórico: OK';
    SELECT * INTO STRICT st FROM estado_simulacao(s1);
    IF st.aberta OR st.objectos_activos<>2 OR st.objectos_capturados<>0
       OR st.num_passo<>0
    THEN RAISE EXCEPTION 'Consulta histórica depende da cinemática actual'; END IF;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Consulta de execução anterior: OK';
    RAISE NOTICE 'Gestão temporal e término: OK';
END;
$$;
ROLLBACK;
