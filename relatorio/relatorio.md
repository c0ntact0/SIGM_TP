---
title: Trabalho Prático
subtitle: |
  Sistemas de Informação Geográfica e Multimédia (SIGM)  
  Mestrado em Engenharia Informática e Multimédia (MEIM)  
  Grupo SIGM_14
author: 
  - "48054 Rui Loureiro"
include-before:
  - '`\newpage{}`{=latex}'
lang: pt-PT

export_on_save:
  pandoc: true

output:
  pdf_document:
    toc: true
    toc_depth: 2
    latex_engine: xelatex

header-includes:
  - |
    \usepackage{fvextra}
    \DefineVerbatimEnvironment{verbatim}{Verbatim}{
      breaklines=true,
      breakanywhere=true,
      breaknonspaceingroup=true
    }
    \DefineVerbatimEnvironment{Highlighting}{Verbatim}{
      commandchars=\\\{\},
      breaklines=true,
      breakanywhere=true,
      breaknonspaceingroup=true
    }

papersize: a4
geometry: margin=2.5cm
fontsize: 11pt
---

\newpage{}

# Modelo conceptual EA-EPE

O sistema representa um espaço bidimensional no qual objetos móveis interagem com terrenos e rios, e desenvolvem comportamentos de perseguição e fuga. O modelo conceptual (Figura 1) segue a notação Entidade-Associação estendida com pictogramas espaciais (EA-EPE), apresentada nos materiais da unidade curricular, em particular em *Modelo Conceptual para Informação Espacial* (b06, pp. 6–7 e 15).

![Modelo conceptual EA-EPE.](images/modelo_EA_EPE.svg){width=100%}

## Modelação espacial e mobilidade

Cada terreno (TERRENO) pertence a um tipo (TIPO_TERRENO), através da associação CLASSIFICAR_TERRENO. O nome do tipo é único; o terreno pode ainda possuir um nome individual, de preenchimento opcional. Os rios são representados como terrenos do tipo Rio, uma vez que partilham a representação poligonal e o mecanismo de influência sobre a mobilidade, sem atributos específicos de hidrografia neste modelo (e.g. corrente). A associação M:N de mobilidade (MOBILIDADE_TERRENO) entre tipos de terreno (TIPO_TERRENO) e tipos de objeto móvel (TIPO_OBJECTO_MOVEL) regista fatores de mobilidade não negativos (`factor_mobilidade`). Na ausência de um fator específico, considera-se o valor unitário. A prioridade (`prioridade`) dos tipos de terreno permite resolver sobreposições, incluindo as que envolvem rios, prevalecendo o efeito do tipo prioritário. O espaço de cada simulação (SIMULACAO) é um retângulo configurável (`g_espaco`), cuja geometria deve coincidir com a união dos terrenos. Um terreno base com sobreposições prioritárias facilita a cobertura integral. São disponibilizados cinco cenários, incluindo um cenário de demonstração do objetivo 4 com duas planícies, duas florestas, duas montanhas e um rio. Os nomes dos tipos de terreno são únicos sem distinção entre maiúsculas e minúsculas, preservando os fatores ao carregar cenários.

Cada objeto móvel (OBJECTO_MOVEL) possui, através da associação CLASSIFICAR_OBJECTO, um tipo (TIPO_OBJECTO_MOVEL) que define os limites de velocidade e aceleração lineares (`velocidade_max`, `aceleracao_max`) e angulares (`velocidade_angular_max`, `aceleracao_angular_max`), assim como as suas capacidades de perceção (`distancia_visao`, `angulo_visao`, `distancia_proximidade`) e os parâmetros de vaguear (`aceleracao_vaguear`, `velocidade_vaguear`), não negativos e limitados pelos máximos lineares correspondentes. A figura original do objeto móvel (`g_figura`) é um polígono triangular, centrado na origem e orientado segundo o semieixo positivo de X. A figura permanece imutável, sendo a representação em cada instante obtida por rotação e translação. A cor individual (`cor`) permite distinguir os objetos na visualização.

## Cinemática e histórico

A associação obrigatória 1:1 (POSSUI_CINEMATICA) entre o objeto móvel (OBJECTO_MOVEL) e a sua cinemática (CINEMATICA) garante que cada objeto possui um estado cinemático atual, caracterizado pela posição (`g_posicao`), orientação, velocidade, aceleração e estado comportamental (`estado`), além do indicador `activo` de participação na execução. A velocidade e a aceleração são atributos compostos, com componentes linear (x, y) e angular. A posição é um ponto correspondente ao centroide da figura geométrica. Os limites máximos das magnitudes lineares e angulares da velocidade e da aceleração são definidos no tipo de objeto móvel (TIPO_OBJECTO_MOVEL).

O histórico cinemático (CINEMATICA_HIST) é uma entidade fraca dependente da cinemática (CINEMATICA), através da associação REGISTAR_HISTORICO, e associado à simulação (SIMULACAO) através de PERTENCER. É identificado pelos identificadores de CINEMATICA e SIMULACAO e pela chave parcial `num_passo`, correspondente ao número de ordem da iteração. Cada execução (SIMULACAO) possui identificador, início e fim reais, passo temporal e geometria poligonal (`g_espaco`). O instante (`instante`) é um atributo não-chave. Cada ocorrência conserva o estado cinemático do objeto num instante, incluindo o comportamento e o indicador activo do objeto. Os pictogramas pontuais de CINEMATICA e CINEMATICA_HIST representam posições individuais, não a forma do objeto. As trajetórias e as figuras históricas podem ser derivadas da sequência temporal de posições e orientações, evitando armazenar geometrias redundantes.

## Comportamentos e perceção

A associação unária de perseguição (PERSEGUIR), sobre a entidade OBJECTO_MOVEL, identifica o perseguidor e o alvo, com participação opcional e cardinalidade 1:1, e regista os parâmetros boost de perseguição (`boost_perseguicao`) e de fuga (`boost_fuga`). Não são admitidas autoperseguições nem a acumulação simultânea dos dois papéis por um objeto. O atributo `presa_activa` do objeto móvel (OBJECTO_MOVEL) distingue o alvo passivo (objetivo 6), que não reage ao perseguidor, do alvo ativo (objetivo 7), que pode fugir.

Como extensão comportamental, foram definidos três estados: VAGUEAR, PERSEGUIR e FUGIR. A perceção combina um campo visual direcional, definido por alcance e abertura angular, com uma deteção omnidirecional por proximidade. A deteção do alvo desencadeia a perseguição; a deteção do perseguidor desencadeia a fuga apenas no caso de uma presa ativa. A perda de contacto permite regressar ao estado VAGUEAR sem eliminar a associação. No estado VAGUEAR, o objeto aproxima a velocidade vetorial de uma velocidade de cruzeiro na direção da orientação atual. A aceleração angular inclui uma componente aleatória amortecida, permitindo mudanças espontâneas de direção. O motor inicializa posições e orientações aleatórias, sem sobreposição dos círculos envolventes nem colocação em terrenos de mobilidade nula, com velocidades e acelerações inicialmente nulas. O raio envolvente é derivado da distância máxima da figura original à origem. A reflexão considera esse raio, garantindo a contenção da figura completa. A captura ocorre quando a distância entre centroides não excede a soma dos raios: ambos os objetos tornam-se inativos, conservando a associação e o último estado histórico. A execução termina por decisão do utilizador ou ausência de objetos ativos. 

# Modelo relacional-estendido

A transformação do EA-EPE origina nove relações. As associações de classificação 1:N (CLASSIFICAR_TERRENO e CLASSIFICAR_OBJECTO) são representadas por chaves estrangeiras obrigatórias; a associação M:N (MOBILIDADE_TERRENO) por uma relação com chave composta; e a associação unária de perseguição (PERSEGUIR) por uma relação com duas chaves candidatas. As relações do objeto móvel (OBJECTO_MOVEL) e da cinemática (CINEMATICA) permanecem separadas, com chave primária partilhada, distinguindo a figura original do estado dinâmico. A existência obrigatória da cinemática requer uma restrição adicional. O histórico cinemático (CINEMATICA_HIST) utiliza a chave composta (id_objecto, id_simulacao, num_passo).

- **TIPO_TERRENO**([id]{.underline}, nome, prioridade)
- **TERRENO**([id]{.underline}, nome, g_terreno, id_tipo_terreno)
- **TIPO_OBJECTO_MOVEL**([id]{.underline}, nome, velocidade_max, aceleracao_max, velocidade_angular_max, aceleracao_angular_max, distancia_visao, angulo_visao, distancia_proximidade, aceleracao_vaguear, velocidade_vaguear)
- **OBJECTO_MOVEL**([id]{.underline}, nome, g_figura, cor, presa_activa, id_tipo_objecto)
- **CINEMATICA**([id_objecto]{.underline}, g_posicao, orientacao, velocidade, aceleracao, estado, activo)
- **SIMULACAO**([id]{.underline}, inicio, fim, passo_temporal, g_espaco)
- **CINEMATICA_HIST**([id_objecto]{.underline}, [id_simulacao]{.underline}, [num_passo]{.underline}, instante, g_posicao, orientacao, velocidade, aceleracao, estado, activo)
- **MOBILIDADE_TERRENO**([id_tipo_terreno]{.underline}, [id_tipo_objecto]{.underline}, factor_mobilidade)
- **PERSEGUIR**([id_perseguidor]{.underline}, id_alvo, boost_perseguicao, boost_fuga)

As geometrias são bidimensionais, com SRID 0, num espaço cartesiano virtual com unidades convencionadas em metros. Terrenos (incluindo rios), espaços de simulação e figuras originais são polígonos; as posições atuais e históricas são pontos. Seguindo a Aula Prática 4, são utilizados os tipos compostos t_vector(x, y), t_velocidade(linear, angular) e t_aceleracao(linear, angular), com componentes escalares double precision, e um tipo enumerado `t_estado`, cujos valores `vaguear`, `perseguicao` e `fuga` correspondem, respetivamente, aos estados comportamentais VAGUEAR, PERSEGUIR e FUGIR.. O número de ordem histórico é um bigint não negativo, comum aos objetos atualizados na mesma iteração. O instante é um double precision em segundos desde o início da simulação, independente do tempo real de processamento. O passo temporal é fixo e configurável por execução (100 ms como referência inicial, sem impor um mínimo adicional); para um passo constante, o instante é calculado pelo produto do número de ordem pelo passo temporal, evitando a acumulação sucessiva de erros de arredondamento. Os cálculos cinemáticos utilizam segundos e radianos. O refresh do QGIS é independente do passo temporal, preferencialmente um múltiplo inteiro deste em execução sincronizada com o tempo real; não garante sincronização efetiva. O histórico distingue execuções, sem conservar automaticamente versões dos parâmetros do cenário.

O fator de mobilidade ($f$, atributo `factor_mobilidade` da associação MOBILIDADE_TERRENO) influencia a aceleração linear e o limite local de velocidade, exercendo uma influência mais acentuada sobre a primeira. A aceleração linear pretendida é multiplicada diretamente pelo fator de mobilidade, enquanto o limite local de velocidade é multiplicado pelo fator efetivo:

$$
f_v(f)=
\begin{cases}
0, & f=0\\
0.5+0.5f, & 0<f<1\\
1, & f\geq 1
\end{cases}
$$

Os limites absolutos do tipo de objeto prevalecem sempre. A aplicação ao limite local de velocidade evita a multiplicação cumulativa da velocidade. Em caso de empate de prioridade, seleciona-se o terreno com menor identificador. A velocidade de cruzeiro é reduzida pelo mesmo fator utilizado no limite local de velocidade, sem exceder o valor nominal; a aceleração nominal de vaguear é modulada pelo fator de mobilidade.

A extensão comportamental do modelo inclui operadores definidos pelo utilizador para a soma e subtração de vetores, multiplicação por escalar e divisão por escalar, suportados por funções SQL ou PL/pgSQL. As funções de norma, normalização, produto escalar, limitação da magnitude e cálculo do vetor entre dois pontos permitem expressar diretamente as operações cinemáticas, de perceção, perseguição e fuga. A normalização do vetor nulo e a divisão por zero exigem tratamento explícito.

As restrições declarativas asseguram as chaves, referências, domínios e validade das geometrias. As restrições dependentes de outras relações, incluindo os limites cinemáticos, a exclusividade dos papéis de perseguição e a existência obrigatória da cinemática, são verificadas por triggers. Um índice único parcial impede execuções ativas simultâneas; os limites espaciais e o passo temporal são imutáveis por execução, e a configuração dos terrenos, tipos, objetos, mobilidade e associações de perseguição permanece inalterada durante uma execução activa. O motor valida a cobertura antes de iniciar a execução.

# Motor de simulação

O motor é implementado em PostgreSQL/PostGIS, com funções SQL e PL/pgSQL. A interface de controlo é constituída por `iniciar_simulacao`, `avancar_simulacao`, `estado_simulacao` e `terminar_simulacao`. A inicialização distribui os objetos selecionados (livres ou pares indivisíveis) aleatoriamente por ordem decrescente do raio envolvente, com um máximo de 10 000 tentativas por objeto, e regista o passo zero. Se não for possível encontrar uma posição admissível, a inicialização falha sem conservar uma execução parcial.

## Evolução e captura

A integração utiliza o método de Euler explícito: a posição e a orientação evoluem a partir da velocidade inicial, enquanto a velocidade evolui a partir da aceleração. O comportamento é determinado pela perceção e pelos papéis de perseguição, aplicando-se a mobilidade do terreno na posição inicial do passo e os limites cinemáticos. Na perseguição e na fuga, a orientação aproxima-se da direção da velocidade efetiva, com controlo da travagem angular. Todos os estados candidatos são calculados antes de qualquer atualização da cinemática, evitando a dependência da ordem de processamento dos objetos.

O espaço admissível para o centroide de cada objeto é reduzido pelo respetivo raio envolvente. Nas fronteiras, a reflexão conserva o deslocamento excedente e ajusta as componentes cinemáticas e a orientação, admitindo reflexões múltiplas. A captura é determinada pelo primeiro contacto entre os círculos envolventes de um par associado, considerando o movimento relativo ao longo dos segmentos de trajetória, incluindo reflexões. Assim, um contacto ocorrido entre dois passos não depende apenas das posições finais. Os estados dos dois objetos são calculados no instante do contacto e marcados como inativos.

## Execução e validação

Cada passo atualiza a cinemática (CINEMATICA) e regista o histórico (CINEMATICA_HIST) atomicamente. O instante histórico corresponde ao passo temporal discreto, mesmo quando a captura ocorre no seu interior. Os objetos capturados conservam o último estado, sem novos registos nos passos seguintes. O término manual preserva os estados existentes; o automático ocorre quando não restam objetos ativos. A consulta do estado utiliza o último registo histórico de cada objeto, permitindo consultar execuções anteriores. A interface Python controla a cadência aproximada em tempo real, sem omitir passos, e permite terminar a execução com Ctrl+C. Uma opção de encerramento permite recuperar uma execução deixada aberta após uma interrupção anormal.

A validação abrangeu as operações cinemáticas, mobilidade, perceção, comportamentos, reflexões, captura contínua, inicialização e término. O teste integrado executou com sucesso 100 passos de 0,1 s, num espaço de 100 × 70 m com dois tipos de terreno e três objetos, verificando a evolução, contenção espacial, coerência temporal e histórica e término manual. Foram também realizados testes SQL e de concorrência. A validação integrada não constitui uma medição de desempenho em tempo real.

# Interface e validação final

A instalação automatizada cria a base sigm_tp com o cenário do objetivo 4, cinco objetos, oito fatores de mobilidade e dois pares associados. O arranque prepara o ambiente virtual Python e as dependências. De modo geral, o CLI permite:

- **1. Configuração**: configurar tipos de terreno, tipos de objetos móveis, objetos móveis, fatores de mobilidade e associações de perseguição;
- **2. Cenários**: consultar os componentes do cenário atual e carregar cenários;
- **3. Simulação**: iniciar uma simulação (e escolher participantes), consultar o estado da simulação (depois de terminada), terminar uma simulação ativa (devido a quebra inesperada);
- **4. Histórico**: consultar históricos;
- **5. Informações da base de dados**: consultar informação sobre a base de dados, como a ligação e o número de registos.

Os cenários são carregados atomicamente, preservando os objetos e fatores de mobilidade. O QGIS consulta quatro vistas: espaço (`v_espaco`), terrenos (`v_terrenos`), objetos ativos (`v_objectos_moveis`) e trajetórias da última execução (`v_trajectorias`). As figuras são obtidas por rotação e translação da geometria original; as trajetórias ligam as posições históricas ordenadas. A atualização periódica das camadas é independente do motor.

A instalação de raiz e a integração com QGIS foram validadas, incluindo mobilidade em terrenos sobrepostos, vaguear, perseguição de presa passiva e fuga de presa ativa, seleção de participantes e conservação do histórico. A captura e o encerramento automático foram também observados. Num ensaio qualitativo com fator de mobilidade 0,01 na montanha, a orientação variou mais rapidamente do que a direção do deslocamento, de acordo com a redução da aceleração linear sem redução da capacidade angular. Esta limitação do modelo comportamental foi identificada em condições extremas de mobilidade, não tendo sido introduzidas medidas corretivas por não corresponder aos fatores de mobilidade previstos nos cenários de demonstração.

# Instalação e utilização

## Instalação do ambiente

Pré-requisitos: PostgreSQL em execução, PostGIS instalado no servidor, clientes `psql` e `createdb`, Bash, Python 3 com venv e pip, e QGIS. O utilizador PostgreSQL deve ter permissões para criar bases de dados e instalar PostGIS. Por omissão, os scripts utilizam o utilizador postgres; se necessário, definir PGUSER, PGHOST e PGPORT e configurar a autenticação local.

Descomprimir SIGM_14_tF.zip, abrir um terminal na pasta que contém src/ e executar:

```bash
bash src/bash/criar_bd.sh
bash src/bash/run_tp.sh
```

O primeiro comando cria sigm_tp, instala o modelo e o motor e carrega o cenário 05, os tipos, objetos, fatores e associações predefinidos. Deve ser executado apenas uma vez: não elimina nem reutiliza uma base existente. O segundo cria .venv se necessário, instala as dependências de requirements.txt (pode necessitar de Internet) e inicia o CLI. Nas utilizações seguintes, executar apenas run_tp.sh. Aceitar sigm_tp e postgres nos pedidos de ligação, ou indicar as credenciais adequadas ao servidor.

## Configuração do QGIS

Criar um projeto vazio, sem SRC (sistema cartesiano não terrestre). No gestor de fontes de dados PostgreSQL, criar uma ligação à base sigm_tp, indicando o servidor (localhost se local), porta (5432 se predefinida) e credenciais. Ligar e adicionar as quatro vistas do esquema public, utilizando a coluna geométrica geo e o identificador único id. Se necessário, indicar manualmente o tipo de geometria e SRID 0; não atribuir um SRC geográfico.

A tabela indica a ordem das camadas no painel, de cima para baixo, e o estilo a carregar a partir da pasta qgis/styles/.

| Vista | Geometria | Ficheiro QML | Atualização |
|:---|:---|:---|---:|
| v_objectos_moveis | Polygon | v_objetos_moveis.qml | 500 ms |
| v_trajectorias | LineString | v_trajetorias.qml | 500 ms |
| v_espaco | Polygon | v_espaco.qml | 1000 ms |
| v_terrenos | Polygon | v_terrenos.qml | 1000 ms |

Em cada camada, abrir Propriedades, selecionar Estilo → Carregar estilo, escolher o QML correspondente e aplicar todas as categorias. Confirmar a atualização automática no modo Reload Data (recarregar dados) com os intervalos da tabela. Nos terrenos, confirmar a ordem de desenho por prioridade crescente e id decrescente. Ajustar a extensão do mapa à camada de terrenos (100 × 70 m no cenário inicial). Antes da primeira simulação, apenas os terrenos têm representação; as restantes vistas são preenchidas pelo motor. Guardar o projeto QGIS localmente, se pretendido.

## Execução da simulação

No CLI, selecionar 3 — Simulação, seguido de 1 — Iniciar simulação. Indicar os números dos grupos a excluir, separados por vírgulas (Enter mantém todos), aceitar o passo temporal de 0,1 s ou introduzir outro valor positivo e confirmar. Os pares são indivisíveis. Observar o movimento no QGIS; Ctrl+C termina a execução, preservando o histórico. Se todos os participantes forem capturados, a simulação termina automaticamente. A opção 3 do submenu de simulação permite encerrar uma execução deixada aberta após uma falha anormal.

Para demonstrar os comportamentos separadamente, executar o objeto Livre (vaguear e mobilidade), o par Gato–Rato (presa passiva) e o par Raposa–Coelho (presa ativa), excluindo os restantes grupos em cada execução. O menu 4 — Histórico permite consultar simulações, resultados e capturas; o menu 2 — Cenários permite mudar o terreno e o menu 1 — Configuração permite alterar os dados. Não é necessária configuração manual para a primeira execução.

Devido à natureza do modelo, para que os perseguidores Gato e Raposa tenham características distintas ao nível dos parâmetros definidos pelo tipo de objeto móvel (TIPO_OBJECTO_MOVEL), devem ser criados tipos distintos para cada um deles. Por omissão, ambos pertencem ao tipo *Perseguidor*. O mesmo se aplica às presas Rato e Coelho, que pertencem ao tipo *Presa*.

# Utilização de IA generativa

O ChatGPT foi utilizado como ferramenta de apoio à discussão da arquitetura, identificação de entidades, atributos e associações, análise de alternativas de modelação e elaboração do diagrama EA-EPE. As decisões conceptuais foram discutidas e validadas pelo aluno, com recurso ao enunciado e aos materiais da unidade curricular. O apoio incluiu também a transformação relacional-estendida, a seleção de tipos e a discussão das restrições de integridade. O apoio estendeu-se à implementação das funções SQL, à integração do motor e à elaboração dos testes, cujos resultados foram validados pelo aluno no PostgreSQL. Os prompts relevantes são selecionados no ficheiro `prompt_set.txt`.
