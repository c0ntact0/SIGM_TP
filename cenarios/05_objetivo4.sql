-- Cenário: demonstração do objetivo 4 (100 x 70 m, SRID 0).
-- Executado pelo CLI dentro de uma transação, após remover os terrenos anteriores.
INSERT INTO tipo_terreno(nome,prioridade) VALUES
    ('planicie',0),
    ('floresta',1),
    ('montanha',2),
    ('rio',3)
ON CONFLICT (lower(nome)) DO UPDATE SET prioridade=EXCLUDED.prioridade;

INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
SELECT 'Planície oeste',ST_MakeEnvelope(0,0,50,70,0),id
FROM tipo_terreno WHERE lower(nome)='planicie'
UNION ALL
SELECT 'Planície este',ST_MakeEnvelope(50,0,100,70,0),id
FROM tipo_terreno WHERE lower(nome)='planicie';

INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
SELECT 'Faixa florestal',ST_GeomFromText('POLYGON((0 70,35 70,43 51,25 33,0 38,0 70))',0),id
FROM tipo_terreno WHERE lower(nome)='floresta';

INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
SELECT 'Montanha',ST_GeomFromText('POLYGON((64 32,100 40,100 0,57 0,51 15,64 32))',0),id
FROM tipo_terreno WHERE lower(nome)='montanha';

INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
SELECT 'Rio sinuoso',ST_GeomFromText('POLYGON((46 70,54 70,62 52,50 33,58 16,51 0,43 0,50 16,42 33,54 52,46 70))',0),id
FROM tipo_terreno WHERE lower(nome)='rio';

INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
SELECT 'Floresta sul',ST_MakeEnvelope(10,8,35,25,0),id
FROM tipo_terreno WHERE lower(nome)='floresta';

INSERT INTO terreno(nome,g_terreno,id_tipo_terreno)
SELECT 'Montanha norte',ST_MakeEnvelope(70,48,92,65,0),id
FROM tipo_terreno WHERE lower(nome)='montanha';
