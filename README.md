
# SIGM — Trabalho Prático Final

## Enquadramento

- Instituição: Instituto Superior de Engenharia de Lisboa (ISEL)
- Unidade curricular: Sistemas de Informação Geográfica e Multimédia (SIGM)
- Curso: Mestrado em Engenharia Informática e Multimédia (MEIM)
- Ano letivo: 2026/2027

## Objetivo

Desenvolvimento de um sistema de representação e simulação de objetos
móveis num espaço bidimensional, considerando os efeitos dos terrenos
e rios sobre a sua mobilidade, bem como comportamentos de perseguição
e fuga.

O projeto contempla os objetivos base (1 a 7) do enunciado.

## Arquitetura

- PostgreSQL/PostGIS: modelo de dados, cinemática e comportamentos.
- Bash: construção e configuração da base de dados.
- Python: interface interativa baseada em menus e controlo da simulação.
- QGIS: visualização de informação espacial e trajetórias.

## Estrutura do projeto

| Diretório/Ficheiro | Descrição |
|---|---|
| `src/bash/` | Scripts de construção e configuração |
| `src/sql/` | Modelo de dados e lógica de simulação |
| `src/python/` | Interface CLI interativa |
| `tests/sql/` | Testes à base de dados |
| `tests/python/` | Testes à aplicação Python |
| `qgis/` | Projeto de visualização espacial |
| `relatorio/` | Relatório e imagens |
| `prompt_set.txt` | Registo dos prompts relevantes |

## Instalação

A documentar durante o desenvolvimento.

## Utilização

A documentar durante o desenvolvimento.

## Estado de desenvolvimento

- [ ] Objetivo 1 — Modelo conceptual EA-EPE
- [ ] Objetivo 2 — Modelo relacional-estendido
- [ ] Objetivo 3 — Comportamento dos objetos móveis
- [ ] Objetivo 4 — Mobilidade e visualização de trajetórias
- [ ] Objetivo 5 — Limites cinemáticos
- [ ] Objetivo 6 — Perseguição
- [ ] Objetivo 7 — Perseguição e fuga

## Utilização de IA generativa

Os contributos das ferramentas de IA generativa serão documentados
no relatório e os prompts relevantes serão registados no ficheiro
`prompt_set.txt`.
