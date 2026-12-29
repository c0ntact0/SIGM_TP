BEGIN;
DO $$
DECLARE
    e geometry := ST_MakeEnvelope(-10,-10,10,10,0);
    t integer;
    s integer;
    o integer;
    tm integer;
    v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    a t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
BEGIN
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__espaco',0) RETURNING id INTO t;
    BEGIN
        PERFORM validar_cobertura_espaco(e);
        RAISE EXCEPTION 'Ausência de terrenos aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO terreno(g_terreno,id_tipo_terreno) VALUES (ST_MakeEnvelope(-10,-10,0,10,0),t);
    BEGIN
        PERFORM validar_cobertura_espaco(e);
        RAISE EXCEPTION 'Lacuna aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO terreno(g_terreno,id_tipo_terreno) VALUES (ST_MakeEnvelope(0,-10,11,10,0),t);
    BEGIN
        PERFORM validar_cobertura_espaco(e);
        RAISE EXCEPTION 'Excesso aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    UPDATE terreno SET g_terreno=ST_MakeEnvelope(-10,-10,10,10,0) WHERE id_tipo_terreno=t;
    PERFORM validar_cobertura_espaco(e);
    RAISE NOTICE 'Cobertura integral, lacunas, excesso e sobreposição: OK';
    BEGIN
        INSERT INTO simulacao(passo_temporal,g_espaco) VALUES
          (0.1,ST_GeomFromText('POLYGON((0 0,1 0,0 1,0 0))',0));
        RAISE EXCEPTION 'Espaço triangular aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__espaco',10,5,2,1,10,1,2) RETURNING id INTO tm;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__espaco',ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0),'#FF0000',tm) RETURNING id INTO o;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (o,ST_MakePoint(0,0),0,v,a);
    INSERT INTO simulacao(passo_temporal,g_espaco) VALUES (0.1,e) RETURNING id INTO s;
    BEGIN
        INSERT INTO simulacao(passo_temporal,g_espaco) VALUES (0.1,e);
        RAISE EXCEPTION 'Segunda execução activa aceite';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    BEGIN
        UPDATE terreno SET g_terreno=e WHERE id_tipo_terreno=t;
        RAISE EXCEPTION 'Alteração de terreno durante execução aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE simulacao SET g_espaco=ST_MakeEnvelope(-20,-20,20,20,0) WHERE id=s;
        RAISE EXCEPTION 'Alteração do espaço aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    IF (SELECT activo FROM cinematica WHERE id_objecto=o) IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Estado activo por omissão incorrecto';
    END IF;
    UPDATE cinematica SET activo=false WHERE id_objecto=o;
    INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,g_posicao,orientacao,velocidade,aceleracao,estado,activo)
    SELECT id_objecto,s,1,0.1,g_posicao,orientacao,velocidade,aceleracao,estado,activo
    FROM cinematica WHERE id_objecto=o;
    IF (SELECT activo FROM cinematica_hist WHERE id_objecto=o AND id_simulacao=s) IS DISTINCT FROM false THEN
        RAISE EXCEPTION 'Estado inactivo não conservado';
    END IF;
    UPDATE simulacao SET fim=clock_timestamp() WHERE id=s;
    UPDATE terreno SET g_terreno=e WHERE id_tipo_terreno=t;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Espaço, execução única e eliminação lógica: OK';
END;
$$;
ROLLBACK;
