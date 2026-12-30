-- Testes de integridade inter-relacional. Executar com ON_ERROR_STOP.
BEGIN;
DO $$
DECLARE
    t1 integer;
    tipo_presa integer;
    t2 integer;
    o1 integer;
    o2 integer;
    o3 integer;
    o4 integer;
    s integer;
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    v t_velocidade := ROW(ROW(3,4)::t_vector,-2)::t_velocidade;
    a t_aceleracao := ROW(ROW(0,5)::t_vector,-1)::t_aceleracao;
    teste record;
    erro text;
BEGIN
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__integridade_1',5,5,2,1,10,1,2) RETURNING id INTO t1;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__integridade_2',4,4,1,0,10,1,2) RETURNING id INTO t2;
    UPDATE tipo_objecto_movel SET perseguidor=true WHERE id=t1;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,perseguidor)
        SELECT nome || '_presa',velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,false
        FROM tipo_objecto_movel WHERE id=t1 RETURNING id INTO tipo_presa;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
        VALUES ('__o1',figura,'#FF0000',t1) RETURNING id INTO o1;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
        VALUES ('__o2',figura,'#00FF00',tipo_presa) RETURNING id INTO o2;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
        VALUES ('__o3',figura,'#0000FF',t1) RETURNING id INTO o3;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
        VALUES ('__o4',figura,'#FFFF00',tipo_presa) RETURNING id INTO o4;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
        SELECT id,ST_MakePoint(0,0),0,v,a FROM objecto_movel WHERE id IN (o1,o2,o3,o4);
    SET CONSTRAINTS ct_objecto_cinematica, ct_cinematica_objecto IMMEDIATE;
    SET CONSTRAINTS ct_objecto_cinematica, ct_cinematica_objecto DEFERRED;
    RAISE NOTICE 'Cinemática obrigatória e valores no limite: OK';

    INSERT INTO perseguir VALUES (o1,o2,1,1),(o3,o4,1,1);
    FOR teste IN SELECT * FROM (VALUES
        ('velocidade linear', format('UPDATE cinematica SET velocidade=ROW(ROW(4,4)::t_vector,0)::t_velocidade WHERE id_objecto=%s',o1)),
        ('aceleração linear', format('UPDATE cinematica SET aceleracao=ROW(ROW(4,4)::t_vector,0)::t_aceleracao WHERE id_objecto=%s',o1)),
        ('velocidade angular negativa', format('UPDATE cinematica SET velocidade=ROW(ROW(0,0)::t_vector,-3)::t_velocidade WHERE id_objecto=%s',o1)),
        ('aceleração angular positiva', format('UPDATE cinematica SET aceleracao=ROW(ROW(0,0)::t_vector,2)::t_aceleracao WHERE id_objecto=%s',o1)),
        ('redução limite velocidade', format('UPDATE tipo_objecto_movel SET velocidade_max=4 WHERE id=%s',t1)),
        ('redução limite aceleração', format('UPDATE tipo_objecto_movel SET aceleracao_max=4 WHERE id=%s',t1)),
        ('redução limite angular velocidade', format('UPDATE tipo_objecto_movel SET velocidade_angular_max=1 WHERE id=%s',t1)),
        ('redução limite angular aceleração', format('UPDATE tipo_objecto_movel SET aceleracao_angular_max=0 WHERE id=%s',t1)),
        ('reclassificação incompatível', format('UPDATE objecto_movel SET id_tipo_objecto=%s WHERE id=%s',t2,o1)),
        ('alvo torna-se perseguidor', format('INSERT INTO perseguir VALUES (%s,%s,1,1)',o2,o3)),
        ('perseguidor torna-se alvo', format('INSERT INTO perseguir VALUES (%s,%s,1,1)',o4,o1)),
        ('papéis incompatíveis por atualização', format('UPDATE perseguir SET id_alvo=%s WHERE id_perseguidor=%s',o3,o1))
    ) AS casos(nome,comando)
    LOOP
        erro := NULL;
        BEGIN
            EXECUTE teste.comando;
        EXCEPTION WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS erro = RETURNED_SQLSTATE;
        END;
        IF erro IS DISTINCT FROM '23514' THEN
            RAISE EXCEPTION 'Teste %: esperado 23514, obtido %',teste.nome,erro;
        END IF;
        RAISE NOTICE '%: OK',teste.nome;
    END LOOP;

    BEGIN
        UPDATE perseguir SET id_perseguidor=o2,id_alvo=o1 WHERE id_perseguidor=o1;
        RAISE EXCEPTION 'Inversão indevida aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE tipo_objecto_movel SET perseguidor=false WHERE id=t1;
        RAISE EXCEPTION 'Alteração de papel indevida aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE objecto_movel SET id_tipo_objecto=tipo_presa WHERE id=o1;
        RAISE EXCEPTION 'Reclassificação indevida aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    RAISE NOTICE 'Classificação dos papéis: OK';

    erro := NULL;
    BEGIN
        INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
            VALUES ('__sem_cinematica',figura,'#FFFFFF',t1);
        SET CONSTRAINTS ct_objecto_cinematica, ct_cinematica_objecto IMMEDIATE;
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS erro = RETURNED_SQLSTATE;
    END;
    IF erro IS DISTINCT FROM '23514' THEN
        RAISE EXCEPTION 'Objeto sem cinemática: esperado 23514, obtido %',erro;
    END IF;
    RAISE NOTICE 'Objeto sem cinemática: OK';

    erro := NULL;
    BEGIN
        DELETE FROM cinematica WHERE id_objecto=o3;
        SET CONSTRAINTS ct_objecto_cinematica, ct_cinematica_objecto IMMEDIATE;
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS erro = RETURNED_SQLSTATE;
    END;
    IF erro IS DISTINCT FROM '23514' THEN
        RAISE EXCEPTION 'Eliminação da cinemática: esperado 23514, obtido %',erro;
    END IF;
    RAISE NOTICE 'Eliminação da cinemática obrigatória: OK';

    INSERT INTO simulacao(passo_temporal,g_espaco) VALUES (0.01,ST_MakeEnvelope(-10,-10,10,10,0)) RETURNING id INTO s;
    BEGIN
        UPDATE objecto_movel SET g_figura=ST_Scale(g_figura,2,2) WHERE id=o1;
        RAISE EXCEPTION 'Alteração de figura durante execução aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    RAISE NOTICE 'Figura alterada durante execução: OK';

    -- A figura pode ser editada fora de uma execução, se não houver outra aberta.
    UPDATE simulacao SET fim=clock_timestamp() WHERE id=s;
    IF NOT EXISTS (SELECT 1 FROM simulacao WHERE fim IS NULL) THEN
        UPDATE objecto_movel SET g_figura=ST_Scale(g_figura,2,2) WHERE id=o1;
        RAISE NOTICE 'Edição da figura fora de execução: OK';
    ELSE
        RAISE NOTICE 'Edição fora de execução: teste omitido (outra execução aberta)';
    END IF;
    SET CONSTRAINTS ct_objecto_cinematica, ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Integridade inter-relacional: OK';
END;
$$;
ROLLBACK;
