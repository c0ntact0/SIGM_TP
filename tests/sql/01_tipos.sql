-- Validação das extensões e dos tipos definidos pelo utilizador.
SELECT postgis_full_version();

SELECT ROW(3.0, 4.0)::t_vector AS vector,
       ROW(ROW(3.0, 4.0)::t_vector, 0.5)::t_velocidade AS velocidade,
       ROW(ROW(1.0, 2.0)::t_vector, 0.1)::t_aceleracao AS aceleracao,
       enum_range(NULL::t_estado) AS estados;

DO $$
DECLARE
    v t_velocidade := ROW(ROW(3.0, 4.0)::t_vector, 0.5)::t_velocidade;
    a t_aceleracao := ROW(ROW(1.0, 2.0)::t_vector, 0.1)::t_aceleracao;
BEGIN
    IF ((v).linear).x IS DISTINCT FROM 3.0::double precision
       OR ((v).linear).y IS DISTINCT FROM 4.0::double precision
       OR (v).angular IS DISTINCT FROM 0.5::double precision
       OR ((a).linear).x IS DISTINCT FROM 1.0::double precision
       OR ((a).linear).y IS DISTINCT FROM 2.0::double precision
       OR (a).angular IS DISTINCT FROM 0.1::double precision
       OR enum_range(NULL::t_estado) IS DISTINCT FROM
          ARRAY['vaguear', 'perseguicao', 'fuga']::t_estado[]
    THEN
        RAISE EXCEPTION 'Falha na validação dos tipos';
    END IF;
    RAISE NOTICE 'Tipos definidos pelo utilizador: OK';
END;
$$;
