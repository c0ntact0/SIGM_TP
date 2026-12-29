-- Fase 3.6.3.1: captura contínua, sem alterações às tabelas.
DO $$
DECLARE
    p0 cinematica;
    p1 cinematica;
    a0 cinematica;
    a1 cinematica;
    espaco geometry := ST_MakeEnvelope(-10,-10,10,10,0);
    caso record;
    r record;
    eps double precision := 1e-9;
BEGIN
    p0.id_objecto := 1; p0.activo := true;
    a0.id_objecto := 2; a0.activo := true;
    -- Raios unitários; limites dos centros [-9,9].
    FOR caso IN SELECT * FROM (VALUES
        ('ultrapassagem',-8,0,8,0,0,0,0,0,0.375::double precision),
        ('movimento simultâneo',-6,0,6,0,0,-6,0,6,(0.5-sqrt(2::double precision)/12)),
        ('cruzamento em instantes distintos',-8,0,8,0,0,-2,0,8,NULL),
        ('tangência',-8,2,8,2,0,0,0,0,0.5),
        ('contacto no início',-2,0,-8,0,0,0,0,0,0),
        ('contacto no fim',-8,0,-2,0,0,0,0,0,1),
        ('velocidade relativa nula',-8,0,-4,0,0,0,4,0,NULL),
        ('repouso com sobreposição',-1,0,-1,0,0,0,0,0,0),
        ('repouso sem contacto',-3,0,-3,0,0,0,0,0,NULL),
        ('falsa captura pela corda',0,0,18,8,0,4,0,4,NULL),
        ('reflexão inicial',9,0,15,0,4,0,4,0,0.5),
        ('contacto na fronteira',0,0,18,0,9,2,9,2,0.5),
        ('reflexão da presa',4,0,4,0,9,0,15,0,0.5),
        ('reflexões simultâneas no canto',9,9,15,15,5,5,5,5,(4-sqrt(2::double precision))/6)
    ) AS q(nome,px,py,qx,qy,ax,ay,alvo_x1,alvo_y1,esperado) LOOP
        p0.g_posicao := ST_MakePoint(caso.px,caso.py);
        a0.g_posicao := ST_MakePoint(caso.ax,caso.ay);
        p1 := p0; a1 := a0;
        p1.g_posicao := ST_MakePoint(caso.qx,caso.qy);
        a1.g_posicao := ST_MakePoint(caso.alvo_x1,caso.alvo_y1);
        SELECT * INTO r FROM captura_continua(p0,p1,a0,a1,espaco,1,1);
        IF caso.esperado IS NULL THEN
            IF FOUND THEN RAISE EXCEPTION 'Falsa captura: %, %',caso.nome,r; END IF;
        ELSE
            IF NOT FOUND OR r.fraccao IS NULL OR abs(r.fraccao-caso.esperado)>eps
               OR ST_Distance(r.posicao_perseguidor,r.posicao_alvo)>2+eps
               OR ST_Covers(limites_objecto(espaco,1),r.posicao_perseguidor) IS DISTINCT FROM true
               OR ST_Covers(limites_objecto(espaco,1),r.posicao_alvo) IS DISTINCT FROM true THEN
                RAISE EXCEPTION 'Captura incorrecta: %, esperado %, obtido %',caso.nome,caso.esperado,r;
            END IF;
            IF caso.esperado>0 AND abs(ST_Distance(r.posicao_perseguidor,r.posicao_alvo)-2)>eps THEN
                RAISE EXCEPTION 'Não é o primeiro contacto: %',caso.nome;
            END IF;
            IF caso.nome='contacto na fronteira' AND r.sinal_px IS DISTINCT FROM -1 THEN
                RAISE EXCEPTION 'Paridade no contacto com a fronteira incorrecta';
            END IF;
        END IF;
        RAISE NOTICE '%: OK',caso.nome;
    END LOOP;

    -- Captura apenas após uma reflexão; ambos os extremos estão separados.
    p0.g_posicao := ST_MakePoint(0,0); p1 := p0;
    p1.g_posicao := ST_MakePoint(18,0);
    a0.g_posicao := ST_MakePoint(5,6); a1 := a0;
    a1.g_posicao := ST_MakePoint(5,-2);
    SELECT * INTO r FROM captura_continua(p0,p1,a0,a1,espaco,1,1);
    IF NOT FOUND OR r.fraccao<=0.5 OR r.sinal_px IS DISTINCT FROM -1
       OR abs(ST_Distance(r.posicao_perseguidor,r.posicao_alvo)-2)>eps THEN
        RAISE EXCEPTION 'Captura após reflexão incorrecta: %',r;
    END IF;
    RAISE NOTICE 'Captura após reflexão: OK';

    -- Duas reflexões antes do contacto (x percorre 54 unidades).
    p1.g_posicao := ST_MakePoint(54,0);
    a0.g_posicao := ST_MakePoint(5,8); a1 := a0;
    a1.g_posicao := ST_MakePoint(5,0);
    SELECT * INTO r FROM captura_continua(p0,p1,a0,a1,espaco,1,1);
    IF NOT FOUND OR r.fraccao<=0.5 OR r.sinal_px IS DISTINCT FROM 1
       OR abs(ST_Distance(r.posicao_perseguidor,r.posicao_alvo)-2)>eps THEN
        RAISE EXCEPTION 'Captura após múltiplas reflexões incorrecta: %',r;
    END IF;
    RAISE NOTICE 'Captura após múltiplas reflexões: OK';

    -- Raios diferentes: contacto a 3 unidades, não a 2.
    p0.g_posicao := ST_MakePoint(-8,0); p1 := p0;
    p1.g_posicao := ST_MakePoint(8,0);
    a0.g_posicao := ST_MakePoint(0,0); a1 := a0;
    SELECT * INTO r FROM captura_continua(p0,p1,a0,a1,espaco,2,1);
    IF NOT FOUND OR abs(r.fraccao-0.3125)>eps
       OR ST_Equals(r.posicao_perseguidor,ST_MakePoint(-3,0)) IS DISTINCT FROM true
       OR ST_Equals(r.posicao_alvo,ST_MakePoint(0,0)) IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'Captura com raios diferentes incorrecta: %',r;
    END IF;
    RAISE NOTICE 'Raios diferentes e posições de primeiro contacto: OK';

    a0.activo := false;
    IF EXISTS (SELECT 1 FROM captura_continua(p0,p1,a0,a1,espaco,1,1)) THEN
        RAISE EXCEPTION 'Captura de inactivo';
    END IF;
    IF EXISTS (SELECT 1 FROM captura_continua(p0,p1,p0,p1,espaco,1,1)) THEN
        RAISE EXCEPTION 'Autocaptura';
    END IF;
    RAISE NOTICE 'Exclusão de inactivos e autocaptura: OK';
    RAISE NOTICE 'Captura contínua: OK';
END;
$$;
