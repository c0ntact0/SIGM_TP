-- Classificação dos papéis de perseguição.
CREATE FUNCTION validar_papeis_classificados()
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM perseguir p
        JOIN objecto_movel op ON op.id = p.id_perseguidor
        JOIN tipo_objecto_movel tp ON tp.id = op.id_tipo_objecto
        JOIN objecto_movel oa ON oa.id = p.id_alvo
        JOIN tipo_objecto_movel ta ON ta.id = oa.id_tipo_objecto
        WHERE NOT tp.perseguidor OR ta.perseguidor
    ) THEN
        RAISE EXCEPTION 'A associação requer um tipo perseguidor e um tipo presa'
            USING ERRCODE = '23514';
    END IF;
END;
$$;

CREATE FUNCTION verificar_papeis_classificados()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    PERFORM validar_papeis_classificados();
    RETURN NULL;
END;
$$;

CREATE TRIGGER tr_perseguir_classificacao
AFTER INSERT OR UPDATE OF id_perseguidor, id_alvo ON perseguir
FOR EACH STATEMENT EXECUTE FUNCTION verificar_papeis_classificados();

CREATE TRIGGER tr_objecto_papel
AFTER UPDATE OF id_tipo_objecto ON objecto_movel
FOR EACH STATEMENT EXECUTE FUNCTION verificar_papeis_classificados();

CREATE TRIGGER tr_tipo_papel
AFTER UPDATE OF perseguidor ON tipo_objecto_movel
FOR EACH STATEMENT EXECUTE FUNCTION verificar_papeis_classificados();

SELECT validar_papeis_classificados();
