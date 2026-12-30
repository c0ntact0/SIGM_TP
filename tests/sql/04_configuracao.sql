-- Fase 3.6.4.1: proteção por instrução, incluindo comandos sem linhas.
BEGIN;
DO $$
DECLARE
    tt integer;
    tm integer;
    tipo_presa integer;
    o1 integer;
    o2 integer;
    s integer;
    e geometry := ST_MakeEnvelope(-10,-10,10,10,0);
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    a t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
    rel text;
    comando text;
    msg text;
    erro text;
BEGIN
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__configuracao',0) RETURNING id INTO tt;
    INSERT INTO terreno(g_terreno,id_tipo_terreno) VALUES (e,tt);
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__configuracao',10,5,2,1,10,1,2) RETURNING id INTO tm;
    UPDATE tipo_objecto_movel SET perseguidor=true WHERE id=tm;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,perseguidor)
        SELECT nome || '_presa',velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,false
        FROM tipo_objecto_movel WHERE id=tm RETURNING id INTO tipo_presa;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__config_p',figura,'#FF0000',tm) RETURNING id INTO o1;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__config_a',figura,'#00FF00',tipo_presa) RETURNING id INTO o2;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (o1,ST_MakePoint(-4,0),0,v,a),(o2,ST_MakePoint(4,0),0,v,a);
    INSERT INTO mobilidade_terreno VALUES (tt,tm,1);
    INSERT INTO perseguir VALUES (o1,o2,1,1);
    INSERT INTO simulacao(passo_temporal,g_espaco) VALUES (0.1,e) RETURNING id INTO s;

    FOREACH rel IN ARRAY ARRAY['tipo_terreno','tipo_objecto_movel','objecto_movel','mobilidade_terreno','perseguir','terreno'] LOOP
        FOREACH comando IN ARRAY ARRAY[
            format('INSERT INTO %I SELECT * FROM %I WHERE false',rel,rel),
            format('UPDATE %I SET %I=%I WHERE false',rel,
                CASE WHEN rel='mobilidade_terreno' THEN 'factor_mobilidade' WHEN rel='perseguir' THEN 'boost_perseguicao' ELSE 'id' END,
                CASE WHEN rel='mobilidade_terreno' THEN 'factor_mobilidade' WHEN rel='perseguir' THEN 'boost_perseguicao' ELSE 'id' END),
            format('DELETE FROM %I WHERE false',rel)
        ] LOOP
            erro := NULL; msg := NULL;
            BEGIN
                EXECUTE comando;
            EXCEPTION WHEN OTHERS THEN
                GET STACKED DIAGNOSTICS erro=RETURNED_SQLSTATE,msg=MESSAGE_TEXT;
            END;
            IF erro IS DISTINCT FROM '23514' OR
               (rel='terreno' AND msg IS DISTINCT FROM 'Terrenos imutáveis durante uma simulação') OR
               (rel<>'terreno' AND msg NOT LIKE 'Configuração imutável durante uma simulação:%') THEN
                RAISE EXCEPTION 'Proteção incorrecta: %, %, %',comando,erro,msg;
            END IF;
        END LOOP;
        RAISE NOTICE 'INSERT, UPDATE e DELETE bloqueados em %: OK',rel;
    END LOOP;
    -- Relações sem FKs de entrada: TRUNCATE chega ao trigger.
    FOREACH rel IN ARRAY ARRAY['mobilidade_terreno','perseguir','terreno'] LOOP
        BEGIN
            EXECUTE format('TRUNCATE %I',rel);
            RAISE EXCEPTION 'TRUNCATE aceite: %',rel;
        EXCEPTION WHEN check_violation THEN NULL;
        END;
    END LOOP;
    RAISE NOTICE 'TRUNCATE bloqueado nas relações sem dependentes: OK';

    -- As relações dinâmicas continuam disponíveis ao motor.
    UPDATE cinematica SET orientacao=1 WHERE id_objecto=o1;
    INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,
        g_posicao,orientacao,velocidade,aceleracao,estado,activo)
    SELECT id_objecto,s,0,0,g_posicao,orientacao,velocidade,aceleracao,estado,activo
    FROM cinematica WHERE id_objecto IN (o1,o2);
    UPDATE simulacao SET fim=clock_timestamp() WHERE id=s;
    UPDATE tipo_terreno SET prioridade=1 WHERE id=tt;
    UPDATE tipo_objecto_movel SET nome='__config_alterada' WHERE id=tm;
    UPDATE objecto_movel SET cor='#0000FF' WHERE id=o1;
    UPDATE mobilidade_terreno SET factor_mobilidade=0.5 WHERE id_tipo_terreno=tt AND id_tipo_objecto=tm;
    UPDATE perseguir SET boost_perseguicao=2 WHERE id_perseguidor=o1;
    UPDATE terreno SET nome='__config_alterada' WHERE id_tipo_terreno=tt;
    IF (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s)<>2
       OR (SELECT orientacao FROM cinematica WHERE id_objecto=o1) IS DISTINCT FROM 1::double precision THEN
        RAISE EXCEPTION 'Operações dinâmicas incorrectas';
    END IF;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Operações dinâmicas e desbloqueio após término: OK';
    RAISE NOTICE 'Proteção da configuração: OK';
END;
$$;
ROLLBACK;
