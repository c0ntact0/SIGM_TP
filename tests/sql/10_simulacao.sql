-- Fase 3.6.4.2: inicialização, passo zero e nova execução.
BEGIN;
DO $$
DECLARE
    e geometry := ST_MakeEnvelope(-50,-50,50,50,0);
    tt integer;
    bloqueado integer;
    tm integer;
    o1 integer;
    o2 integer;
    s1 integer;
    s2 integer;
    v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    a t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
    s integer;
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
    BEGIN
        PERFORM iniciar_simulacao(ST_MakeEnvelope(-60,-60,60,60,0));
        RAISE EXCEPTION 'Cobertura incompleta aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        PERFORM iniciar_simulacao(e,0);
        RAISE EXCEPTION 'Passo temporal zero aceite';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    s1 := iniciar_simulacao(e);
    BEGIN
        PERFORM iniciar_simulacao(e);
        RAISE EXCEPTION 'Segunda execução aberta aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    FOR i IN 1..2 LOOP
        IF i=1 THEN
            s := s1;
        ELSE
            UPDATE simulacao SET fim=clock_timestamp() WHERE id=s1;
            UPDATE cinematica SET activo=false,estado='fuga' WHERE id_objecto IN (o1,o2);
            s2 := iniciar_simulacao(e,0.2);
            s := s2;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM simulacao WHERE id=s AND fim IS NULL
            AND passo_temporal=CASE WHEN i=1 THEN 0.1 ELSE 0.2 END AND ST_Equals(g_espaco,e))
        THEN RAISE EXCEPTION 'Parâmetros da execução incorrectos'; END IF;
        IF EXISTS (SELECT 1 FROM cinematica c JOIN objecto_movel o ON o.id=c.id_objecto
            WHERE NOT c.activo OR c.estado<>'vaguear' OR c.velocidade IS DISTINCT FROM v
               OR c.aceleracao IS DISTINCT FROM a OR c.orientacao<0 OR c.orientacao>=2*pi()
               OR NOT ST_Covers(limites_objecto(e,raio_envolvente(o.g_figura)),c.g_posicao)
               OR factor_mobilidade_local(c.g_posicao,o.id_tipo_objecto)<=0)
        THEN RAISE EXCEPTION 'Estado inicial inválido'; END IF;
        IF EXISTS (SELECT 1 FROM cinematica p CROSS JOIN cinematica q
            JOIN objecto_movel oq ON oq.id=q.id_objecto
            JOIN objecto_movel op ON op.id=o1
            WHERE p.id_objecto=o1 AND q.id_objecto=o2
              AND ST_DWithin(p.g_posicao,q.g_posicao,raio_envolvente(op.g_figura)+raio_envolvente(oq.g_figura)))
        THEN RAISE EXCEPTION 'Círculos iniciais em contacto'; END IF;
        IF (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s)<>2
           OR (SELECT count(*) FROM cinematica_hist h JOIN cinematica c USING(id_objecto)
               WHERE h.id_simulacao=s AND h.num_passo=0 AND h.instante=0 AND h.activo
                 AND ST_Equals(h.g_posicao,c.g_posicao) AND h.orientacao=c.orientacao
                 AND h.velocidade IS NOT DISTINCT FROM c.velocidade
                 AND h.aceleracao IS NOT DISTINCT FROM c.aceleracao AND h.estado=c.estado)<>2
        THEN RAISE EXCEPTION 'Histórico inicial incorrecto'; END IF;
        RAISE NOTICE 'Inicialização %, contenção, mobilidade, separação e passo zero: OK',i;
    END LOOP;
    IF s1=s2 OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s1)<>2
       OR NOT EXISTS (SELECT 1 FROM perseguir WHERE id_perseguidor=o1 AND id_alvo=o2)
    THEN RAISE EXCEPTION 'Histórico anterior ou perseguição não conservados'; END IF;
    UPDATE simulacao SET fim=clock_timestamp() WHERE id=s2;
    -- Espaço totalmente imóvel: falha sem deixar uma execução aberta.
    INSERT INTO mobilidade_terreno VALUES (tt,tm,0);
    BEGIN
        PERFORM iniciar_simulacao(e);
        RAISE EXCEPTION 'Inicialização em espaço imóvel aceite';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    IF EXISTS (SELECT 1 FROM simulacao WHERE fim IS NULL)
       OR (SELECT count(*) FROM simulacao)<>2
       OR (SELECT count(*) FROM cinematica_hist)<>4
    THEN RAISE EXCEPTION 'Inicialização falhada deixou dados parciais'; END IF;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Reinicialização, conservação do histórico e falha atómica: OK';
    RAISE NOTICE 'Inicialização da simulação: OK';
END;
$$;
ROLLBACK;
