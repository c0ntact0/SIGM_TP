-- Validar os quatro ficheiros de cenário sem conservar os dados de teste.
BEGIN;
DELETE FROM terreno;
\ir ../../cenarios/01_planicie.sql
DO $$
BEGIN
    PERFORM validar_cobertura_espaco(ST_MakeEnvelope(0,0,100,70,0));
    IF (SELECT count(*) FROM terreno) <> 1 THEN
        RAISE EXCEPTION 'Número de terrenos incorreto: 01_planicie';
    END IF;
    RAISE NOTICE 'Cenário 01_planicie: OK';
END;
$$;

DELETE FROM terreno;
\ir ../../cenarios/02_floresta.sql
DO $$
BEGIN
    PERFORM validar_cobertura_espaco(ST_MakeEnvelope(0,0,100,70,0));
    IF (SELECT count(*) FROM terreno) <> 2 THEN
        RAISE EXCEPTION 'Número de terrenos incorreto: 02_floresta';
    END IF;
    RAISE NOTICE 'Cenário 02_floresta: OK';
END;
$$;

DELETE FROM terreno;
\ir ../../cenarios/03_rio.sql
DO $$
BEGIN
    PERFORM validar_cobertura_espaco(ST_MakeEnvelope(0,0,100,70,0));
    IF (SELECT count(*) FROM terreno) <> 2 THEN
        RAISE EXCEPTION 'Número de terrenos incorreto: 03_rio';
    END IF;
    RAISE NOTICE 'Cenário 03_rio: OK';
END;
$$;

DELETE FROM terreno;
\ir ../../cenarios/04_misto.sql
DO $$
BEGIN
    PERFORM validar_cobertura_espaco(ST_MakeEnvelope(0,0,100,70,0));
    IF (SELECT count(*) FROM terreno) <> 4 THEN
        RAISE EXCEPTION 'Número de terrenos incorreto: 04_misto';
    END IF;
    RAISE NOTICE 'Cenário 04_misto: OK';
END;
$$;
ROLLBACK;
