BEGIN;
DO $$
DECLARE
    t tipo_objecto_movel;
    c cinematica;
    r cinematica;
    vec t_vector;
    oid integer;
    eps double precision := 0.00001;
    i integer;
    j integer;
BEGIN
    IF limitar_vector(ROW(6,8)::t_vector,5::double precision) IS DISTINCT FROM ROW(3,4)::t_vector
       OR limitar_vector(ROW(-6,-8)::t_vector,5::double precision) IS DISTINCT FROM ROW(-3,-4)::t_vector
       OR limitar_vector(ROW(3,4)::t_vector,10::double precision) IS DISTINCT FROM ROW(3,4)::t_vector
       OR limitar_vector(ROW(3,4)::t_vector,0::double precision) IS DISTINCT FROM ROW(0,0)::t_vector
       OR limitar_vector(ROW(0,0)::t_vector,0::double precision) IS DISTINCT FROM ROW(0,0)::t_vector THEN
        RAISE EXCEPTION 'Falha na saturação linear';
    END IF;
    RAISE NOTICE 'Saturação linear: OK';

    vec := limitar_vector(ROW(3,4)::t_vector,1::double precision);
    IF sqrt(power((vec).x::double precision,2)+power((vec).y::double precision,2)) > 1
       OR abs((vec).x-0.6)>eps OR abs((vec).y-0.8)>eps THEN
        RAISE EXCEPTION 'Falha na correção de arredondamento';
    END IF;
    FOR i IN -20..20 LOOP
        FOR j IN -20..20 LOOP
            vec := limitar_vector(ROW(i,j)::t_vector,1::double precision);
            IF sqrt(power((vec).x::double precision,2)+power((vec).y::double precision,2)) > 1 THEN
                RAISE EXCEPTION 'Limite excedido para (%,%)',i,j;
            END IF;
        END LOOP;
    END LOOP;
    vec := limitar_vector(1e40::double precision,1e40::double precision,1::double precision);
    IF sqrt(power((vec).x::double precision,2)+power((vec).y::double precision,2)) > 1
       OR abs((vec).x-0.70710678)>eps OR abs((vec).y-0.70710678)>eps THEN
        RAISE EXCEPTION 'Falha na saturação de componentes grandes';
    END IF;
    RAISE NOTICE 'Precisão numérica (1681 vetores e casos adicionais): OK';

    IF limitar_escalar(-3,2::double precision) IS DISTINCT FROM -2::double precision
       OR limitar_escalar(3,2::double precision) IS DISTINCT FROM 2::double precision
       OR limitar_escalar(-1,2::double precision) IS DISTINCT FROM -1::double precision
       OR limitar_escalar(3,0::double precision) IS DISTINCT FROM 0::double precision THEN
        RAISE EXCEPTION 'Falha na saturação angular';
    END IF;
    RAISE NOTICE 'Saturação angular: OK';

    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__limites',5,2,2,1,10,1,2) RETURNING * INTO t;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__limites',ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0),'#FF0000',t.id)
    RETURNING id INTO oid;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (oid,ST_MakePoint(0,0),0,
        ROW(ROW(3,4)::t_vector,1)::t_velocidade,
        ROW(ROW(0,0)::t_vector,0)::t_aceleracao) RETURNING * INTO c;

    -- A aceleração pretendida ainda não foi persistida.
    c.aceleracao := ROW(ROW(6,8)::t_vector,4)::t_aceleracao;
    r := novo_cinematica_limitada(c,t,1);
    IF ST_X(r.g_posicao) IS DISTINCT FROM 3::double precision
       OR ST_Y(r.g_posicao) IS DISTINCT FROM 4::double precision
       OR r.orientacao IS DISTINCT FROM 1::double precision
       OR abs(((r.aceleracao).linear).x-1.2)>eps
       OR abs(((r.aceleracao).linear).y-1.6)>eps
       OR (r.aceleracao).angular IS DISTINCT FROM 1::double precision
       OR abs(((r.velocidade).linear).x-3)>eps
       OR abs(((r.velocidade).linear).y-4)>eps
       OR (r.velocidade).angular IS DISTINCT FROM 2::double precision
       OR r.estado IS DISTINCT FROM c.estado OR r.id_objecto IS DISTINCT FROM oid THEN
        RAISE EXCEPTION 'Falha na integração limitada';
    END IF;
    RAISE NOTICE 'Euler explícito com saturação: OK';

    UPDATE cinematica SET g_posicao=r.g_posicao,orientacao=r.orientacao,
        velocidade=r.velocidade,aceleracao=r.aceleracao WHERE id_objecto=oid;
    SET CONSTRAINTS ct_objecto_cinematica, ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Compatibilidade com triggers de integridade: OK';

    BEGIN
        PERFORM limitar_escalar(1,-1::double precision);
        RAISE EXCEPTION 'Limite negativo não rejeitado';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM limitar_vector('NaN'::double precision,1,1::double precision);
        RAISE EXCEPTION 'Componente NaN não rejeitada';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    RAISE NOTICE 'Entradas inválidas: OK';
    RAISE NOTICE 'Limitação cinemática: OK';
END;
$$;
ROLLBACK;
