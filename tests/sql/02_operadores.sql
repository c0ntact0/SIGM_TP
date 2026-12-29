-- Testes dos operadores e funções vetoriais.
DO $$
DECLARE
    a t_vector := ROW(3, 4)::t_vector;
    b t_vector := ROW(1, 2)::t_vector;
    z t_vector := ROW(0, 0)::t_vector;
    r t_vector;
    eps double precision := 0.00001;
BEGIN
    IF (a + b) IS DISTINCT FROM ROW(4, 6)::t_vector
       OR (a - b) IS DISTINCT FROM ROW(2, 2)::t_vector
       OR (a * 2::double precision) IS DISTINCT FROM ROW(6, 8)::t_vector
       OR (2::double precision * a) IS DISTINCT FROM ROW(6, 8)::t_vector
       OR (a / 2::double precision) IS DISTINCT FROM ROW(1.5, 2)::t_vector THEN
        RAISE EXCEPTION 'Falha nos operadores vetoriais';
    END IF;
    RAISE NOTICE 'Operadores vetoriais: OK';

    IF norma(a) IS DISTINCT FROM 5::double precision
       OR norma(z) IS DISTINCT FROM 0::double precision
       OR produto_escalar(a,b) IS DISTINCT FROM 11::double precision THEN
        RAISE EXCEPTION 'Falha na norma ou produto escalar';
    END IF;
    r := normalizar(a);
    IF r IS NULL OR abs((r).x - 0.6) > eps
       OR abs((r).y - 0.8) > eps
       OR abs(norma(r) - 1) > eps
       OR normalizar(z) IS DISTINCT FROM NULL::t_vector THEN
        RAISE EXCEPTION 'Falha na normalização';
    END IF;
    RAISE NOTICE 'Norma, normalização e produto escalar: OK';

    r := limitar_vector(a, 2::double precision);
    IF r IS NULL OR abs((r).x - 1.2) > eps
       OR abs((r).y - 1.6) > eps
       OR abs(norma(r) - 2) > eps
       OR limitar_vector(a, 5::double precision) IS DISTINCT FROM a
       OR limitar_vector(a, 10::double precision) IS DISTINCT FROM a
       OR limitar_vector(a, 0::double precision) IS DISTINCT FROM z
       OR limitar_vector(z, 0::double precision) IS DISTINCT FROM z THEN
        RAISE EXCEPTION 'Falha na limitação da magnitude';
    END IF;
    RAISE NOTICE 'Limitação vetorial: OK';

    IF vector_entre_pontos(ST_MakePoint(1,2), ST_MakePoint(4,6))
           IS DISTINCT FROM a
       OR vector_entre_pontos(ST_MakePoint(1,2), ST_MakePoint(1,2))
           IS DISTINCT FROM z THEN
        RAISE EXCEPTION 'Falha no vetor entre pontos';
    END IF;
    RAISE NOTICE 'Vetor entre pontos: OK';

    BEGIN
        PERFORM a / 0::double precision;
        RAISE EXCEPTION 'Divisão por zero não rejeitada';
    EXCEPTION WHEN division_by_zero THEN NULL;
    END;
    BEGIN
        PERFORM limitar_vector(a, -1::double precision);
        RAISE EXCEPTION 'Limite negativo não rejeitado';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM vector_entre_pontos(ST_SetSRID(ST_MakePoint(1,2),4326),
                                    ST_MakePoint(4,6));
        RAISE EXCEPTION 'SRID inválido não rejeitado';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    RAISE NOTICE 'Casos inválidos: OK';
    RAISE NOTICE 'Funções e operadores vetoriais: OK';
END;
$$;
