-- Tipos compostos segundo a Aula Prática 4.
CREATE TYPE t_vector AS (
    x double precision,
    y double precision
);

CREATE TYPE t_velocidade AS (
    linear t_vector,
    angular double precision
);

CREATE TYPE t_aceleracao AS (
    linear t_vector,
    angular double precision
);

-- Estados comportamentais do objeto móvel.
CREATE TYPE t_estado AS ENUM (
    'vaguear',
    'perseguicao',
    'fuga'
);
