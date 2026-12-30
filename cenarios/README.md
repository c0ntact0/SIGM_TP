# Cenários

Cada ficheiro `.sql` nesta pasta é um cenário selecionável no CLI.
Os ficheiros são código SQL local de confiança, não dados enviados por terceiros.

O carregador inicia uma transação, bloqueia alterações concorrentes à configuração,
verifica que não existe uma simulação aberta, remove os terrenos anteriores,
executa o ficheiro e valida a cobertura retangular antes do COMMIT.

Para acrescentar um cenário, criar um ficheiro SQL que:
- reutilize ou crie os tipos de terreno pelo nome, sem distinguir maiúsculas de minúsculas (preservando os IDs);
- insira apenas os terrenos e configure as prioridades necessárias;
- use polígonos válidos com SRID 0, cuja união seja um retângulo sem lacunas;
- não contenha BEGIN, COMMIT, ROLLBACK ou comandos psql;
- não altere objetos, mobilidade, associações ou histórico.

As prioridades dos tipos utilizados são atualizadas pelos exemplos.
Os fatores de mobilidade não são definidos pelos cenários.

O cenário `05_objetivo4.sql` contém duas planícies, duas florestas,
duas montanhas e um rio, com sobreposição de terrenos. Para a demonstração
completa do objetivo 4, configurar pelo menos dois objetos móveis de tipos
distintos e fatores de mobilidade diferentes através do CLI.
