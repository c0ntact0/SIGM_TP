-- Fase 3.6.4.2: inicialização da execução e registo do passo zero.
CREATE OR REPLACE FUNCTION iniciar_simulacao(espaco geometry,
    passo_temporal double precision, participantes integer[])
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE
    obj record;
    limites geometry;
    pos geometry;
    colocados integer[] := ARRAY[]::integer[];
    tentativa integer;
    encontrado boolean;
    id_execucao integer;
BEGIN
    IF current_setting('transaction_isolation') <> 'read committed' THEN
        RAISE EXCEPTION 'As escritas do modelo requerem READ COMMITTED'
            USING ERRCODE='0A000';
    END IF;
    PERFORM pg_advisory_xact_lock(53471,1);
    IF EXISTS (SELECT 1 FROM simulacao WHERE fim IS NULL) THEN
        RAISE EXCEPTION 'Já existe uma simulação aberta' USING ERRCODE='23514';
    END IF;
    IF passo_temporal IS NULL THEN
        RAISE EXCEPTION 'Passo temporal obrigatório' USING ERRCODE='22023';
    END IF;
    PERFORM validar_passo_temporal(passo_temporal);
    PERFORM validar_cobertura_espaco(espaco);
    IF participantes IS NULL THEN
        SELECT array_agg(id ORDER BY id) INTO participantes FROM objecto_movel;
    END IF;
    IF coalesce(cardinality(participantes),0)=0 THEN
        RAISE EXCEPTION 'Não existem participantes' USING ERRCODE='23514';
    END IF;
    IF EXISTS (SELECT 1 FROM unnest(participantes) p(id)
        WHERE p.id IS NULL OR NOT EXISTS (SELECT 1 FROM objecto_movel o WHERE o.id=p.id)) THEN
        RAISE EXCEPTION 'Participante inexistente ou nulo' USING ERRCODE='23514';
    END IF;
    IF EXISTS (SELECT 1 FROM perseguir p
        WHERE (p.id_perseguidor=ANY(participantes)) <> (p.id_alvo=ANY(participantes))) THEN
        RAISE EXCEPTION 'Os pares de perseguição devem participar conjuntamente' USING ERRCODE='23514';
    END IF;

    UPDATE cinematica SET activo=false
    WHERE NOT (id_objecto=ANY(participantes));

    -- A restrição de SIMULACAO valida também a geometria do espaço.
    INSERT INTO simulacao(g_espaco,passo_temporal)
    VALUES (espaco,passo_temporal) RETURNING id INTO id_execucao;

    FOR obj IN SELECT o.id,o.id_tipo_objecto,raio_envolvente(o.g_figura) AS raio
        FROM objecto_movel o WHERE o.id=ANY(participantes) ORDER BY raio DESC,o.id
    LOOP
        limites := limites_objecto(espaco,obj.raio);
        encontrado := false;
        FOR tentativa IN 1..10000 LOOP
            pos := ST_MakePoint(
                ST_XMin(limites)+random()*(ST_XMax(limites)-ST_XMin(limites)),
                ST_YMin(limites)+random()*(ST_YMax(limites)-ST_YMin(limites)));
            IF factor_mobilidade_local(pos,obj.id_tipo_objecto)>0
               AND NOT EXISTS (
                   SELECT 1 FROM cinematica c JOIN objecto_movel o ON o.id=c.id_objecto
                   WHERE c.id_objecto=ANY(colocados)
                     AND ST_DWithin(c.g_posicao,pos,raio_envolvente(o.g_figura)+obj.raio)
               ) THEN
                encontrado := true;
                EXIT;
            END IF;
        END LOOP;
        IF NOT encontrado THEN
            RAISE EXCEPTION 'Não foi encontrada posição inicial válida para o objeto %',obj.id
                USING ERRCODE='23514';
        END IF;
        UPDATE cinematica SET
            g_posicao=pos,
            orientacao=normalizar_orientacao(random()*2*pi()),
            velocidade=ROW(ROW(0,0)::t_vector,0)::t_velocidade,
            aceleracao=ROW(ROW(0,0)::t_vector,0)::t_aceleracao,
            estado='vaguear',
            activo=true
        WHERE id_objecto=obj.id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Objeto % sem cinemática',obj.id USING ERRCODE='23514';
        END IF;
        colocados := array_append(colocados,obj.id);
    END LOOP;

    INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,
        g_posicao,orientacao,velocidade,aceleracao,estado,activo)
    SELECT c.id_objecto,id_execucao,0,0,c.g_posicao,c.orientacao,
        c.velocidade,c.aceleracao,c.estado,c.activo
    FROM cinematica c WHERE c.id_objecto=ANY(participantes);
    RETURN id_execucao;
END;
$$;

-- Compatibilidade com as chamadas anteriores: todos os objetos.
CREATE OR REPLACE FUNCTION iniciar_simulacao(espaco geometry,
    passo_temporal double precision DEFAULT 0.1)
RETURNS integer LANGUAGE sql AS $$
    SELECT iniciar_simulacao($1,$2,NULL::integer[]);
$$;
