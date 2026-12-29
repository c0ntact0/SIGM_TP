BEGIN;
DO $$
DECLARE
    a cinematica;
    b cinematica;
    t tipo_objecto_movel;
    r record;
    caso record;
    oid integer;
    bid integer;
    cid integer;
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    ac t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
BEGIN
    a.activo := true;
    b.activo := true;
    a.id_objecto := 1;
    a.g_posicao := ST_MakePoint(0,0);
    a.orientacao := 0;
    b.id_objecto := 2;
    t.distancia_visao := 10;
    t.angulo_visao := pi()/2;
    t.distancia_proximidade := 3;
    FOR caso IN SELECT * FROM (VALUES
        ('frente', 8,0,true,false),
        ('fora do alcance',11,0,false,false),
        ('atrás',-8,0,false,false),
        ('atrás próximo',-2,0,false,true),
        ('ambos',2,0,true,true),
        ('limite distância',10,0,true,false),
        ('limite angular',5,5,true,false),
        ('fora do ângulo',4,5,false,false),
        ('limite proximidade',-3,0,false,true),
        ('coincidente',0,0,true,true)
    ) AS q(nome,x,y,v,p) LOOP
        b.g_posicao := ST_MakePoint(caso.x,caso.y);
        SELECT * INTO STRICT r FROM avaliar_percepcao(a,b,t);
        IF r.visivel IS DISTINCT FROM caso.v OR r.proximo IS DISTINCT FROM caso.p
           OR r.percepcionado IS DISTINCT FROM (caso.v OR caso.p) THEN
            RAISE EXCEPTION 'Falha de perceção: %',caso.nome;
        END IF;
        IF caso.nome='coincidente' AND r.desvio IS NOT NULL THEN
            RAISE EXCEPTION 'Direção coincidente deve ser indefinida';
        END IF;
    END LOOP;
    RAISE NOTICE 'Visão, proximidade, fronteiras e coincidência: OK';

    a.orientacao := radians(350::double precision);
    b.g_posicao := ST_MakePoint(8*cos(radians(10::double precision)),8*sin(radians(10::double precision)));
    SELECT * INTO STRICT r FROM avaliar_percepcao(a,b,t);
    IF r.visivel IS DISTINCT FROM true OR abs(r.desvio-radians(20::double precision))>1e-12 THEN
        RAISE EXCEPTION 'Falha na passagem por 0/2pi';
    END IF;
    a.orientacao := 0;
    b.g_posicao := ST_MakePoint(-8,0);
    t.angulo_visao := 2*pi();
    SELECT * INTO STRICT r FROM avaliar_percepcao(a,b,t);
    IF r.visivel IS DISTINCT FROM true THEN RAISE EXCEPTION 'Falha visão 360'; END IF;
    t.angulo_visao := 0;
    b.g_posicao := ST_MakePoint(8,0);
    SELECT * INTO STRICT r FROM avaliar_percepcao(a,b,t);
    IF r.visivel IS DISTINCT FROM true THEN RAISE EXCEPTION 'Falha visão 0'; END IF;
    b.g_posicao := ST_MakePoint(8,1);
    SELECT * INTO STRICT r FROM avaliar_percepcao(a,b,t);
    IF r.visivel IS DISTINCT FROM false THEN RAISE EXCEPTION 'Falha fora da linha de visão'; END IF;
    SELECT * INTO STRICT r FROM avaliar_percepcao(a,a,t);
    IF r.percepcionado IS DISTINCT FROM false THEN RAISE EXCEPTION 'Autodeteção'; END IF;
    RAISE NOTICE 'Circularidade angular, aberturas extremas e exclusão do próprio: OK';

    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__percepcao',10,5,2,1,10,pi()/2,3) RETURNING * INTO t;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__observador',figura,'#FF0000',t.id) RETURNING id INTO oid;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__observado',figura,'#00FF00',t.id) RETURNING id INTO bid;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__proximo',figura,'#0000FF',t.id) RETURNING id INTO cid;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (oid,ST_MakePoint(10000,10000),0,v,ac),
           (bid,ST_MakePoint(10008,10000),0,v,ac),
           (cid,ST_MakePoint(9998,10000),0,v,ac);
    IF NOT EXISTS (SELECT 1 FROM objectos_percepcionados(oid) p WHERE p.id_objecto=bid AND p.visivel AND NOT p.proximo)
       OR NOT EXISTS (SELECT 1 FROM objectos_percepcionados(oid) p WHERE p.id_objecto=cid AND NOT p.visivel AND p.proximo)
       OR EXISTS (SELECT 1 FROM objectos_percepcionados(bid) p WHERE p.id_objecto=oid)
       OR EXISTS (SELECT 1 FROM objectos_percepcionados(oid) p WHERE p.id_objecto=oid) THEN
        RAISE EXCEPTION 'Falha na consulta de objetos ou assimetria';
    END IF;
    UPDATE cinematica SET activo=false WHERE id_objecto=bid;
    IF EXISTS (SELECT 1 FROM objectos_percepcionados(oid) p WHERE p.id_objecto=bid)
       OR EXISTS (SELECT 1 FROM objectos_percepcionados(bid)) THEN
        RAISE EXCEPTION 'Objeto inactivo participa na perceção';
    END IF;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Consulta espacial e assimetria da perceção: OK';
    RAISE NOTICE 'Mecanismos de perceção: OK';
END;
$$;
ROLLBACK;
