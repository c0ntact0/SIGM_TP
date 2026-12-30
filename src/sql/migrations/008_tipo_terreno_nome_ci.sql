-- Resolver previamente nomes duplicados, preservando os fatores de mobilidade.
CREATE UNIQUE INDEX uq_tipo_terreno_nome_ci ON tipo_terreno (lower(nome));
