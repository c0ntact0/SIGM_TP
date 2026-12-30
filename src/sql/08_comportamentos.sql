-- Comportamentos: decisão e comando, sem modificar as relações.
CREATE OR REPLACE FUNCTION estado_comportamental(perseguidor boolean, alvo boolean,
    presa_activa boolean, percepcionado boolean)
RETURNS t_estado LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT CASE WHEN perseguidor AND percepcionado THEN 'perseguicao'::t_estado
                WHEN alvo AND presa_activa AND percepcionado THEN 'fuga'::t_estado
                ELSE 'vaguear'::t_estado END;
$$;

-- Comando determinístico: aproxima a velocidade vetorial de cruzeiro.
-- O factor será aplicado uma única vez pela função de mobilidade.
CREATE OR REPLACE FUNCTION aceleracao_vaguear(c cinematica, t tipo_objecto_movel,
    factor double precision, tempo double precision)
RETURNS t_aceleracao LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    cruzeiro double precision;
    actual t_vector;
    erro t_vector;
    comando t_vector;
    limite double precision;
    n double precision;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    cruzeiro := limite_velocidade_local(t.velocidade_vaguear,factor);
    actual := limitar_vector((c.velocidade).linear,
        limite_velocidade_local(t.velocidade_max,factor));
    erro := ROW(cos(c.orientacao),sin(c.orientacao))::t_vector * cruzeiro - actual;
    n := norma(erro);
    IF factor=0 OR t.aceleracao_vaguear=0 OR n=0 THEN
        comando := ROW(0,0)::t_vector;
    ELSE
        -- Limitar também pelo erro restante, compensando o factor que
        -- será aplicado a seguir, para não ultrapassar o alvo num passo.
        limite := least(t.aceleracao_vaguear,(n/tempo)/factor);
        -- O erro tem unidades de velocidade: normalizar antes de
        -- atribuir a magnitude de aceleração pretendida.
        comando := limitar_vector((erro / n) * limite,limite);
    END IF;
    RETURN ROW(comando,
        limitar_escalar(-(c.velocidade).angular/tempo,t.aceleracao_angular_max)
    )::t_aceleracao;
END;
$$;

-- Variante estocástica: preservar o comando linear de cruzeiro e
-- acrescentar aceleração angular aleatória amortecida.
CREATE OR REPLACE FUNCTION aceleracao_vaguear_aleatoria(c cinematica,
    t tipo_objecto_movel, factor double precision, tempo double precision)
RETURNS t_aceleracao LANGUAGE plpgsql VOLATILE STRICT AS $$
DECLARE
    comando t_aceleracao := aceleracao_vaguear(c,t,factor,tempo);
    intensidade CONSTANT double precision := 0.3;
    amortecimento CONSTANT double precision := 0.5;
    referencia CONSTANT double precision := 0.1;
    amplitude double precision;
    k double precision;
BEGIN
    -- Sem cruzeiro ou capacidade angular, manter a travagem anterior.
    IF factor=0 OR t.velocidade_vaguear=0 OR t.velocidade_max=0
        OR t.aceleracao_vaguear=0 OR t.aceleracao_max=0
        OR t.velocidade_angular_max=0 OR t.aceleracao_angular_max=0 THEN
        RETURN comando;
    END IF;
    -- Escala aproximada de difusão: Var(delta omega) proporcional a dt,
    -- limitada para passos muito pequenos. Evitar inversão por amortecimento.
    amplitude := t.aceleracao_angular_max *
        least(1::double precision,intensidade*sqrt(referencia/tempo));
    k := least(amortecimento,1/tempo);
    comando.angular := limitar_escalar(
        amplitude*(2*random()-1)-k*(c.velocidade).angular,
        t.aceleracao_angular_max);
    RETURN comando;
END;
$$;

-- Comando linear dirigido para o destino; boost em unidades de aceleração.
-- A orientação é controlada separadamente, após a mobilidade.
CREATE OR REPLACE FUNCTION aceleracao_dirigida(c cinematica, t tipo_objecto_movel,
    direccao t_vector, boost double precision, tempo double precision)
RETURNS t_aceleracao LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    unitario t_vector;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    IF NOT (boost>=0 AND boost<'Infinity'::double precision) THEN
        RAISE EXCEPTION 'Boost deve ser finito e não negativo' USING ERRCODE='22023';
    END IF;
    unitario := normalizar(direccao);
    IF unitario IS NULL THEN unitario := ROW(0,0)::t_vector; END IF;
    RETURN ROW(unitario*boost,0)::t_aceleracao;
END;
$$;

-- O candidato já contém a orientação integrada por Euler explícito e
-- a velocidade linear efetiva (mobilidade e saturação incluídas).
-- O comando angular inicial foi zero, pelo que omega ainda é a
-- velocidade angular inicial limitada.
CREATE OR REPLACE FUNCTION orientar_cinematica(c cinematica, t tipo_objecto_movel,
    tempo double precision)
RETURNS cinematica LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    r cinematica := c;
    v t_vector := (c.velocidade).linear;
    omega double precision := (c.velocidade).angular;
    amax double precision := t.aceleracao_angular_max;
    delta double precision;
    d double precision;
    desejada double precision := 0;
    alpha double precision;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    IF amax=0 THEN RETURN r; END IF;
    IF norma(v)>1e-6 THEN
        delta := atan2((v).y,(v).x)-c.orientacao;
        delta := atan2(sin(delta),cos(delta));
        d := abs(delta);
        -- Margem conservadora para Euler explícito:
        -- omega^2/(2*amax) + abs(omega)*tempo <= d.
        -- Forma racionalizada da raiz positiva.
        desejada := sign(delta)*least(t.velocidade_angular_max,
            d/tempo, 2*d/(sqrt(tempo*tempo+2*d/amax)+tempo));
    END IF;
    -- Sem movimento linear significativo, travar a rotação.
    alpha := limitar_escalar((desejada-omega)/tempo,amax);
    r.aceleracao := ROW((c.aceleracao).linear,alpha)::t_aceleracao;
    r.velocidade := ROW(v,limitar_escalar(omega+alpha*tempo,
        t.velocidade_angular_max))::t_velocidade;
    RETURN r;
END;
$$;

-- Avalia o comportamento a partir dos estados atuais.
-- Não altera a associação perseguir, nem grava o estado candidato.
CREATE OR REPLACE FUNCTION novo_cinematica_comportamento(c cinematica, tempo double precision)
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
    factor double precision;
BEGIN
    PERFORM validar_passo_temporal(tempo);
    IF c.activo IS NOT TRUE THEN RETURN c; END IF;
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
    factor := factor_mobilidade_local(c.g_posicao,t.id);
    CASE candidato.estado
        WHEN 'perseguicao' THEN
            direccao := vector_entre_pontos(c.g_posicao,outro.g_posicao);
            comando := aceleracao_dirigida(c,t,direccao,rel.boost_perseguicao,tempo);
        WHEN 'fuga' THEN
            direccao := vector_entre_pontos(outro.g_posicao,c.g_posicao);
            comando := aceleracao_dirigida(c,t,direccao,rel.boost_fuga,tempo);
        ELSE
            comando := aceleracao_vaguear_aleatoria(c,t,factor,tempo);
    END CASE;
    candidato := novo_cinematica_mobilidade(candidato,t,comando,factor,tempo);
    IF candidato.estado IN ('perseguicao','fuga') THEN
        candidato := orientar_cinematica(candidato,t,tempo);
    END IF;
    RETURN candidato;
END;
$$;
