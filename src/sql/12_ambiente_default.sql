-- Dados de demonstração para uma base de dados acabada de criar.
-- Executar na mesma transação que a instalação do modelo.
\ir ../../cenarios/05_objetivo4.sql

INSERT INTO tipo_objecto_movel (
    nome, velocidade_max, aceleracao_max, velocidade_angular_max,
    aceleracao_angular_max, distancia_visao, angulo_visao,
    distancia_proximidade, aceleracao_vaguear, velocidade_vaguear
) VALUES
    ('Perseguidor',12,6,2,2,150,pi()/1.5,20,3,4),
    ('Presa',8,4,2,2,150,pi()/1.5,20,2,3);

INSERT INTO objecto_movel (nome,g_figura,cor,presa_activa,id_tipo_objecto)
SELECT v.nome, ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0),
       v.cor,v.presa_activa,t.id
FROM (VALUES
    ('Gato','#FF0000',false,'Perseguidor'),
    ('Rato','#008000',false,'Presa'),
    ('Raposa','#FF8000',false,'Perseguidor'),
    ('Coelho','#FFFF00',true,'Presa'),
    ('Livre','#0000FF',false,'Presa')
) AS v(nome,cor,presa_activa,tipo)
JOIN tipo_objecto_movel t ON t.nome=v.tipo;

-- Posições de configuração, sem execução aberta. O motor inicializa
-- aleatoriamente os participantes quando a primeira simulação começar.
INSERT INTO cinematica (id_objecto,g_posicao,orientacao,velocidade,aceleracao,estado,activo)
SELECT o.id,ST_MakePoint(v.x,v.y),0,
       ROW(ROW(0,0)::t_vector,0)::t_velocidade,
       ROW(ROW(0,0)::t_vector,0)::t_aceleracao,'vaguear',false
FROM objecto_movel o
JOIN (VALUES ('Gato',10,30),('Rato',25,30),('Raposa',70,40),
             ('Coelho',85,40),('Livre',40,10)) AS v(nome,x,y)
ON o.nome=v.nome;

INSERT INTO mobilidade_terreno (id_tipo_terreno,id_tipo_objecto,factor_mobilidade)
SELECT tt.id,tm.id,CASE WHEN tm.nome='Perseguidor' THEN v.perseguidor ELSE v.presa END
FROM (VALUES ('planicie',1.0,1.0),('floresta',0.5,0.8),
             ('montanha',0.3,0.5),('rio',0.2,0.4)) AS v(terreno,perseguidor,presa)
JOIN tipo_terreno tt ON lower(tt.nome)=v.terreno
CROSS JOIN tipo_objecto_movel tm;

INSERT INTO perseguir (id_perseguidor,id_alvo,boost_perseguicao,boost_fuga)
SELECT p.id,a.id,4,2
FROM (VALUES ('Gato','Rato'),('Raposa','Coelho')) AS v(perseguidor,alvo)
JOIN objecto_movel p ON p.nome=v.perseguidor
JOIN objecto_movel a ON a.nome=v.alvo;

SELECT validar_cobertura_espaco(ST_MakeEnvelope(0,0,100,70,0));
