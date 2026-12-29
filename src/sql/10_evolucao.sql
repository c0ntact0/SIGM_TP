-- Fase 3.6.4.3: evolução simultânea e captura no primeiro contacto.
CREATE FUNCTION cinematica_capturada(anterior cinematica, candidato cinematica,
    posicao geometry, sx integer, sy integer, tempo double precision)
RETURNS cinematica LANGUAGE plpgsql STABLE STRICT AS $$
DECLARE
    t tipo_objecto_movel;
    r cinematica := anterior;
    factor double precision;
    paridade integer := sx*sy;
BEGIN
    SELECT tm.* INTO STRICT t FROM objecto_movel o
        JOIN tipo_objecto_movel tm ON tm.id=o.id_tipo_objecto
        WHERE o.id=anterior.id_objecto;
    factor := factor_mobilidade_local(anterior.g_posicao,t.id);
    t.velocidade_max := limite_velocidade_local(t.velocidade_max,factor);
    r.aceleracao := candidato.aceleracao;
    r.estado := candidato.estado;
    IF tempo>0 THEN
        r := novo_cinematica_limitada(r,t,tempo);
    ELSE
        r.velocidade := limitar_velocidade(r.velocidade,t.velocidade_max,t.velocidade_angular_max);
    END IF;
    r.g_posicao := posicao;
    r.velocidade := ROW(ROW(sx*((r.velocidade).linear).x,
        sy*((r.velocidade).linear).y)::t_vector,
        paridade*(r.velocidade).angular)::t_velocidade;
    r.aceleracao := ROW(ROW(sx*((r.aceleracao).linear).x,
        sy*((r.aceleracao).linear).y)::t_vector,
        paridade*(r.aceleracao).angular)::t_aceleracao;
    IF sx<>1 OR sy<>1 THEN
        r.orientacao := normalizar_orientacao(atan2(sy*sin(r.orientacao),sx*cos(r.orientacao)));
    END IF;
    r.activo := false;
    RETURN r;
END;
$$;

CREATE FUNCTION avancar_simulacao(id_simulacao integer)
RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE
    s simulacao;
    obj record;
    par record;
    contacto record;
    ids integer[] := ARRAY[]::integer[];
    raios double precision[] := ARRAY[]::double precision[];
    anteriores cinematica[] := ARRAY[]::cinematica[];
    candidatos cinematica[] := ARRAY[]::cinematica[];
    resultados cinematica[] := ARRAY[]::cinematica[];
    r cinematica;
    i integer;
    p integer;
    a integer;
    passo bigint;
    tempo double precision;
BEGIN
    PERFORM pg_advisory_xact_lock(53471,1);
    SELECT * INTO STRICT s FROM simulacao WHERE id=id_simulacao AND fim IS NULL;
    SELECT max(h.num_passo)+1 INTO passo FROM cinematica_hist h
        WHERE h.id_simulacao=s.id;
    IF passo IS NULL THEN
        RAISE EXCEPTION 'Simulação sem passo inicial' USING ERRCODE='23514';
    END IF;
    tempo := passo*s.passo_temporal;

    -- Nenhuma escrita até todos os candidatos e resultados estarem calculados.
    FOR obj IN SELECT c AS cin,raio_envolvente(o.g_figura) AS raio
        FROM cinematica c JOIN objecto_movel o ON o.id=c.id_objecto
        WHERE c.activo ORDER BY c.id_objecto
    LOOP
        r := obj.cin;
        ids := array_append(ids,r.id_objecto);
        raios := array_append(raios,obj.raio);
        anteriores := array_append(anteriores,r);
        candidatos := array_append(candidatos,novo_cinematica_comportamento(r,s.passo_temporal));
        resultados := array_append(resultados,r);
    END LOOP;
    IF cardinality(ids)=0 THEN
        UPDATE simulacao SET fim=clock_timestamp() WHERE id=s.id;
        RETURN passo-1;
    END IF;

    -- Os pares são disjuntos pelas restrições existentes de PERSEGUIR.
    FOR par IN SELECT * FROM perseguir ORDER BY id_perseguidor LOOP
        p := array_position(ids,par.id_perseguidor);
        a := array_position(ids,par.id_alvo);
        IF p IS NULL OR a IS NULL THEN CONTINUE; END IF;
        SELECT * INTO contacto FROM captura_continua(
            anteriores[p],candidatos[p],anteriores[a],candidatos[a],
            s.g_espaco,raios[p],raios[a]);
        IF FOUND THEN
            resultados[p] := cinematica_capturada(anteriores[p],candidatos[p],
                contacto.posicao_perseguidor,contacto.sinal_px,contacto.sinal_py,
                contacto.fraccao*s.passo_temporal);
            resultados[a] := cinematica_capturada(anteriores[a],candidatos[a],
                contacto.posicao_alvo,contacto.sinal_ax,contacto.sinal_ay,
                contacto.fraccao*s.passo_temporal);
        END IF;
    END LOOP;
    FOR i IN 1..cardinality(ids) LOOP
        r := resultados[i];
        IF r.activo THEN
            resultados[i] := reflectir_cinematica(anteriores[i],candidatos[i],s.g_espaco,raios[i]);
        END IF;
    END LOOP;

    FOR i IN 1..cardinality(ids) LOOP
        r := resultados[i];
        UPDATE cinematica SET g_posicao=r.g_posicao,orientacao=r.orientacao,
            velocidade=r.velocidade,aceleracao=r.aceleracao,estado=r.estado,activo=r.activo
        WHERE id_objecto=r.id_objecto;
        INSERT INTO cinematica_hist(id_objecto,id_simulacao,num_passo,instante,
            g_posicao,orientacao,velocidade,aceleracao,estado,activo)
        VALUES (r.id_objecto,s.id,passo,tempo,r.g_posicao,r.orientacao,
            r.velocidade,r.aceleracao,r.estado,r.activo);
    END LOOP;
    IF NOT EXISTS (SELECT 1 FROM cinematica WHERE activo) THEN
        UPDATE simulacao SET fim=clock_timestamp() WHERE id=s.id;
    END IF;
    RETURN passo;
END;
$$;
