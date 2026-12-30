-- Fase 3.6.4.3: cenário determinístico para testar a integração do motor.
BEGIN;
DO $$
DECLARE
    e geometry := ST_MakeEnvelope(-10,-10,10,10,0);
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    tt integer;
    tm integer;
    tipo_presa integer;
    p integer;
    a integer;
    livre integer;
    s integer;
    c cinematica;
    zero_v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    zero_a t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
BEGIN
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__evolucao',0) RETURNING id INTO tt;
    INSERT INTO terreno(g_terreno,id_tipo_terreno) VALUES (e,tt);
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade)
    VALUES ('__evolucao',20,5,2,1,100,2*pi(),100) RETURNING id INTO tm;
    UPDATE tipo_objecto_movel SET perseguidor=true WHERE id=tm;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,perseguidor)
        SELECT nome || '_presa',velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,false
        FROM tipo_objecto_movel WHERE id=tm RETURNING id INTO tipo_presa;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__evolucao_p',figura,'#FF0000',tm) RETURNING id INTO p;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto,presa_activa)
    VALUES ('__evolucao_a',figura,'#00FF00',tipo_presa,true) RETURNING id INTO a;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__evolucao_livre',figura,'#0000FF',tm) RETURNING id INTO livre;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    VALUES (p,ST_MakePoint(-8,0),0,ROW(ROW(16,0)::t_vector,0)::t_velocidade,zero_a),
           (a,ST_MakePoint(0,0),0,zero_v,zero_a),
           (livre,ST_MakePoint(8,6),0,ROW(ROW(4,0)::t_vector,0)::t_velocidade,zero_a);
    INSERT INTO perseguir VALUES (p,a,2,4);
    -- Passo zero determinístico em vez da distribuição aleatória.
    INSERT INTO simulacao(g_espaco,passo_temporal) VALUES (e,1) RETURNING id INTO s;
    INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,
        g_posicao,orientacao,velocidade,aceleracao,estado,activo)
    SELECT id_objecto,s,0,0,g_posicao,orientacao,velocidade,aceleracao,estado,activo
    FROM cinematica;
    IF avancar_simulacao(s) IS DISTINCT FROM 1::bigint THEN
        RAISE EXCEPTION 'Número do primeiro passo incorrecto';
    END IF;
    SELECT * INTO STRICT c FROM cinematica WHERE id_objecto=p;
    IF c.activo OR c.estado<>'perseguicao' OR ST_Distance(c.g_posicao,ST_MakePoint(-4,0))>1e-9
       OR abs(((c.velocidade).linear).x-16.5)>1e-9
       OR abs(((c.aceleracao).linear).x-2)>1e-9 THEN
        RAISE EXCEPTION 'Estado do perseguidor no contacto incorrecto: %',c;
    END IF;
    SELECT * INTO STRICT c FROM cinematica WHERE id_objecto=a;
    IF c.activo OR c.estado<>'fuga' OR ST_Distance(c.g_posicao,ST_MakePoint(0,0))>1e-9
       OR abs(((c.velocidade).linear).x-1)>1e-9
       OR abs(((c.aceleracao).linear).x-4)>1e-9 THEN
        RAISE EXCEPTION 'Estado da presa no contacto incorrecto: %',c;
    END IF;
    RAISE NOTICE 'Captura contínua e cinemática no primeiro contacto: OK';
    SELECT * INTO STRICT c FROM cinematica WHERE id_objecto=livre;
    IF NOT c.activo OR ST_Distance(c.g_posicao,ST_MakePoint(4,6))>1e-9
       OR abs(((c.velocidade).linear).x+4)>1e-9 OR abs(c.orientacao-pi())>1e-9 THEN
        RAISE EXCEPTION 'Reflexão do objeto livre incorrecta: %',c;
    END IF;
    IF (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s AND num_passo=1 AND instante=1)<>3
       OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s AND num_passo=1 AND NOT activo)<>2
       OR NOT EXISTS (SELECT 1 FROM simulacao WHERE id=s AND fim IS NULL) THEN
        RAISE EXCEPTION 'Histórico ou continuidade da execução incorrectos';
    END IF;
    RAISE NOTICE 'Reflexão e continuação após captura: OK';
    IF avancar_simulacao(s) IS DISTINCT FROM 2::bigint THEN
        RAISE EXCEPTION 'Número do segundo passo incorrecto';
    END IF;
    IF (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s AND num_passo=2 AND instante=2
        AND id_objecto=livre AND activo)<>1
       OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s AND num_passo=2)<>1
       OR (SELECT count(*) FROM cinematica_hist WHERE id_simulacao=s)<>7
       OR NOT EXISTS (SELECT 1 FROM perseguir WHERE id_perseguidor=p AND id_alvo=a) THEN
        RAISE EXCEPTION 'Histórico posterior à captura incorrecto';
    END IF;
    SELECT * INTO STRICT c FROM cinematica WHERE id_objecto=livre;
    IF ST_Distance(c.g_posicao,ST_MakePoint(0,6))>1e-9 THEN
        RAISE EXCEPTION 'Evolução posterior incorrecta';
    END IF;
    UPDATE simulacao SET fim=clock_timestamp() WHERE id=s;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Histórico sem novos registos dos capturados: OK';
    RAISE NOTICE 'Evolução simultânea: OK';
END;
$$;
ROLLBACK;
