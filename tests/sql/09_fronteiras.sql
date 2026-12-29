-- Testes puros: sem alterações às relações.
DO $$
DECLARE
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    espaco geometry := ST_MakeEnvelope(-10,-5,10,5,0);
    limites geometry;
    raio double precision;
    a cinematica;
    b cinematica;
    r cinematica;
    caso record;
    eixo record;
    eps double precision := 1e-10;
BEGIN
    raio := raio_envolvente(figura);
    limites := limites_objecto(espaco,raio);
    IF raio IS DISTINCT FROM 2::double precision
       OR ST_Equals(limites,ST_MakeEnvelope(-8,-3,8,3,0)) IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Raio ou limites incorrectos';
    END IF;
    BEGIN
        PERFORM limites_objecto(espaco,5);
        RAISE EXCEPTION 'Objeto sem liberdade de movimento aceite';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM limites_objecto(ST_GeomFromText('POLYGON((0 0,10 0,0 10,0 0))',0),1);
        RAISE EXCEPTION 'Espaço triangular aceite';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    RAISE NOTICE 'Raio e limites individuais: OK';

    FOR caso IN SELECT * FROM (VALUES
        (5,7,7,1), (5,10,10,-1), (5,12,8,-1),
        (5,-2,2,-1), (5,22,2,1), (5,-12,8,1),
        (5,20,0,1), (5,-10,10,1),
        (5,30,10,-1), (5,-20,0,-1),
        (0,0,0,1), (10,10,10,1), (0,2,2,1),
        (10,8,8,1), (0,-2,2,-1), (10,12,8,-1)
    ) AS q(anterior,candidato,esperado,sinal) LOOP
        SELECT * INTO STRICT eixo FROM reflectir_eixo(caso.anterior,caso.candidato,0,10);
        IF eixo.posicao IS DISTINCT FROM caso.esperado::double precision
           OR eixo.sinal IS DISTINCT FROM caso.sinal THEN
            RAISE EXCEPTION 'Reflexão incorrecta: %, resultado %',caso,eixo;
        END IF;
    END LOOP;
    BEGIN
        PERFORM reflectir_eixo(-1,5,0,10);
        RAISE EXCEPTION 'Posição inicial exterior aceite';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    RAISE NOTICE 'Reflexão simples, múltipla, contacto exacto e repouso: OK';

    a.id_objecto := 1;
    a.activo := true;
    a.g_posicao := ST_MakePoint(7,2);
    a.orientacao := pi()/4;
    a.velocidade := ROW(ROW(3,4)::t_vector,0.5)::t_velocidade;
    a.aceleracao := ROW(ROW(1,2)::t_vector,0.25)::t_aceleracao;
    a.estado := 'perseguicao';
    b := a;
    b.g_posicao := ST_MakePoint(9,2.5);
    r := reflectir_cinematica(a,b,espaco,raio);
    IF ST_Equals(r.g_posicao,ST_MakePoint(7,2.5)) IS DISTINCT FROM true
       OR r.velocidade IS DISTINCT FROM ROW(ROW(-3,4)::t_vector,-0.5)::t_velocidade
       OR r.aceleracao IS DISTINCT FROM ROW(ROW(-1,2)::t_vector,-0.25)::t_aceleracao
       OR abs(r.orientacao-3*pi()/4)>eps
       OR r.estado IS DISTINCT FROM a.estado OR r.activo IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Reflexão vertical incorrecta: %',r;
    END IF;
    b.g_posicao := ST_MakePoint(7.5,4);
    r := reflectir_cinematica(a,b,espaco,raio);
    IF ST_Equals(r.g_posicao,ST_MakePoint(7.5,2)) IS DISTINCT FROM true
       OR r.velocidade IS DISTINCT FROM ROW(ROW(3,-4)::t_vector,-0.5)::t_velocidade
       OR r.aceleracao IS DISTINCT FROM ROW(ROW(1,-2)::t_vector,-0.25)::t_aceleracao
       OR abs(r.orientacao-7*pi()/4)>eps THEN
        RAISE EXCEPTION 'Reflexão horizontal incorrecta: %',r;
    END IF;
    b.g_posicao := ST_MakePoint(9,4);
    r := reflectir_cinematica(a,b,espaco,raio);
    IF ST_Equals(r.g_posicao,ST_MakePoint(7,2)) IS DISTINCT FROM true
       OR r.velocidade IS DISTINCT FROM ROW(ROW(-3,-4)::t_vector,0.5)::t_velocidade
       OR r.aceleracao IS DISTINCT FROM ROW(ROW(-1,-2)::t_vector,0.25)::t_aceleracao
       OR abs(r.orientacao-5*pi()/4)>eps
       OR ST_Covers(espaco,ST_Translate(ST_Rotate(figura,r.orientacao),
           ST_X(r.g_posicao),ST_Y(r.g_posicao))) IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Reflexão dupla ou contenção incorrecta: %',r;
    END IF;
    a.activo := false;
    r := reflectir_cinematica(a,b,espaco,raio);
    IF r IS DISTINCT FROM a THEN RAISE EXCEPTION 'Inactivo alterado'; END IF;
    RAISE NOTICE 'Reflexão cinemática e contenção da figura: OK';

    a.activo := true;
    a.g_posicao := ST_MakePoint(0,0);
    b := a;
    b.id_objecto := 2;
    b.g_posicao := ST_MakePoint(5,0);
    IF captura_detectada(a,b,2,3) IS DISTINCT FROM true
       OR captura_detectada(a,b,2,2.9) IS DISTINCT FROM false
       OR captura_detectada(a,b,2,3.1) IS DISTINCT FROM true
       OR captura_detectada(a,a,2,2) IS DISTINCT FROM false THEN
        RAISE EXCEPTION 'Deteção de captura incorrecta';
    END IF;
    b.activo := false;
    IF captura_detectada(a,b,2,3) IS DISTINCT FROM false THEN
        RAISE EXCEPTION 'Captura de inactivo';
    END IF;
    RAISE NOTICE 'Captura por contacto, sobreposição e exclusão de inactivos: OK';
    RAISE NOTICE 'Fronteiras e captura: OK';
END;
$$;
