# SIGM — Trabalho Prático Final

ISEL · MEIM · Sistemas de Informação Geográfica e Multimédia · 2026/2027

Sistema de simulação de objetos móveis num espaço cartesiano bidimensional, com mobilidade dependente do terreno, perceção, perseguição e fuga. Objetivos base 1–7 implementados e validados pelo aluno.

[Relatório académico](relatorio/relatorio.md) · [Modelo EA-EPE](relatorio/images/modelo_EA_EPE.svg) · [Cenários](cenarios/README.md) · [Diagramas de estudo (HTML)](docs/index.html) · [Prompts relevantes](prompt_set.txt)

## Arquitetura

```mermaid
flowchart LR
  B[Bash: instalação e testes] --> D[(PostgreSQL / PostGIS)]
  P[Python: CLI e relógio] --> D
  D --> Q[QGIS: quatro vistas]
  D --> H[Histórico persistente]
```

O motor, a geometria e a integridade residem na base de dados. Python coordena os passos e a interação; QGIS não calcula a evolução. Bash automatiza a instalação e a validação.

## Instalação de raiz

Pré-requisitos: PostgreSQL com PostGIS instalado no servidor, cliente psql/createdb, Bash, Python 3 com venv e pip, QGIS. Para gerar a entrega: zip e unzip. O utilizador PostgreSQL deve poder criar a base e instalar as extensões necessárias. Configurar PGHOST, PGPORT, PGUSER e autenticação conforme o ambiente.

```bash
git clone https://github.com/c0ntact0/SIGM_TP.git
cd SIGM_TP
bash src/bash/criar_bd.sh
bash src/bash/run_tp.sh
```

A base de dados predefinida é sigm_tp e o utilizador PostgreSQL predefinido é postgres. O script de criação instala o modelo e carrega src/sql/12_ambiente_default.sql na mesma transação: cenário 05, dois tipos de objetos, cinco objetos, oito fatores de mobilidade e dois pares. Não cria simulações nem históricos. O script de arranque cria .venv se necessário e instala as dependências de requirements.txt automaticamente (a primeira instalação pode necessitar de Internet). O script de criação recusa bases existentes. Uma instalação nova já inclui todas as migrações; não as reaplicar. Para atualizar bases antigas, consultar src/sql/migrations/ por ordem e resolver previamente duplicados de nomes de tipos. A migração 008 exige que não existam nomes de terreno iguais ignorando maiúsculas.

## Utilização

1. Configuração: criar tipos de objetos, objetos, fatores de mobilidade e associações. Os perfis rápidos reutilizam o tipo existente. Cada objeto tem cor própria e pode ser presa ativa ou passiva.
2. Cenários: carregar um dos cinco ficheiros. O cenário 05 contém sete polígonos (duas planícies, duas florestas, duas montanhas e um rio). O carregamento substitui terrenos, atualiza prioridades e preserva objetos, associações, fatores e históricos.
3. Simulação: escolher grupos a excluir (Enter mantém todos), indicar o passo temporal (0.1 s por omissão), confirmar. Um par associado é indivisível.
4. Histórico: listar execuções, consultar o último estado de cada participante ou os objetos capturados.
5. Informações: consultar ligação e contagens de registos.

Comandos durante formulários: `\c` cancela, `\q` ou `\s` sai. Durante a simulação, Ctrl+C termina normalmente a execução. A opção «Terminar simulação ativa» permite fechar uma execução pendente após falha anormal; não é necessária durante a execução síncrona normal.

### Demonstração sugerida

| Tipo de terreno | Perseguidor | Presa |
|---|---:|---:|
| Planície | 1 | 1 |
| Floresta | 0.5 | 0.8 |
| Montanha | 0.3 | 0.5 |
| Rio | 0.2 | 0.4 |

O ambiente predefinido já inclui Gato → Rato (passivo), Raposa → Coelho (ativo) e um objeto Livre, com cores distintas. Executar separadamente o objeto livre, o par passivo e o par ativo. A captura depende das condições iniciais e da evolução, não tem prazo fixo.

### QGIS

No repositório de desenvolvimento, pode abrir-se qgis/SIGM_TP.qgz e ajustar a ligação à base sigm_tp. O ZIP académico não inclui esse projeto: criar um projeto vazio e adicionar as vistas public.v_objectos_moveis, public.v_trajectorias, public.v_espaco e public.v_terrenos (coluna geo, identificador id), seguindo as instruções do relatório. Usar espaço cartesiano sem CRS terrestre (SRID 0). Ordem superior para inferior: objetos, trajetórias, espaço, terrenos. Aplicar os estilos QML fornecidos; cor dos objetos e trajetórias pelo atributo cor, terrenos pelo tipo, desenho dos terrenos por prioridade crescente e ID decrescente. Atualização sugerida: 0.5 s para objetos/trajetórias e 1 s para espaço/terrenos, com recarregamento de dados.

As vistas apresentam a última execução e os terrenos atuais; não constituem reprodução histórica completa. Os segmentos de trajetória ligam amostras e podem não reproduzir todas as reflexões intermédias.

## Referência de estudo

### Modelo de dados

Sete entidades conceptuais e nove relações. A figura original é um polígono imutável centrado na origem; CINEMATICA e CINEMATICA_HIST armazenam pontos, não polígonos redundantes.

| Relação | Chave e papel |
|---|---|
| tipo_terreno | id; nome único sem distinção de capitalização; prioridade |
| terreno | id; FK tipo; polígono |
| tipo_objecto_movel | id; limites, perceção e cruzeiro |
| objecto_movel | id; FK tipo; figura, cor, presa_activa |
| cinematica | id_objecto PK/FK; estado atual obrigatório 1:1 |
| simulacao | id; início, fim, dt, espaço |
| cinematica_hist | (id_objecto,id_simulacao,num_passo); estado histórico |
| mobilidade_terreno | (id_tipo_terreno,id_tipo_objecto); fator M:N |
| perseguir | id_perseguidor PK, id_alvo UK; boosts; associação unária opcional 1:1 |

A classificação é 1:N; a cinemática é obrigatória 1:1; o histórico é dependente da cinemática e da simulação. Não há autoperseguição nem acumulação de papéis. Os tipos compostos t_vector(x,y), t_velocidade(linear,angular), t_aceleracao(linear,angular) e o enum t_estado evitam duplicação estrutural. Unidades: metros, segundos, radianos (CLI apresenta parâmetros angulares em graus).

### Cinemática e limites

Norma de um vetor: $\|v\|=\sqrt{v_x^2+v_y^2}$. O vetor unitário é $v/\|v\|$ quando a norma não é nula. Euler explícito:

$$p_{n+1}=p_n+v_n\Delta t$$
$$\theta_{n+1}=\theta_n+\omega_n\Delta t$$
$$v_{n+1}=v_n+a_n\Delta t,\quad \omega_{n+1}=\omega_n+\alpha_n\Delta t$$

A orientação é normalizada para [0,2π). Os vetores são limitados pela magnitude, preservando a direção; os escalares angulares são saturados. A aceleração armazenada é o comando limitado, não necessariamente a derivada efetiva após saturação. A figura é transformada por ST_Rotate e ST_Translate.

### Mobilidade

ST_Covers determina os terrenos que contêm a posição inicial do passo. Prevalece a prioridade maior e, em empate, o ID menor. Sem fator definido, f=1. A aceleração linear pretendida é multiplicada por f e limitada ao máximo absoluto. O limite local de velocidade e o cruzeiro usam:

$$g(f)=\begin{cases}0&f=0\\(1+f)/2&0<f<1\\1&f\ge1\end{cases}$$

A capacidade angular não é escalada. A multiplicação não é cumulativa entre passos. Para f=0.01, a aceleração linear fica em 1% do comando (antes de saturação) e o limite de velocidade em 50.5%. Uma região com f=0 pode imobilizar um objeto. A unicidade por lower(nome) e o UPSERT dos cenários preservam os IDs e fatores mesmo com diferenças de capitalização.

### Perceção e estados

A distância é medida entre centros. O campo visual usa alcance e metade da abertura total; o desvio angular é normalizado com atan2(sin(delta),cos(delta)). A proximidade é omnidirecional. Perceção = visão OU proximidade; não há oclusão por obstáculos.

| Condição | Estado |
|---|---|
| Perseguidor perceciona o alvo | perseguicao |
| Presa ativa perceciona o perseguidor | fuga |
| Restantes casos (incluindo presa passiva) | vaguear |

A perda de contacto não elimina a associação. No vaguear, o comando linear aproxima a velocidade de cruzeiro orientada segundo a figura. A aceleração angular aleatória amortecida usa amplitude $A=\alpha_{max}\min(1,0.7\sqrt{0.1/\Delta t})$ e $k=\min(0.5,1/\Delta t)$; o comando é a saturação de $A U-k\omega$, com U uniforme em [-1,1]. Nos estados dirigidos, o boost define a aceleração linear na direção do alvo ou no sentido oposto ao perseguidor. O controlo angular acompanha a velocidade efetiva, considerando a distância de travagem angular discreta $d\ge\omega^2/(2\alpha_{max})+|\omega|\Delta t$.

### Fronteiras, captura e tempo

O raio envolvente é a maior distância da figura original à origem. O centro fica dentro do retângulo reduzido pelo raio; reflexões conservam o deslocamento excedente e ajustam as componentes cinemáticas. A captura usa o primeiro contacto entre os círculos do par associado, incluindo segmentos refletidos. Para movimento relativo linear, resolve-se $\|r+ut\|^2=(R_1+R_2)^2$. Ambos ficam inativos; não são eliminados da base. A execução continua enquanto houver participantes ativos, salvo término manual.

Inicialização aleatória sem sobreposição, passo zero com velocidade/aceleração nulas. Todos os candidatos são calculados antes de atualizar estados; cada passo e histórico são atómicos. O tempo simulado é num_passo × dt, independente do relógio real. A captura dentro do passo conserva o estado de contacto, mas o instante histórico corresponde à grelha discreta. Uma nova execução não apaga o histórico anterior. A cadência Python é aproximada: espera max(0,dt−tempo de processamento), sem saltar passos.

### Organização do SQL

| Ficheiros em src/sql | Responsabilidade |
|---|---|
| 00–03 | extensão, tipos, operadores e modelo |
| 04_* | integridade, espaço, proteção da configuração |
| 05_* | cinemática e limites |
| 06_mobilidade | terreno e fatores |
| 07_percepcao | visão e proximidade |
| 08_comportamentos | decisão e comandos |
| 09_* | reflexões e captura contínua |
| 10_* | inicialização, evolução e gestão |
| 11_vistas | representação QGIS |

### Consultas úteis

Estados históricos da última simulação:

```sql
SELECT o.nome,h.estado,count(*) AS registos
FROM cinematica_hist h JOIN objecto_movel o ON o.id=h.id_objecto
WHERE h.id_simulacao=(SELECT max(id) FROM simulacao)
GROUP BY o.nome,h.estado ORDER BY o.nome,h.estado;
```

Último estado por participante (substituir 1 pelo ID pretendido):

```sql
SELECT DISTINCT ON (h.id_objecto)
    h.id_objecto,h.num_passo,h.instante,h.estado,h.activo,
    ST_AsText(h.g_posicao) AS posicao
FROM cinematica_hist h WHERE h.id_simulacao=1
ORDER BY h.id_objecto,h.num_passo DESC;
```

## Validação (repositório de desenvolvimento)

Os ficheiros de teste e o script validar_bd.sh não fazem parte do ZIP de entrega. Os comandos seguintes destinam-se ao repositório completo.

```bash
.venv/bin/python -m unittest discover -s tests/python -p "test_*.py" -v
PGUSER=postgres bash src/bash/validar_bd.sh sigm_tp_validacao_final
```

Resultado validado pelo aluno: 64 testes Python e validação global SQL (21 ficheiros SQL e teste de concorrência), instalação de raiz, cenário objetivo 4 e integração QGIS. O script de validação instala o modelo com --vazio, sem os dados predefinidos. Usar um nome novo com prefixo sigm_tp_validacao em cada execução. A base de teste é conservada; não a usar como base de demonstração.

| Objetivo | Evidência |
|---|---|
| 1 | Diagrama EA-EPE |
| 2 | Nove relações, tipos, restrições |
| 3 | Motor de evolução e vaguear |
| 4 | Cinco cenários, fatores e trajetórias QGIS |
| 5 | Limites lineares e angulares |
| 6 | Perseguição de presa passiva |
| 7 | Perseguição e fuga de presa ativa |

Limitações assumidas: sem oclusão, sem reprodução histórica integral de cenários, sem garantia de tempo real, sem medição de desempenho. O modelo é académico, não um simulador físico de terreno.

## Preparação da entrega

Depois de atualizar e rever relatorio/relatorio.pdf, executar:

```bash
bash entrega.sh
```

O script cria SIGM_14_ft.zip na raiz, com código, dados iniciais, cenários, estilos QML, relatório, prompts e página de estudo. Não inclui README.md, entrega.sh, qgis/SIGM_TP.qgz, tests/, validar_bd.sh, .venv, .git, caches ou ficheiros ZIP anteriores. O PDF deve ser regenerado antes da entrega se o Markdown tiver sido alterado; a verificação de datas é apenas uma proteção auxiliar. O arquivo é verificado antes de substituir uma entrega anterior. Os testes permanecem no repositório, para a discussão.

## Estrutura e IA generativa

src/bash: instalação e testes; src/sql: motor; src/python: CLI; tests: validação; cenarios: exemplos; qgis: projeto e estilos; relatorio: documentação académica; docs: apoio visual de estudo.

O ChatGPT apoiou a modelação, discussão matemática, implementação e testes. As decisões e resultados foram validados pelo aluno. O ficheiro prompt_set.txt conserva uma seleção de instruções efetivamente utilizadas.
