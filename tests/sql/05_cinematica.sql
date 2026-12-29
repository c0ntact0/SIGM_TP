-- Testes das funções fundamentais; não modificam tabelas.
DO $$
DECLARE
    c cinematica;
    r cinematica;
    eps double precision := 0.00001;
    tempo double precision;
BEGIN
    c.id_objecto := 1;
    c.g_posicao := ST_MakePoint(5,6);
    c.orientacao := 0.5;
    c.velocidade := ROW(ROW(3,4)::t_vector,1)::t_velocidade;
    c.aceleracao := ROW(ROW(2,-2)::t_vector,-0.5)::t_aceleracao;
    c.estado := 'vaguear';

    r := novo_cinematica(c,0.5);
    IF ST_X(r.g_posicao) IS DISTINCT FROM 6.5::double precision
       OR ST_Y(r.g_posicao) IS DISTINCT FROM 8::double precision
       OR r.orientacao IS DISTINCT FROM 1::double precision
       OR r.velocidade IS DISTINCT FROM ROW(ROW(4,3)::t_vector,0.75)::t_velocidade
       OR r.aceleracao IS DISTINCT FROM c.aceleracao
       OR r.estado IS DISTINCT FROM c.estado
       OR r.id_objecto IS DISTINCT FROM c.id_objecto
       OR ST_SRID(r.g_posicao) IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'Falha no passo Euler explícito';
    END IF;
    RAISE NOTICE 'Euler explícito: OK';

    r := novo_cinematica(c,0.01);
    IF abs(ST_X(r.g_posicao)-5.03)>eps
       OR abs(ST_Y(r.g_posicao)-6.04)>eps
       OR abs(r.orientacao-0.51)>eps
       OR abs(((r.velocidade).linear).x-3.02)>eps
       OR abs(((r.velocidade).linear).y-3.98)>eps
       OR abs((r.velocidade).angular-0.995)>eps THEN
        RAISE EXCEPTION 'Falha no passo de 10 ms';
    END IF;
    RAISE NOTICE 'Passo temporal de 10 ms: OK';

    IF abs(normalizar_orientacao(-0.5)-(2*pi()-0.5))>eps
       OR abs(normalizar_orientacao(4*pi()+0.5)-0.5)>eps
       OR normalizar_orientacao(0) IS DISTINCT FROM 0::double precision
       OR normalizar_orientacao(2*pi()) >= 2*pi()
       OR normalizar_orientacao(-0.000000001) >= 2*pi() THEN
        RAISE EXCEPTION 'Falha na normalização angular';
    END IF;
    RAISE NOTICE 'Normalização angular: OK';

    c.velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    c.aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
    r := novo_cinematica(c,1);
    IF ST_AsEWKB(r.g_posicao) IS DISTINCT FROM ST_AsEWKB(c.g_posicao)
       OR r.orientacao IS DISTINCT FROM c.orientacao
       OR r.velocidade IS DISTINCT FROM c.velocidade THEN
        RAISE EXCEPTION 'Falha no estado estacionário';
    END IF;
    RAISE NOTICE 'Estado estacionário: OK';

    FOREACH tempo IN ARRAY ARRAY[0,-1,'Infinity'::double precision,'NaN'::double precision]
    LOOP
        BEGIN
            PERFORM novo_cinematica(c,tempo);
            RAISE EXCEPTION 'Passo inválido não rejeitado: %',tempo;
        EXCEPTION WHEN invalid_parameter_value THEN NULL;
        END;
    END LOOP;
    BEGIN
        PERFORM novo_posicao(ST_SetSRID(ST_MakePoint(5,6),4326),c.velocidade,1);
        RAISE EXCEPTION 'SRID inválido não rejeitado';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    RAISE NOTICE 'Entradas inválidas: OK';
    RAISE NOTICE 'Funções fundamentais da cinemática: OK';
END;
$$;
