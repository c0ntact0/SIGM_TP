-- Validar os cinco ficheiros de cenário sem conservar os dados de teste.
BEGIN;
DELETE FROM terreno;
INSERT INTO tipo_terreno(nome,prioridade) VALUES ('Planicie',0),('Floresta',1),('Montanha',2),('Rio',3);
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
DELETE FROM terreno;
\ir ../../cenarios/05_objetivo4.sql
DO $$
BEGIN
    PERFORM validar_cobertura_espaco(ST_MakeEnvelope(0,0,100,70,0));
    IF (SELECT count(*) FROM terreno) <> 7
       OR (SELECT count(*) FROM (
           SELECT tt.nome FROM terreno t JOIN tipo_terreno tt ON tt.id=t.id_tipo_terreno
           WHERE lower(tt.nome) IN ('planicie','floresta','montanha')
           GROUP BY tt.nome HAVING count(*)=2
       ) grupos) <> 3
       OR (SELECT count(*) FROM terreno t JOIN tipo_terreno tt ON tt.id=t.id_tipo_terreno
           WHERE lower(tt.nome)='rio') <> 1
       OR NOT EXISTS (
           SELECT 1 FROM terreno a JOIN terreno b ON a.id<b.id
           WHERE a.id_tipo_terreno<>b.id_tipo_terreno
             AND ST_Area(ST_Intersection(a.g_terreno,b.g_terreno))>0
       ) THEN
        RAISE EXCEPTION 'Composição incorreta: 05_objetivo4';
    END IF;
    IF (SELECT count(*) FROM tipo_terreno WHERE lower(nome) IN ('planicie','floresta','montanha','rio')) <> 4
       OR (SELECT count(*) FROM tipo_terreno WHERE nome IN ('Planicie','Floresta','Montanha','Rio')) <> 4 THEN
        RAISE EXCEPTION 'Tipos de terreno não reutilizados';
    END IF;
    RAISE NOTICE 'Cenário 05_objetivo4: OK';
END;
$$;
ROLLBACK;
