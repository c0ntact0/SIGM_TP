-- Testes de integridade declarativa; não conservam os dados de teste.
-- As sequências IDENTITY podem avançar apesar do ROLLBACK.
BEGIN;

DO $$
DECLARE
    tt integer;
    tm integer;
    tipo_presa integer;
    o1 integer;
    o2 integer;
    o3 integer;
    s1 integer;
    s2 integer;
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))', 0);
    pos geometry := ST_MakePoint(0,0);
    v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    a t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
    teste record;
    estado_erro text;
    nome_teste text := '__teste_modelo_' || txid_current()::text;
BEGIN
    INSERT INTO tipo_terreno(nome, prioridade)
        VALUES (nome_teste, 10) RETURNING id INTO tt;
    INSERT INTO tipo_objecto_movel(
        nome, velocidade_max, aceleracao_max, velocidade_angular_max,
        aceleracao_angular_max, distancia_visao, angulo_visao, distancia_proximidade
    ) VALUES (nome_teste, 10, 5, 2, 1, 15, (2*pi())::double precision, 4)
      RETURNING id INTO tm;
    UPDATE tipo_objecto_movel SET perseguidor=true WHERE id=tm;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,perseguidor)
        SELECT nome || '_presa',velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,false
        FROM tipo_objecto_movel WHERE id=tm RETURNING id INTO tipo_presa;
    INSERT INTO terreno(g_terreno, id_tipo_terreno)
        VALUES (ST_MakeEnvelope(-10,-10,10,10,0), tt);
    INSERT INTO mobilidade_terreno(id_tipo_terreno,id_tipo_objecto)
        VALUES (tt,tm);
    IF (SELECT factor_mobilidade FROM mobilidade_terreno
        WHERE id_tipo_terreno=tt AND id_tipo_objecto=tm) IS DISTINCT FROM 1::double precision THEN
        RAISE EXCEPTION 'Fator por omissão incorreto';
    END IF;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
        VALUES (nome_teste || '_1',figura,'#FF0000',tm) RETURNING id INTO o1;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
        VALUES (nome_teste || '_2',figura,'#00FF00',tipo_presa) RETURNING id INTO o2;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
        VALUES (nome_teste || '_3',figura,'#0000FF',tm) RETURNING id INTO o3;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
        VALUES (o1,pos,0,v,a),(o2,pos,0,v,a),(o3,pos,0,v,a);
    INSERT INTO simulacao(passo_temporal,g_espaco,fim,inicio) VALUES (0.01,ST_MakeEnvelope(-10,-10,10,10,0),now(),now()) RETURNING id INTO s1;
    -- Ambas as execuções estão encerradas para testar as restrições
    -- declarativas sem a intervenção dos triggers de proteção do cenário.
    INSERT INTO simulacao(passo_temporal,g_espaco,inicio,fim)
        VALUES (0.05,ST_MakeEnvelope(-10,-10,10,10,0),now(),now()) RETURNING id INTO s2;
    INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,g_posicao,orientacao,velocidade,aceleracao,estado)
        VALUES (o1,s1,0,0,pos,0,v,a,'vaguear'),(o1,s1,1,0.01,pos,0,v,a,'vaguear'),
               (o2,s1,0,0,pos,0,v,a,'vaguear'),(o2,s1,1,0.01,pos,0,v,a,'vaguear'),
               (o1,s2,0,0,pos,0,v,a,'vaguear'),(o1,s2,1,0.05,pos,0,v,a,'vaguear');
    INSERT INTO perseguir VALUES (o1,o2,1,1);
    RAISE NOTICE 'Inserções válidas nas nove relações: OK';

    -- Cada comando inválido é executado numa subtransação.
    FOR teste IN SELECT * FROM (VALUES
        ('nome de tipo repetido', format('INSERT INTO tipo_terreno(nome,prioridade) VALUES (%L,0)',nome_teste), '23505'),
        ('nome de tipo de objeto repetido', format('INSERT INTO tipo_objecto_movel(nome, velocidade_max, aceleracao_max, velocidade_angular_max, aceleracao_angular_max, distancia_visao, angulo_visao, distancia_proximidade) SELECT nome, velocidade_max, aceleracao_max, velocidade_angular_max, aceleracao_angular_max, distancia_visao, angulo_visao, distancia_proximidade FROM tipo_objecto_movel WHERE id=%s',tm), '23505'),
        ('prioridade negativa', format('UPDATE tipo_terreno SET prioridade=-1 WHERE id=%s',tt), '23514'),
        ('aceleração de vaguear negativa', format('UPDATE tipo_objecto_movel SET aceleracao_vaguear=-1 WHERE id=%s',tm), '23514'),
        ('aceleração de vaguear excessiva', format('UPDATE tipo_objecto_movel SET aceleracao_vaguear=6 WHERE id=%s',tm), '23514'),
        ('velocidade de vaguear negativa', format('UPDATE tipo_objecto_movel SET velocidade_vaguear=-1 WHERE id=%s',tm), '23514'),
        ('velocidade de vaguear excessiva', format('UPDATE tipo_objecto_movel SET velocidade_vaguear=11 WHERE id=%s',tm), '23514'),
        ('velocidade de vaguear não finita', format('UPDATE tipo_objecto_movel SET velocidade_vaguear=%L WHERE id=%s','NaN',tm), '23514'),
        ('limite negativo', format('UPDATE tipo_objecto_movel SET velocidade_max=-1 WHERE id=%s',tm), '23514'),
        ('limite não finito', format('UPDATE tipo_objecto_movel SET aceleracao_max=%L WHERE id=%s','NaN',tm), '23514'),
        ('fator negativo', format('UPDATE mobilidade_terreno SET factor_mobilidade=-1 WHERE id_tipo_terreno=%s AND id_tipo_objecto=%s',tt,tm), '23514'),
        ('mobilidade duplicada', format('INSERT INTO mobilidade_terreno VALUES (%s,%s,1)',tt,tm), '23505'),
        ('referência obrigatória nula', format('UPDATE terreno SET id_tipo_terreno=NULL WHERE id_tipo_terreno=%s',tt), '23502'),
        ('referência inexistente', format('UPDATE terreno SET id_tipo_terreno=(SELECT min(i) FROM generate_series(-100,-1) i WHERE NOT EXISTS (SELECT 1 FROM tipo_terreno t WHERE t.id=i)) WHERE id_tipo_terreno=%s',tt), '23503'),
        ('polígono vazio', format('UPDATE terreno SET g_terreno=ST_GeomFromText(%L,0) WHERE id_tipo_terreno=%s','POLYGON EMPTY',tt), '23514'),
        ('cor inválida', format('UPDATE objecto_movel SET cor=%L WHERE id=%s','red',o1), '23514'),
        ('figura fora da origem', format('UPDATE objecto_movel SET g_figura=ST_Translate(g_figura,1,0) WHERE id=%s',o1), '23514'),
        ('cinemática duplicada', format('INSERT INTO cinematica SELECT * FROM cinematica WHERE id_objecto=%s',o1), '23505'),
        ('orientação inválida', format('UPDATE cinematica SET orientacao=7 WHERE id_objecto=%s',o1), '23514'),
        ('componente nula', format('UPDATE cinematica SET velocidade=ROW(ROW(NULL,0)::t_vector,0)::t_velocidade WHERE id_objecto=%s',o1), '23514'),
        ('componente infinita', format('UPDATE cinematica SET aceleracao=ROW(ROW(0,0)::t_vector,%L::double precision)::t_aceleracao WHERE id_objecto=%s','Infinity',o1), '23514'),
        ('instante negativo', format('UPDATE cinematica_hist SET instante=-1 WHERE id_objecto=%s AND num_passo=0',o1), '23514'),
        ('passo temporal zero', 'INSERT INTO simulacao(passo_temporal,g_espaco) VALUES (0,ST_MakeEnvelope(-10,-10,10,10,0))', '23514'),
        ('passo temporal infinito', format('INSERT INTO simulacao(passo_temporal,g_espaco) VALUES (%L,ST_MakeEnvelope(-10,-10,10,10,0))','Infinity'), '23514'),
        ('fim anterior ao início', format('UPDATE simulacao SET fim=inicio-interval ''1 second'' WHERE id=%s',s1), '23514'),
        ('simulação obrigatória', format('UPDATE cinematica_hist SET id_simulacao=NULL WHERE id_objecto=%s AND num_passo=0',o1), '23502'),
        ('passo negativo', format('UPDATE cinematica_hist SET num_passo=-1 WHERE id_objecto=%s AND num_passo=0',o1), '23514'),
        ('instante não finito', format('UPDATE cinematica_hist SET instante=%L WHERE id_objecto=%s AND num_passo=0','NaN',o1), '23514'),
        ('instante infinito', format('UPDATE cinematica_hist SET instante=%L WHERE id_objecto=%s AND num_passo=0','Infinity',o1), '23514'),
        ('histórico duplicado', format('INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,g_posicao,orientacao,velocidade,aceleracao,estado) SELECT id_objecto,id_simulacao,num_passo,0.02,g_posicao,orientacao,velocidade,aceleracao,estado FROM cinematica_hist WHERE id_objecto=%s AND num_passo=0',o1), '23505'),
        ('autoperseguição', format('INSERT INTO perseguir VALUES (%s,%s,1,1)',o3,o3), '23514'),
        ('alvo duplicado', format('INSERT INTO perseguir VALUES (%s,%s,1,1)',o3,o2), '23505')
    ) AS casos(nome, comando, esperado)
    LOOP
        estado_erro := NULL;
        BEGIN
            EXECUTE teste.comando;
        EXCEPTION WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS estado_erro = RETURNED_SQLSTATE;
        END;
        IF estado_erro IS DISTINCT FROM teste.esperado THEN
            RAISE EXCEPTION 'Teste %: esperado %, obtido %',
                teste.nome, teste.esperado, estado_erro;
        END IF;
        RAISE NOTICE '%: OK', teste.nome;
    END LOOP;
    RAISE NOTICE 'Modelo relacional-estendido: OK';
END;
$$;

ROLLBACK;
