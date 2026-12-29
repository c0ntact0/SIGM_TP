-- Comportamentos: decisão e comando, sem modificar as relações.
CREATE FUNCTION estado_comportamental(perseguidor boolean, alvo boolean,
    presa_activa boolean, percepcionado boolean)
RETURNS t_estado LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT CASE WHEN perseguidor AND percepcionado THEN 'perseguicao'::t_estado
                WHEN alvo AND presa_activa AND percepcionado THEN 'fuga'::t_estado
                ELSE 'vaguear'::t_estado END;
$$;

-- Amostras independentes em [0,1], permitindo testes determinísticos.
CREATE FUNCTION aceleracao_vaguear(c cinematica, t tipo_objecto_movel,
    u double precision, v double precision)
RETURNS t_aceleracao LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF NOT (u BETWEEN 0 AND 1 AND v BETWEEN 0 AND 1) THEN
        RAISE EXCEPTION 'Amostras devem pertencer a [0,1]' USING ERRCODE='22023';
    END IF;
    RETURN ROW(ROW(cos(c.orientacao),sin(c.orientacao))::t_vector
                   * (u*t.aceleracao_max),
               (2*v-1)*t.aceleracao_angular_max)::t_aceleracao;
END;
$$;

-- Vetor dirigido para o destino; boost em unidades de aceleração.
-- Coincidência: não existe direção definida.
CREATE FUNCTION aceleracao_dirigida(c cinematica, t tipo_objecto_movel,
    direccao t_vector, boost double precision, tempo double precision)
RETURNS t_aceleracao LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    unitario t_vector;
    delta double precision;
    omega double precision;
    alpha double precision;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    IF NOT (boost>=0 AND boost<'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Boost deve ser finito e não negativo' USING ERRCODE='22023';
    END IF;
    unitario := normalizar(direccao);
    IF unitario IS NULL THEN
        unitario := ROW(0,0)::t_vector;
        omega := 0;
    ELSE
        delta := atan2((direccao).y,(direccao).x)-c.orientacao;
        delta := atan2(sin(delta),cos(delta));
        omega := limitar_escalar(delta/tempo,t.velocidade_angular_max);
    END IF;
    alpha := limitar_escalar((omega-(c.velocidade).angular)/tempo,
                             t.aceleracao_angular_max);
    RETURN ROW(unitario*boost,alpha)::t_aceleracao;
END;
$$;

-- Avalia o comportamento a partir dos estados atuais.
-- Não altera a associação perseguir, nem grava o estado candidato.
CREATE FUNCTION novo_cinematica_comportamento(c cinematica, tempo double precision)
RETURNS cinematica LANGUAGE plpgsql VOLATILE STRICT AS $$
DECLARE
    t tipo_objecto_movel;
    activa boolean;
    rel perseguir;
    outro cinematica;
    candidato cinematica := c;
    comando t_aceleracao;
    direccao t_vector;
    detectado boolean;
    papel_perseguidor boolean;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    SELECT tm.* INTO STRICT t FROM objecto_movel o
        JOIN tipo_objecto_movel tm ON tm.id=o.id_tipo_objecto
        WHERE o.id=c.id_objecto;
    SELECT o.presa_activa INTO STRICT activa FROM objecto_movel o WHERE o.id=c.id_objecto;
    SELECT p.* INTO rel FROM perseguir p
        WHERE p.id_perseguidor=c.id_objecto OR p.id_alvo=c.id_objecto;
    candidato.estado := 'vaguear';
    IF FOUND THEN
        papel_perseguidor := rel.id_perseguidor=c.id_objecto;
        SELECT b.* INTO STRICT outro FROM cinematica b
            WHERE b.id_objecto=CASE WHEN papel_perseguidor THEN rel.id_alvo ELSE rel.id_perseguidor END;
        SELECT p.percepcionado INTO STRICT detectado FROM avaliar_percepcao(c,outro,t) p;
        candidato.estado := estado_comportamental(papel_perseguidor,NOT papel_perseguidor,activa,detectado);
    END IF;
    CASE candidato.estado
        WHEN 'perseguicao' THEN
            direccao := vector_entre_pontos(c.g_posicao,outro.g_posicao);
            comando := aceleracao_dirigida(c,t,direccao,rel.boost_perseguicao,tempo);
        WHEN 'fuga' THEN
            direccao := vector_entre_pontos(outro.g_posicao,c.g_posicao);
            comando := aceleracao_dirigida(c,t,direccao,rel.boost_fuga,tempo);
        ELSE
            comando := aceleracao_vaguear(c,t,random(),random());
    END CASE;
    RETURN novo_cinematica_mobilidade(candidato,t,comando,
        factor_mobilidade_local(c.g_posicao,t.id),tempo);
END;
$$;
