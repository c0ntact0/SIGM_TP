-- Cenário: floresta (100 x 70 m, SRID 0).
-- Executado pelo CLI dentro de uma transação, após remover os terrenos anteriores.
INSERT INTO tipo_terreno(nome,prioridade) VALUES
    ('planicie',0),
    ('floresta',1)
ON CONFLICT (lower(nome)) DO UPDATE SET prioridade=EXCLUDED.prioridade;

INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
SELECT 'Planície de base',ST_MakeEnvelope(0,0,100,70,0),id
FROM tipo_terreno WHERE lower(nome)='planicie';

INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
SELECT 'Faixa florestal',ST_MakeEnvelope(40,0,60,70,0),id
FROM tipo_terreno WHERE lower(nome)='floresta';
