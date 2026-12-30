-- Seleção de participantes, preservação histórica e compatibilidade.
BEGIN;
DO $$
DECLARE
    e geometry := ST_MakeEnvelope(-50,-50,50,50,0);
    tt integer;
    bloqueado integer;
    tm integer;
    o1 integer;
    o2 integer;
    o3 integer;
    s1 integer;
    s2 integer;
    s3 integer;
    v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    a t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
    seleccao integer[];
BEGIN
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__inicio_base',0) RETURNING id INTO tt;
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__inicio_bloqueado',1) RETURNING id INTO bloqueado;
    INSERT INTO terreno(g_terreno,id_tipo_terreno) VALUES
        (e,tt),(ST_MakeEnvelope(-50,-50,0,50,0),bloqueado);
    BEGIN
        PERFORM iniciar_simulacao(e);
        RAISE EXCEPTION 'Inicialização sem objetos aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__inicio',10,5,2,1,10,1,2) RETURNING id INTO tm;
    INSERT INTO mobilidade_terreno VALUES (bloqueado,tm,0);
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__inicio_p',ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0),'#FF0000',tm)
    RETURNING id INTO o1;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__inicio_a',ST_GeomFromText('POLYGON((4 0,-2 2,-2 -2,4 0))',0),'#00FF00',tm)
    RETURNING id INTO o2;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao,estado,activo)
    VALUES (o1,ST_MakePoint(0,0),1,ROW(ROW(1,2)::t_vector,1)::t_velocidade,a,'perseguicao',false),
           (o2,ST_MakePoint(0,0),1,v,ROW(ROW(1,2)::t_vector,1)::t_aceleracao,'fuga',false);
    INSERT INTO perseguir VALUES (o1,o2,1,1);

    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__inicio_livre',ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0),'#0000FF',tm)
    RETURNING id INTO o3;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (o3,ST_MakePoint(0,0),0,v,a);

    FOREACH seleccao SLICE 1 IN ARRAY ARRAY[ARRAY[o1,o3],ARRAY[o2,o3],ARRAY[o3,NULL::integer]] LOOP
        BEGIN
            PERFORM iniciar_simulacao(e,0.1,seleccao);
            RAISE EXCEPTION 'Seleção inválida aceite';
        EXCEPTION WHEN check_violation THEN NULL;
        END;
    END LOOP;
    BEGIN
        PERFORM iniciar_simulacao(e,0.1,ARRAY[]::integer[]);
        RAISE EXCEPTION 'Seleção vazia aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        PERFORM iniciar_simulacao(e,0.1,ARRAY[-999999]);
        RAISE EXCEPTION 'ID inexistente aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    s1 := iniciar_simulacao(e,0.1,ARRAY[o3]);
    IF (SELECT array_agg(id_objecto ORDER BY id_objecto) FROM cinematica WHERE activo)
          IS DISTINCT FROM ARRAY[o3]
       OR (SELECT array_agg(id_objecto ORDER BY id_objecto) FROM cinematica_hist WHERE id_simulacao=s1)
          IS DISTINCT FROM ARRAY[o3]
       OR (SELECT array_agg(id ORDER BY id) FROM v_objectos_moveis) IS DISTINCT FROM ARRAY[o3]
       OR NOT EXISTS (SELECT 1 FROM estado_simulacao(s1) WHERE total_objectos=1 AND objectos_capturados=0)
    THEN RAISE EXCEPTION 'Seleção do objeto livre incorreta'; END IF;
    PERFORM avancar_simulacao(s1);
    IF (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s1)<>2
       OR EXISTS (SELECT 1 FROM cinematica_hist WHERE id_simulacao=s1 AND id_objecto<>o3)
    THEN RAISE EXCEPTION 'Evolução de objetos excluídos'; END IF;
    PERFORM terminar_simulacao(s1);

    s2 := iniciar_simulacao(e,0.1,ARRAY[o1,o2]);
    IF (SELECT array_agg(id_objecto ORDER BY id_objecto) FROM cinematica WHERE activo)
          IS DISTINCT FROM ARRAY[o1,o2]
       OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s2)<>2
       OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s1)<>2
       OR NOT EXISTS (SELECT 1 FROM perseguir WHERE id_perseguidor=o1 AND id_alvo=o2)
    THEN RAISE EXCEPTION 'Seleção do par ou conservação do histórico incorreta'; END IF;
    PERFORM terminar_simulacao(s2);

    s3 := iniciar_simulacao(e);
    IF (SELECT count(*) FROM cinematica WHERE activo)<>3
       OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s3)<>3
    THEN RAISE EXCEPTION 'Inicialização compatível incorreta'; END IF;
    PERFORM terminar_simulacao(s3);
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Seleção de participantes: OK';
END;
$$;
ROLLBACK;
