-- Fase 3.6.4.4: consulta e encerramento da execução.
CREATE FUNCTION terminar_simulacao(id_simulacao integer)
RETURNS boolean LANGUAGE plpgsql AS $$
BEGIN
    PERFORM pg_advisory_xact_lock(53471,1);
    UPDATE simulacao SET fim=clock_timestamp()
    WHERE id=id_simulacao AND fim IS NULL;
    RETURN FOUND;
END;
$$;

-- O último estado histórico de cada objeto pertence à execução consultada,
-- mesmo depois de uma nova execução alterar CINEMATICA.
CREATE FUNCTION estado_simulacao(id_simulacao integer)
RETURNS TABLE(id integer, inicio timestamptz, fim timestamptz,
    aberta boolean, passo_temporal double precision, num_passo bigint,
    instante double precision, total_objectos bigint,
    objectos_activos bigint, objectos_capturados bigint)
LANGUAGE sql STABLE AS $$
    SELECT s.id,s.inicio,s.fim,s.fim IS NULL,s.passo_temporal,
        h.passo,h.passo*s.passo_temporal,h.total,h.activos,h.total-h.activos
    FROM simulacao s
    CROSS JOIN LATERAL (
        SELECT max(u.num_passo) AS passo,count(*) AS total,
            count(*) FILTER (WHERE u.activo) AS activos
        FROM (
            SELECT DISTINCT ON (ch.id_objecto) ch.num_passo,ch.activo
            FROM cinematica_hist ch
            WHERE ch.id_simulacao=s.id
            ORDER BY ch.id_objecto,ch.num_passo DESC
        ) u
    ) h
    WHERE s.id=$1;
$$;
