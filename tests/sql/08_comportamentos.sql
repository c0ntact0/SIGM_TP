BEGIN;
DO $$
DECLARE
    t tipo_objecto_movel;
    c cinematica;
    b cinematica;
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
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__comportamento',10,5,2,1,20,pi()/2,10) RETURNING * INTO t;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__perseguidor',figura,'#FF0000',t.id) RETURNING id INTO pid;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__alvo',figura,'#00FF00',t.id) RETURNING id INTO aid;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (pid,ST_MakePoint(10000,10000),0,v,ac) RETURNING * INTO c;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (aid,ST_MakePoint(10008,10000),0,v,ac) RETURNING * INTO b;

    a := aceleracao_vaguear(c,t,0.5,0.25);
    IF a IS DISTINCT FROM ROW(ROW(2.5,0)::t_vector,-0.5)::t_aceleracao THEN
        RAISE EXCEPTION 'Falha no comando de vaguear';
    END IF;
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
