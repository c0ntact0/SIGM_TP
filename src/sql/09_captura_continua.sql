-- Fase 3.6.3.1. Deteção contínua no percurso de Euler explícito.
-- Coordenadas relativas e cálculo da raiz em numeric para reduzir cancelamento.
-- NULL significa ausência de contacto no segmento temporal normalizado.
CREATE FUNCTION primeiro_contacto_linear(rx numeric, ry numeric,
    dx numeric, dy numeric, raio numeric)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    a numeric := dx*dx+dy*dy;
    b numeric := rx*dx+ry*dy;
    c numeric := rx*rx+ry*ry-raio*raio;
    disc numeric;
    raiz numeric;
BEGIN
    IF raio<=0 THEN
        RAISE EXCEPTION 'Raio de captura inválido' USING ERRCODE='22023';
    END IF;
    IF c<=0 THEN RETURN 0; END IF;
    IF a=0 OR b>=0 THEN RETURN NULL; END IF;
    disc := b*b-a*c;
    IF disc<0 THEN RETURN NULL; END IF;
    -- Raiz de entrada, racionalizada para evitar subtração de valores próximos.
    raiz := c/(-b+sqrt(disc));
    IF raiz BETWEEN 0 AND 1 THEN RETURN raiz; END IF;
    RETURN NULL;
END;
$$;

-- Recebe os candidatos ANTES da reflexão. Cada eixo tem o seu limite,
-- posição e deslocamento por passo. Processa os eventos por ordem temporal,
-- sem materializar todos os segmentos. Uma linha por captura, zero se não houver.
CREATE FUNCTION captura_continua(p0 cinematica, p1 cinematica,
    a0 cinematica, a1 cinematica, espaco geometry,
    raio_p double precision, raio_a double precision)
RETURNS TABLE(fraccao double precision, posicao_perseguidor geometry,
    posicao_alvo geometry, sinal_px integer, sinal_py integer,
    sinal_ax integer, sinal_ay integer)
LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    lp geometry := limites_objecto(espaco,raio_p);
    la geometry := limites_objecto(espaco,raio_a);
    inferior numeric[] := ARRAY[ST_XMin(lp),ST_YMin(lp),ST_XMin(la),ST_YMin(la)]::numeric[];
    superior numeric[] := ARRAY[ST_XMax(lp),ST_YMax(lp),ST_XMax(la),ST_YMax(la)]::numeric[];
    pos numeric[] := ARRAY[ST_X(p0.g_posicao),ST_Y(p0.g_posicao),
        ST_X(a0.g_posicao),ST_Y(a0.g_posicao)]::numeric[];
    destino numeric[] := ARRAY[ST_X(p1.g_posicao),ST_Y(p1.g_posicao),
        ST_X(a1.g_posicao),ST_Y(a1.g_posicao)]::numeric[];
    vel numeric[] := ARRAY[0,0,0,0]::numeric[];
    sinais integer[] := ARRAY[1,1,1,1];
    eventos numeric[];
    fim_pos numeric[];
    decorrido numeric := 0;
    duracao numeric;
    contacto numeric;
    raio numeric := raio_p::numeric+raio_a::numeric;
    i integer;
    n integer := 0;
BEGIN
    IF p0.id_objecto IS DISTINCT FROM p1.id_objecto
       OR a0.id_objecto IS DISTINCT FROM a1.id_objecto THEN
        RAISE EXCEPTION 'Estados de objetos distintos' USING ERRCODE='22023';
    END IF;
    IF p0.activo IS NOT TRUE OR a0.activo IS NOT TRUE
       OR p0.id_objecto=a0.id_objecto THEN RETURN; END IF;
    FOR i IN 1..4 LOOP
        IF pos[i] IS NULL OR destino[i] IS NULL
           OR NOT (pos[i] BETWEEN inferior[i] AND superior[i])
           OR NOT (destino[i]>'-Infinity'::numeric AND destino[i]<'Infinity'::numeric) THEN
            RAISE EXCEPTION 'Posições inválidas para captura contínua' USING ERRCODE='22023';
        END IF;
        vel[i] := destino[i]-pos[i];
    END LOOP;
    LOOP
        n := n+1;
        IF n>100000 THEN
            RAISE EXCEPTION 'Demasiadas reflexões num passo; reduzir o passo temporal'
                USING ERRCODE='54000';
        END IF;
        -- Contacto inicial (ou num evento) precede qualquer novo deslocamento.
        IF (pos[1]-pos[3])^2+(pos[2]-pos[4])^2<=raio*raio THEN
            contacto := 0;
            EXIT;
        END IF;
        IF decorrido>=1 THEN RETURN; END IF;
        -- Limita a escala decimal dos eventos e posições para evitar crescimento
        -- da precisão intermédia em passos com muitas reflexões.
        eventos := ARRAY[NULL,NULL,NULL,NULL]::numeric[];
        duracao := 1-decorrido;
        FOR i IN 1..4 LOOP
            IF vel[i]>0 THEN
                eventos[i] := round((superior[i]-pos[i])/vel[i],40);
            ELSIF vel[i]<0 THEN
                eventos[i] := round((inferior[i]-pos[i])/vel[i],40);
            END IF;
            IF eventos[i] IS NOT NULL THEN
                duracao := least(duracao,eventos[i]);
            END IF;
        END LOOP;
        fim_pos := pos;
        FOR i IN 1..4 LOOP
            IF eventos[i]=duracao THEN
                fim_pos[i] := CASE WHEN vel[i]>0 THEN superior[i] ELSE inferior[i] END;
            ELSE
                fim_pos[i] := greatest(inferior[i],least(superior[i],round(pos[i]+vel[i]*duracao,40)));
            END IF;
        END LOOP;
        contacto := primeiro_contacto_linear(pos[1]-pos[3],pos[2]-pos[4],
            (fim_pos[1]-pos[1])-(fim_pos[3]-pos[3]),
            (fim_pos[2]-pos[2])-(fim_pos[4]-pos[4]),raio);
        IF contacto IS NOT NULL THEN
            FOR i IN 1..4 LOOP
                pos[i] := pos[i]+contacto*(fim_pos[i]-pos[i]);
                IF contacto=1 AND eventos[i]=duracao THEN sinais[i] := -sinais[i]; END IF;
            END LOOP;
            decorrido := decorrido+contacto*duracao;
            EXIT;
        END IF;
        pos := fim_pos;
        decorrido := decorrido+duracao;
        FOR i IN 1..4 LOOP
            IF eventos[i]=duracao THEN
                vel[i] := -vel[i];
                sinais[i] := -sinais[i];
            END IF;
        END LOOP;
    END LOOP;
    fraccao := decorrido::double precision;
    posicao_perseguidor := ST_MakePoint(pos[1]::double precision,pos[2]::double precision);
    posicao_alvo := ST_MakePoint(pos[3]::double precision,pos[4]::double precision);
    sinal_px := sinais[1]; sinal_py := sinais[2];
    sinal_ax := sinais[3]; sinal_ay := sinais[4];
    RETURN NEXT;
END;
$$;
