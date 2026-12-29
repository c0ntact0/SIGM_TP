BEGIN;
DO $$
DECLARE
    base integer;
    floresta integer;
    rio integer;
    empate integer;
    t tipo_objecto_movel;
    c cinematica;
    r cinematica;
    a t_aceleracao := ROW(ROW(4,0)::t_vector,0.5)::t_aceleracao;
    oid integer;
    id_floresta integer;
    eps double precision := 1e-10;
BEGIN
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__mob_base',1) RETURNING id INTO base;
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__mob_floresta',2) RETURNING id INTO floresta;
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__mob_rio',3) RETURNING id INTO rio;
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__mob_empate',2) RETURNING id INTO empate;
    INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
    VALUES ('base',ST_MakeEnvelope(0,0,100,100,0),base);
    INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
    VALUES ('floresta',ST_MakeEnvelope(10,10,40,40,0),floresta) RETURNING id INTO id_floresta;
    INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
    VALUES ('empate',ST_MakeEnvelope(20,20,30,30,0),empate),
           ('rio',ST_MakeEnvelope(25,0,35,100,0),rio);

    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__mob_tipo',10,5,2,1,15,1,4) RETURNING * INTO t;
    INSERT INTO mobilidade_terreno VALUES (floresta,t.id,0.5),(rio,t.id,0),(empate,t.id,2);

    IF terreno_na_posicao(ST_MakePoint(10,10)) IS DISTINCT FROM id_floresta
       OR terreno_na_posicao(ST_MakePoint(22,22)) IS DISTINCT FROM id_floresta
       OR factor_mobilidade_local(ST_MakePoint(30,22),t.id) IS DISTINCT FROM 0::double precision
       OR factor_mobilidade_local(ST_MakePoint(15,15),t.id) IS DISTINCT FROM 0.5::double precision
       OR factor_mobilidade_local(ST_MakePoint(5,5),t.id) IS DISTINCT FROM 1::double precision
       OR terreno_na_posicao(ST_MakePoint(-10,-10)) IS NOT NULL
       OR factor_mobilidade_local(ST_MakePoint(-10,-10),t.id) IS DISTINCT FROM 1::double precision THEN
        RAISE EXCEPTION 'Falha na seleção espacial ou no factor local';
    END IF;
    RAISE NOTICE 'Terrenos, fronteiras, prioridades, empate e factor neutro: OK';

    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__mob_objecto',ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0),'#FF0000',t.id)
    RETURNING id INTO oid;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (oid,ST_MakePoint(15,15),0,ROW(ROW(9,0)::t_vector,1)::t_velocidade,
        ROW(ROW(0,0)::t_vector,0)::t_aceleracao) RETURNING * INTO c;

    r := novo_cinematica_mobilidade(c,a,0.1);
    IF abs(ST_X(r.g_posicao)-15.75)>eps
       OR abs(((r.velocidade).linear).x-7.5)>eps
       OR abs(((r.aceleracao).linear).x-2)>eps
       OR abs((r.velocidade).angular-1.05)>eps THEN
        RAISE EXCEPTION 'Falha na mobilidade reduzida';
    END IF;
    -- Reutilizar o comando original, não a aceleração efetiva anterior.
    r := novo_cinematica_mobilidade(r,a,0.1);
    IF abs(((r.aceleracao).linear).x-2)>eps THEN
        RAISE EXCEPTION 'Factor aplicado cumulativamente';
    END IF;
    RAISE NOTICE 'Mobilidade reduzida sem multiplicação cumulativa: OK';

    r := novo_cinematica_mobilidade(c,t,a,2,0.1);
    IF abs(((r.aceleracao).linear).x-5)>eps
       OR abs(((r.velocidade).linear).x-9.5)>eps
       OR limite_velocidade_local(10,2) IS DISTINCT FROM 10::double precision THEN
        RAISE EXCEPTION 'Falha na mobilidade favorecida';
    END IF;
    RAISE NOTICE 'Mobilidade favorecida e limites absolutos: OK';

    c.g_posicao := ST_MakePoint(30,22);
    r := novo_cinematica_mobilidade(c,a,0.1);
    IF ST_AsEWKB(r.g_posicao) IS DISTINCT FROM ST_AsEWKB(c.g_posicao)
       OR (r.velocidade).linear IS DISTINCT FROM ROW(0,0)::t_vector
       OR (r.aceleracao).linear IS DISTINCT FROM ROW(0,0)::t_vector
       OR abs(r.orientacao-0.1)>eps
       OR abs((r.velocidade).angular-1.05)>eps THEN
        RAISE EXCEPTION 'Falha na imobilização linear';
    END IF;
    RAISE NOTICE 'Imobilização linear sem bloquear rotação: OK';

    UPDATE cinematica SET g_posicao=r.g_posicao,orientacao=r.orientacao,
        velocidade=r.velocidade,aceleracao=r.aceleracao WHERE id_objecto=oid;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Compatibilidade com triggers: OK';
    RAISE NOTICE 'Mobilidade dos terrenos: OK';
END;
$$;
ROLLBACK;
