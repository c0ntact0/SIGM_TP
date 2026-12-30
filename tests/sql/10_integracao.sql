-- Fase 3.6.5: ciclo completo através da interface pública do motor.
BEGIN;
DO $$
DECLARE
    e geometry := ST_MakeEnvelope(0,0,100,70,0);
    figura geometry := ST_GeomFromText('POLYGON((2 0,-1 1,-1 -1,2 0))',0);
    planicie integer;
    floresta integer;
    tm integer;
    tipo_presa integer;
    p integer;
    a integer;
    livre integer;
    s integer;
    n integer;
    anteriores bigint;
    st record;
    zero_v t_velocidade := ROW(ROW(0,0)::t_vector,0)::t_velocidade;
    zero_a t_aceleracao := ROW(ROW(0,0)::t_vector,0)::t_aceleracao;
BEGIN
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__integrado_planicie',0) RETURNING id INTO planicie;
    INSERT INTO tipo_terreno(nome,prioridade) VALUES ('__integrado_floresta',1) RETURNING id INTO floresta;
    INSERT INTO terreno(g_terreno,id_tipo_terreno) VALUES
        (e,planicie),(ST_MakeEnvelope(45,0,65,70,0),floresta);
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,
        velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,
        distancia_proximidade,aceleracao_vaguear,velocidade_vaguear)
    VALUES ('__integrado',10,5,2,1,100,2*pi(),100,2,3) RETURNING id INTO tm;
    UPDATE tipo_objecto_movel SET perseguidor=true WHERE id=tm;
    INSERT INTO tipo_objecto_movel(nome,velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,perseguidor)
        SELECT nome || '_presa',velocidade_max,aceleracao_max,velocidade_angular_max,aceleracao_angular_max,distancia_visao,angulo_visao,distancia_proximidade,aceleracao_vaguear,velocidade_vaguear,false
        FROM tipo_objecto_movel WHERE id=tm RETURNING id INTO tipo_presa;
    INSERT INTO mobilidade_terreno VALUES (planicie,tm,1),(floresta,tm,0.5),(planicie,tipo_presa,1),(floresta,tipo_presa,0.5);
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__integrado_p',figura,'#FF0000',tm) RETURNING id INTO p;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto,presa_activa)
    VALUES ('__integrado_a',figura,'#00FF00',tipo_presa,true) RETURNING id INTO a;
    INSERT INTO objecto_movel(nome,g_figura,cor,id_tipo_objecto)
    VALUES ('__integrado_livre',figura,'#0000FF',tm) RETURNING id INTO livre;
    INSERT INTO cinematica(id_objecto,g_posicao,orientacao,velocidade,aceleracao)
    SELECT o.id,ST_MakePoint(0,0),0,zero_v,zero_a FROM objecto_movel o;
    INSERT INTO perseguir VALUES (p,a,4,2);

    s := iniciar_simulacao(e,0.1);
    SELECT * INTO STRICT st FROM estado_simulacao(s);
    IF NOT st.aberta OR st.num_passo IS DISTINCT FROM 0::bigint
       OR st.objectos_activos<>3 THEN
        RAISE EXCEPTION 'Inicialização integrada incorrecta';
    END IF;
    RAISE NOTICE 'Inicialização integrada: OK (simulação %)',s;

    FOR n IN 1..100 LOOP
        anteriores := st.objectos_activos;
        IF avancar_simulacao(s) IS DISTINCT FROM n::bigint THEN
            RAISE EXCEPTION 'Número de passo incorrecto: %',n;
        END IF;
        SELECT * INTO STRICT st FROM estado_simulacao(s);
        IF NOT st.aberta OR st.num_passo IS DISTINCT FROM n::bigint
           OR abs(st.instante-n*0.1)>1e-9 OR st.total_objectos<>3
           OR st.objectos_activos NOT IN (1,3)
           OR (SELECT count(*) FROM cinematica_hist h
               WHERE h.id_simulacao=s AND h.num_passo=n)<>anteriores THEN
            RAISE EXCEPTION 'Estado ou histórico incorrecto no passo %',n;
        END IF;
        IF n%25=0 THEN
            RAISE NOTICE 'Passo %: tempo % s, activos %, capturados %',
                n,st.instante,st.objectos_activos,st.objectos_capturados;
        END IF;
    END LOOP;

    IF EXISTS (SELECT 1 FROM cinematica_hist h JOIN objecto_movel o ON o.id=h.id_objecto
        WHERE h.id_simulacao=s AND
        (NOT ST_Covers(limites_objecto(e,raio_envolvente(o.g_figura)),h.g_posicao)
         OR abs(h.instante-h.num_passo*0.1)>1e-9)) THEN
        RAISE EXCEPTION 'Posição ou instante histórico incorrecto';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM cinematica_hist h0 JOIN cinematica_hist h2
        ON h0.id_simulacao=h2.id_simulacao AND h0.id_objecto=h2.id_objecto
        WHERE h0.id_simulacao=s AND h0.id_objecto=livre
          AND h0.num_passo=0 AND h2.num_passo=2
          AND ST_Distance(h0.g_posicao,h2.g_posicao)>0) THEN
        RAISE EXCEPTION 'Objeto livre não se deslocou';
    END IF;
    IF EXISTS (
        SELECT 1 FROM cinematica c JOIN LATERAL (
            SELECT h.* FROM cinematica_hist h
            WHERE h.id_simulacao=s AND h.id_objecto=c.id_objecto
            ORDER BY h.num_passo DESC LIMIT 1
        ) h ON true
        WHERE NOT ST_Equals(c.g_posicao,h.g_posicao)
           OR c.orientacao IS DISTINCT FROM h.orientacao
           OR c.velocidade IS DISTINCT FROM h.velocidade
           OR c.aceleracao IS DISTINCT FROM h.aceleracao
           OR c.estado IS DISTINCT FROM h.estado
           OR c.activo IS DISTINCT FROM h.activo
    ) THEN RAISE EXCEPTION 'Estado actual difere do último estado histórico'; END IF;
    RAISE NOTICE 'Evolução de 100 passos, contenção e histórico: OK';

    IF terminar_simulacao(s) IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Término integrado falhou';
    END IF;
    SELECT * INTO STRICT st FROM estado_simulacao(s);
    IF st.aberta OR st.fim IS NULL OR st.num_passo<>100
       OR abs(st.instante-10)>1e-9 THEN
        RAISE EXCEPTION 'Estado final incorrecto';
    END IF;
    SET CONSTRAINTS ct_objecto_cinematica,ct_cinematica_objecto IMMEDIATE;
    RAISE NOTICE 'Término integrado: OK';
    RAISE NOTICE 'Validação integrada do motor: OK';
END;
$$;
ROLLBACK;
