BEGIN;
DO $$
DECLARE
    t tipo_objecto_movel;
    c cinematica;
    b cinematica;
    teste cinematica;
    f double precision;
    i integer;
    r cinematica;
    a t_aceleracao;
    pid integer;
    aid integer;
    eps double precision := 1e-10;
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    ac t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
BEGIN
    IF estado_comportamental(true,false,false,true) IS DISTINCT FROM 'perseguicao'::t_estado
       OR estado_comportamental(true,false,false,false) IS DISTINCT FROM 'vaguear'::t_estado
       OR estado_comportamental(false,true,false,true) IS DISTINCT FROM 'vaguear'::t_estado
       OR estado_comportamental(false,true,true,true) IS DISTINCT FROM 'fuga'::t_estado
       OR estado_comportamental(false,true,true,false) IS DISTINCT FROM 'vaguear'::t_estado
       OR estado_comportamental(false,false,true,true) IS DISTINCT FROM 'vaguear'::t_estado THEN
        RAISE EXCEPTION 'Falha na decisão comportamental';
    END IF;
    RAISE NOTICE 'Decisão comportamental: OK';

    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear)
    VALUES ('__comportamento',10,5,2,1,20,pi()/2,10,2,3) RETURNING * INTO t;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__perseguidor',figura,'#FF0000',t.id) RETURNING id INTO pid;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__alvo',figura,'#00FF00',t.id) RETURNING id INTO aid;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (pid,ST_MakePoint(10000,10000),0,v,ac) RETURNING * INTO c;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (aid,ST_MakePoint(10008,10000),0,v,ac) RETURNING * INTO b;

    a := aceleracao_vaguear(c,t,1,0.1);
    IF a IS DISTINCT FROM ROW(ROW(2,0)::t_vector,0)::t_aceleracao THEN
        RAISE EXCEPTION 'Falha no comando de vaguear';
    END IF;
    -- Regressão: erro de velocidade inferior à aceleração nominal
    -- não deve reduzir prematuramente a magnitude do comando.
    teste := c;
    teste.velocidade := ROW(ROW(0.3,0)::t_vector,0)::t_velocidade;
    a := aceleracao_vaguear(teste,t,0.5,0.1);
    IF a IS DISTINCT FROM ROW(ROW(2,0)::t_vector,0)::t_aceleracao THEN
        RAISE EXCEPTION 'Falha na aceleração nominal antes do cruzeiro: %',a;
    END IF;
    teste.velocidade := ROW(ROW(2.2,0)::t_vector,0)::t_velocidade;
    a := aceleracao_vaguear(teste,t,0.5,0.1);
    IF a IS NULL OR abs(((a).linear).x-1)>eps THEN
        RAISE EXCEPTION 'Falha no comando do último passo: %',a;
    END IF;
    teste := novo_cinematica_mobilidade(teste,t,a,0.5,0.1);
    IF teste IS NULL OR abs(((teste.velocidade).linear).x-2.25)>eps THEN
        RAISE EXCEPTION 'Falha ao atingir o cruzeiro no último passo';
    END IF;
    a := aceleracao_vaguear(teste,t,0.5,0.1);
    IF a IS NULL OR norma((a).linear)>eps THEN
        RAISE EXCEPTION 'Falha no comando após atingir o cruzeiro: %',a;
    END IF;
    -- Aceleração, travagem, estabilidade e ausência de ultrapassagem
    -- do cruzeiro, incluindo factores inferiores e superiores a 1.
    FOREACH f IN ARRAY ARRAY[0.5,1,2]::double precision[] LOOP
        teste := c;
        FOR i IN 1..100 LOOP
            a := aceleracao_vaguear(teste,t,f,0.1);
            teste := novo_cinematica_mobilidade(teste,t,a,f,0.1);
            IF norma((teste.velocidade).linear)>limite_velocidade_local(3,f)+eps THEN
                RAISE EXCEPTION 'Ultrapassagem do cruzeiro: %',f;
            END IF;
        END LOOP;
        IF abs(((teste.velocidade).linear).x-limite_velocidade_local(3,f))>eps
           OR norma((teste.aceleracao).linear)>eps THEN
            RAISE EXCEPTION 'Falha na estabilização do cruzeiro: factor %, velocidade %, aceleração %',f,(teste.velocidade).linear,(teste.aceleracao).linear;
        END IF;
        teste := c;
        teste.velocidade := ROW(ROW(8,0)::t_vector,0.5)::t_velocidade;
        FOR i IN 1..100 LOOP
            a := aceleracao_vaguear(teste,t,f,0.1);
            teste := novo_cinematica_mobilidade(teste,t,a,f,0.1);
        END LOOP;
        IF abs(norma((teste.velocidade).linear)-limite_velocidade_local(3,f))>eps
           OR abs((teste.velocidade).angular)>eps THEN
            RAISE EXCEPTION 'Falha na travagem linear ou angular: %',f;
        END IF;
    END LOOP;
    a := aceleracao_vaguear(c,t,0,0.1);
    IF a IS DISTINCT FROM ac THEN RAISE EXCEPTION 'Falha factor zero'; END IF;
    teste := c;
    teste.velocidade := ROW(ROW(0,3)::t_vector,0)::t_velocidade;
    a := aceleracao_vaguear(teste,t,1,0.1);
    IF ((a).linear).x<=0 OR ((a).linear).y>=0 THEN
        RAISE EXCEPTION 'Falha na correção vetorial';
    END IF;
    RAISE NOTICE 'Vaguear determinístico, cruzeiro e travagem: OK';
    a := aceleracao_dirigida(c,t,ROW(3,4)::t_vector,4,0.1);
    IF abs(((a).linear).x-2.4)>eps OR abs(((a).linear).y-3.2)>eps
       OR (a).angular IS DISTINCT FROM 1::double precision THEN
        RAISE EXCEPTION 'Falha na aceleração dirigida';
    END IF;
    a := aceleracao_dirigida(c,t,ROW(0,-1)::t_vector,4,0.1);
    IF (a).angular IS DISTINCT FROM -1::double precision THEN
        RAISE EXCEPTION 'Falha no sentido angular';
    END IF;
    a := aceleracao_dirigida(c,t,ROW(0,0)::t_vector,4,0.1);
    IF a IS DISTINCT FROM ac THEN RAISE EXCEPTION 'Falha na coincidência'; END IF;
    a := aceleracao_dirigida(c,t,ROW(1,0)::t_vector,0,0.1);
    IF a IS DISTINCT FROM ac THEN RAISE EXCEPTION 'Falha no boost zero'; END IF;
    RAISE NOTICE 'Comandos lineares, angulares e casos limite: OK';

    r := novo_cinematica_comportamento(c,0.1);
    IF r.estado IS DISTINCT FROM 'vaguear'::t_estado THEN RAISE EXCEPTION 'Falha sem associação'; END IF;
    INSERT INTO perseguir(id_perseguidor,id_alvo,boost_perseguicao,boost_fuga)
    VALUES (pid,aid,4,8);
    r := novo_cinematica_comportamento(c,0.1);
    IF r.estado IS DISTINCT FROM 'perseguicao'::t_estado
       OR abs(((r.aceleracao).linear).x-4)>eps
       OR abs(((r.velocidade).linear).x-0.4)>eps THEN
        RAISE EXCEPTION 'Falha na perseguição';
    END IF;
    r := novo_cinematica_comportamento(b,0.1);
    IF r.estado IS DISTINCT FROM 'vaguear'::t_estado THEN RAISE EXCEPTION 'Falha na presa passiva'; END IF;
    UPDATE objecto_movel SET presa_activa=true WHERE id=aid;
    r := novo_cinematica_comportamento(b,0.1);
    IF r.estado IS DISTINCT FROM 'fuga'::t_estado
       OR abs(((r.aceleracao).linear).x-5)>eps
       OR abs(((r.velocidade).linear).x-0.5)>eps THEN
        RAISE EXCEPTION 'Falha na fuga ou saturação';
    END IF;
    UPDATE cinematica SET estado=r.estado,velocidade=r.velocidade,aceleracao=r.aceleracao,
        orientacao=r.orientacao,g_posicao=r.g_posicao WHERE id_objecto=aid;
    RAISE NOTICE 'Perseguição, presa passiva, fuga e saturação: OK';

    UPDATE cinematica SET g_posicao=ST_MakePoint(10100,10000) WHERE id_objecto=aid RETURNING * INTO b;
    r := novo_cinematica_comportamento(c,0.1);
    IF r.estado IS DISTINCT FROM 'vaguear'::t_estado THEN RAISE EXCEPTION 'Falha na perda do alvo'; END IF;
    r := novo_cinematica_comportamento(b,0.1);
    IF r.estado IS DISTINCT FROM 'vaguear'::t_estado THEN RAISE EXCEPTION 'Falha na perda do perseguidor'; END IF;
    UPDATE cinematica SET g_posicao=ST_MakePoint(10008,10000) WHERE id_objecto=aid;
    r := novo_cinematica_comportamento(c,0.1);
    IF r.estado IS DISTINCT FROM 'perseguicao'::t_estado THEN RAISE EXCEPTION 'Falha na retoma'; END IF;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Perda de perceção e retoma: OK';
    RAISE NOTICE 'Comportamentos dos objetos móveis: OK';
END;
$$;
ROLLBACK;
