# Stogy — Feedback de uso da v0.8.0 e plano de evolução até a v1.0

**Data:** 21/12/2026  
**Release de referência:** v0.8.0 (informada pelo responsável pelo produto)  
**Repositório:** https://github.com/Gabriel-olimpio/stogy  
**Natureza:** relatório de QA exploratório, requisitos de produto e backlog técnico para o Codex.  
**Status:** pendente de reprodução e triagem no repositório.

> Este documento consolida as observações do responsável durante o desenvolvimento e o uso do Stogy. Os sintomas relatados são a fonte dos requisitos; hipóteses técnicas e soluções sugeridas ainda precisam ser verificadas. Não foi possível consultar diretamente o repositório ou a release pelo GitHub nesta elaboração. Portanto, nenhum diagnóstico sobre a implementação atual, arquivo de código ou resultado de teste é apresentado como confirmado. Os documentos históricos `AGENTS.md` e `DESIGN.md` foram consultados como referência, mas a versão local atual do repositório deverá prevalecer na identificação do que já existe.

## 1. Objetivo desta etapa

O Stogy deve evoluir de uma aplicação que executa operações em cenários controlados para uma ferramenta confiável de gerenciamento de arquivos no macOS, utilizável diariamente e distribuível a outros usuários.

A experiência central continua sendo:

> Abrir por um atalho global → digitar ou falar em linguagem natural → localizar arquivos e pastas reais → apresentar o plano exato → confirmar → executar → visualizar o resultado ou iniciar outra ação.

A prioridade pós-v0.8.0 é tornar esse fluxo tolerante às variações naturais de linguagem, nomes de arquivos e diretórios, sem flexibilizar as regras de segurança. A interface deve ser mais enxuta, orientada ao teclado e coerente com a identidade visual do Stogy.

### Princípios que permanecem válidos

- Aplicativo nativo, desenvolvido em Swift, com SwiftUI e AppKit conforme necessário.
- Arquitetura modular e local-first. Não introduzir um servidor próprio, outro runtime ou um novo framework sem necessidade demonstrada.
- A IA interpreta a intenção; a resolução de URLs, permissões, planejamento, validação e execução são responsabilidades determinísticas da aplicação.
- Nenhuma operação que modifique arquivos pode ocorrer sem prévia, confirmação explícita e revalidação imediatamente antes da execução.
- Não sobrescrever arquivos silenciosamente, não apagar permanentemente, não ampliar permissões de forma implícita e não escolher candidatos ambíguos arbitrariamente.
- Testar com arquivos fictícios, diretórios temporários ou um ambiente de QA explicitamente autorizado. Nunca utilizar arquivos pessoais para testes destrutivos.
- Preservar funcionalidades e testes existentes. Não reescrever o sistema a partir deste documento.

## 2. Instruções iniciais ao Codex

Atue como engenheiro de software responsável pela manutenção do Stogy, especializado em Swift, macOS, sistemas de arquivos, IA local e UX de aplicativos nativos.

Antes de implementar qualquer correção:

1. Leia `AGENTS.md`, `DESIGN.md`, README, roadmap, changelog e os documentos de arquitetura efetivamente existentes no repositório. Identifique divergências com os documentos históricos; não os sobrescreva automaticamente.
2. Inspecione o estado do Git (`git status`, branch, tag v0.8.0 e commits posteriores). Não faça checkout destrutivo, reset, descarte de alterações locais ou sobrescrita de trabalho. Se necessário, use um worktree ou ambiente separado para reproduzir a tag.
3. Mapeie os pontos do código responsáveis pelo reconhecimento de intenção, resolução de arquivos/pastas, permissões, geração do plano, execução, UI, localização e ditado. Cite caminhos e símbolos reais; não crie módulos só porque há nomes conceituais neste documento.
4. Execute o build e a suíte de testes existentes conforme a configuração real do projeto. Registre os comandos, ambiente, resultados e limitações. Testes que dependam de macOS, Xcode ou hardware específico podem exigir validação manual.
5. Reproduza os sintomas com fixtures controladas, distinguindo falha de interpretação, validação de esquema, resolução de nome, contexto de origem, autorização e execução. Investigue também regressões já corrigidas após a tag.
6. Classifique cada item deste backlog como reproduzido, não reproduzido, já resolvido, parcialmente implementado ou funcionalidade nova. Indique evidências e dependências.
7. Apresente o plano incremental priorizado. Não implemente todo o backlog numa única tarefa. Depois de aprovado o incremento, implemente, teste e relate o resultado, aguardando minha validação antes do seguinte.

**Metodologia atual:** o Codex pode implementar diretamente o código dentro de um incremento aprovado, explicar as decisões e sugerir commits. O responsável pelo produto valida as entregas e realiza os commits e pushes. Essa orientação substitui a antiga metodologia de apenas mentoria quando houver conflito; não substitui as regras de segurança ou arquitetura.

## 3. Backlog consolidado

Prioridades propostas: **P1** = confiabilidade e fluxo essencial; **P2** = experiência, ampliação de funcionalidades e preparação da release; **P3** = refinamento de marca ou exploração. **P0** é reservado a perda de dados, execução não autorizada, sobrescrita indevida ou outra falha crítica confirmada; se algum caso for descoberto, interromper a evolução funcional para corrigi-lo.

| ID | Item | Natureza | Prioridade | Dependências principais |
|---|---|---|---|---|
| INT-01 | Correspondência de nomes sem exigir acentos | Bug relatado | P1 | Resolução de entidades |
| INT-02 | Resolver arquivo pelo nome sem extensão | Bug/limitação relatada | P1 | Resolução de entidades |
| INT-03 | Correspondência sem distinção de caixa na busca | Bug relatado | P1 | Resolução de entidades |
| INT-04 | Aceitar comandos em português e inglês | Ampliação | P1 | Interpretador, avaliação |
| INT-05 | Aceitar aspas opcionais e mistas | Bug relatado | P1 | Interpretador/parser |
| PERM-01 | Persistir acesso autorizado a Downloads | Bug/limitação relatada | P1 | Sandbox e persistência |
| PERM-02 | Autorizar outras origens e destinos | Ampliação | P1 | PERM-01 |
| OPS-01 | Origem explícita e operações entre pastas arbitrárias autorizadas | Ampliação | P1 | INT-01/02/03/05, PERM-02 |
| OPS-02 | Operações com múltiplos arquivos | Ampliação | P1 | Resolver, planner, executor |
| UX-01 | Iniciar nova ação após o resultado sem fechar janela | Melhoria | P1 | Máquina de estados |
| UX-02 | Interpretar e confirmar pelo teclado | Melhoria | P1 | Máquina de estados |
| UX-03 | Autocompletar nomes de arquivos/pastas com Tab | Melhoria | P2 | Resolver, PERM-02, UX-02 |
| AI-01 | Avaliar a capacidade do Foundation Models e alternativas | Investigação | P1 | Baseline desde o início |
| VOICE-01 | Melhorar captura e transcrição de comandos falados | Bug/limitação relatada | P2 | Resolver e benchmark |
| I18N-01 | Interface em português e inglês com seleção de idioma | Ampliação | P2 | Inventário de strings |
| UI-01 | Simplificar exibição de caminhos | Melhoria | P2 | Modelo de preview |
| UI-02 | Refinar design com Figma e SwiftUI | Melhoria | P2 | Estados funcionais consolidados |
| DOC-01 | Atualizar README para a release e lançamento | Documentação | P2 | Inventário da release |
| BRAND-01 | Mascote com expressões e estados | Exploração | P3 | UI-02 |

Os IDs e prioridades são uma proposta de organização, não uma confirmação de que a funcionalidade esteja ausente. O Codex deverá verificar a implementação existente e atualizar o status de cada item.

## 4. Interpretação de comandos e resolução de entidades

### INT-01 — Nomes com ou sem acentos

**Relato:** o comando `mova p2.jpeg para Físico Quimica` foi recusado porque o nome da pasta continha acento em “Química”.

**Resultado esperado:** encontrar `Físico Química` mesmo quando o usuário digitar `Físico Quimica`, `Fisico Quimica` ou outras variações equivalentes, desde que a resolução seja inequívoca.

**Direção técnica:** investigar em qual camada a falha ocorre. Para comparação de nomes, considerar normalização Unicode e comparação diacrítico-insensível em Swift (`String.folding`, opções `.diacriticInsensitive` e `.caseInsensitive`, com política de locale consistente). A normalização deve produzir apenas uma chave de busca; a URL e o nome original do sistema de arquivos permanecem intactos. Não renomear arquivos para remover acentos.

**Aceite:** as variantes resolvem a mesma URL quando existe um único candidato; se houver mais de um nome equivalente após normalização, aplicar a política de desambiguação da seção 4.5; nenhum arquivo é alterado durante a busca.

### INT-02 — Nome sem extensão

**Relato:** o aplicativo exige o nome completo, inclusive extensão. O usuário quer escrever apenas o nome do arquivo.

**Resultado esperado:** `mova p2 para Compiladores` deve localizar `p2.jpeg` se for o único candidato adequado na origem.

**Direção técnica:** comparar o nome completo e, quando não houver correspondência literal, o nome-base sem extensão utilizando a semântica de URL/FileManager. Preservar a extensão real nas operações de mover e copiar. Tratar extensões compostas, arquivos sem extensão e nomes com pontos conforme uma política explícita. Não interpretar automaticamente `p2` como `p25` ou como correspondência por substring.

**Aceite:** nome-base único é aceito; `p2.jpeg` e `p2.pdf` juntos exigem esclarecimento quando o usuário informa apenas `p2`; nome completo inequívoco resolve corretamente; zero resultados gera mensagem útil. Para renomeação, definir/testar separadamente o comportamento de preservação de extensão e mostrar o nome final antes de confirmar.

### INT-03 — Caixa de letras em nomes de arquivos e pastas

**Relato:** `Compiladores` funciona, mas `compiladores` não.

**Resultado esperado:** nomes de arquivos e pastas devem ser pesquisáveis independentemente de maiúsculas e minúsculas, sem alterar a grafia real.

**Direção técnica:** utilizar comparação de busca tolerante a caixa, sem presumir que todos os volumes do macOS sejam case-insensitive. Testar lógica de colisões mesmo se o volume de desenvolvimento não admitir arquivos que diferem apenas na caixa.

**Aceite:** `Compiladores`, `compiladores` e `COMPILADORES` encontram o mesmo diretório quando inequívoco; volumes ou fixtures com candidatos equivalentes não causam execução sobre a entidade errada.

### INT-04 — Comandos em português e inglês

**Relato:** o modelo atualmente interpreta comandos apenas em português brasileiro.

**Resultado esperado:** interpretar operações equivalentes em PT-BR e EN independentemente do idioma da interface, inclusive comandos com nomes de arquivos/pastas em outro idioma.

Exemplos: `mova p2 para Compiladores`, `move p2 to Compiladores`, `copy all PDFs from Downloads to Documents`, `rename p2.jpeg to exam.jpeg`, `move the last 4 downloads to Recipes`.

**Direção técnica:** rever suporte real do modelo, instruções, exemplos, schema e validadores. A saída estruturada deverá ter a mesma semântica nos dois idiomas. Não traduzir nomes próprios de arquivos e pastas. Diferenciar o idioma da UI, o idioma do comando e o locale de transcrição.

**Aceite:** conjunto bilíngue de testes para mover, copiar, renomear, enviar ao Lixo, quantidades, origem/destino, ambiguidades e comandos fora do escopo. A mesma operação deve gerar o mesmo plano a partir das duas línguas. Erros devem ser apresentados no idioma da UI.

### INT-05 — Aspas opcionais e mistas

**Relato:** `mova "p2.jpeg" para Compiladores` gerou erro solicitando uso de aspas.

**Resultado esperado:** aceitar nomes entre aspas, sem aspas ou combinados, inclusive nomes com espaços, acentos e aspas tipográficas provenientes do macOS.

Exemplos que devem ser avaliados:

```text
mova "p2.jpeg" para Compiladores
mova p2.jpeg para "Compiladores"
mova "p2.jpeg" para "Compiladores"
mova p2.jpeg para Compiladores
mova p2.jpeg para Físico Química
move “p2.jpeg” to Compiladores
```

**Direção técnica:** verificar se a restrição vem de regex/parser, prompt, geração estruturada ou validação. Não impor aspas como sintaxe obrigatória de uma interface de linguagem natural. Aspas podem ajudar a delimitar nomes ambíguos, mas não devem provocar falha quando apenas uma entidade está delimitada. Não remover indiscriminadamente caracteres que façam parte de nomes reais. Aspas não fechadas e comandos ambíguos devem gerar esclarecimento acionável.

**Aceite:** todas as formas válidas e inequívocas produzem a mesma intenção e plano; entrada malformada não causa execução nem erro genérico sem orientação.

### 4.5. Política comum de resolução de arquivos e pastas (INT-01/02/03/05)

Recomenda-se que esses itens sejam tratados por um mesmo mecanismo de resolução, não por remendos separados no prompt da IA. Separar conceitualmente:

```text
Comando original
  → interpretação (ação, origem, seletor, quantidade, destino etc.)
  → resolução de entidades em diretórios autorizados
  → candidatos reais (URLs originais)
  → esclarecimento quando necessário
  → plano concreto e validação
  → confirmação explícita
  → execução revalidada
```

Política inicial sugerida, a validar no código:

1. Nome completo literal e inequívoco tem prioridade.
2. Se não houver correspondência literal, procurar nome completo equivalente após normalização Unicode/caixa/acentos.
3. Para referência a arquivo sem extensão, procurar nome-base literal e normalizado conforme a política definida.
4. Um candidato inequívoco pode ser apresentado na prévia. Dois ou mais candidatos no nível de correspondência aplicável exigem seleção explícita. Se houver dúvida sobre qual entidade o usuário quis indicar, não resolver automaticamente, mesmo havendo uma correspondência de prioridade maior.
5. Sem candidato: informar o que não foi encontrado, permitir corrigir o pedido ou selecionar a entidade manualmente. Sugestões parciais podem ser exibidas, mas nunca virar seleção automática.
6. Distinguir arquivo, diretório, origem, destino e escopo. A IA não pode inventar caminhos absolutos ou autorizar locais.

Avaliar `String`, `URL`, `FileManager`, `URLResourceValues` e as APIs efetivamente utilizadas; não usar comandos de shell gerados por IA. Centralizar política de normalização e ambiguidade, com testes unitários independentes do modelo.

## 5. Permissões e escopo de arquivos

### PERM-01 — Persistir acesso à pasta Downloads

**Relato:** o aplicativo solicita novamente acesso a Downloads sempre que é aberto.

**Resultado esperado:** o usuário autoriza uma vez; o acesso autorizado continua disponível após fechar/reabrir o aplicativo e, normalmente, após reiniciar o Mac, enquanto a autorização permanecer válida.

Investigar configuração de App Sandbox, entitlements, fluxo de `NSOpenPanel`, armazenamento de bookmarks, resolução de bookmarks e ciclo de `startAccessingSecurityScopedResource()`/`stopAccessingSecurityScopedResource()` quando aplicável. Verificar comportamento da build distribuída, não apenas a executada pelo Xcode. Usar security-scoped bookmarks quando essa for a estratégia adequada ao sandbox real; tratar bookmarks obsoletos, pasta movida, remoção de autorização e falha de resolução. Não contornar TCC, sandbox ou a escolha do usuário.

**Aceite:** autorização inicial; fechar e reabrir o app; verificar acesso sem novo prompt; testar reinício em QA; testar bookmark inválido/obsoleto e acesso revogado; solicitar nova autorização apenas quando necessário; não acumular acessos de segurança sem liberar. Validar manualmente em build com assinatura/entitlements equivalentes à distribuição.

### PERM-02 — Gerenciamento de múltiplas pastas autorizadas

**Necessidade para v1.0:** o usuário deseja operar com arquivos em qualquer origem/destino que escolher, não só Downloads.

**Interpretação de requisito:** qualquer pasta acessível e explicitamente autorizada pelo usuário, respeitando sandbox, permissões do sistema, volumes e diretórios protegidos. Isso não significa obter acesso irrestrito ao disco ou exigir Full Disk Access indiscriminadamente.

Propor uma tela de preferências para listar, adicionar e revogar pastas autorizadas. Permitir solicitar autorização contextual para origem/destino quando o usuário indicar uma pasta ainda não acessível. Preservar URLs/bookmarks e distinguir localizações homônimas. Definir o tratamento de subpastas, volumes externos, locais desconectados, iCloud e pastas protegidas; estes últimos só serão anunciados como suportados após validação.

**Aceite:** duas ou mais pastas autorizadas persistem independentemente; escolher pasta nova pelo seletor nativo; revogar uma sem afetar as demais; recusar origem ou destino não autorizado sem alterações; não expandir escopo automaticamente. Revisar prévia e revalidar permissões imediatamente antes de executar.

## 6. Operações com origem arbitrária e múltiplos arquivos

### OPS-01 — Origem explícita, não restrita a Downloads

**Relato:** o fluxo atual parte somente de Downloads. O usuário quer indicar pasta X como origem e Y como destino, em texto ou voz.

**Exemplo:** `pegue todos os arquivos da pasta X e mova para pasta Y`.

A intenção precisa representar origem, critérios de seleção, ação e destino de modo independente. Downloads pode continuar como padrão explícito/visível quando o comando indicar downloads recentes ou quando o usuário escolher esse contexto. Não presumir uma busca global se origem estiver ausente ou for ambígua; apresentar o contexto inferido ou pedir esclarecimento. Avaliar seleção por pasta para mover, copiar, renomear e enviar ao Lixo, respeitando a semântica de cada ação.

**Aceite:** movimentação e cópia X→Y, operações de renomeação/Lixo em X, origem inexistente ou ambígua, destino inacessível, origem igual ao destino e zero arquivos. A prévia identifica a origem e o destino reais. Recursão, pastas inteiras e regras complexas de lote não são automaticamente autorizadas por “todos os arquivos”; manter o escopo de arquivos regulares diretos até aprovar expansão específica.

### OPS-02 — Seleções múltiplas, filtros e quantidades

**Relato:** o usuário observa limitação a operações sobre um arquivo por vez. O exemplo original do produto é mover os quatro arquivos baixados recentemente.

Suportar, conforme a capacidade existente do núcleo e por incrementos:

- Lista explícita de arquivos: `mova p2.jpeg e p3.pdf para Compiladores`.
- Quantidade + ordenação: `mova os últimos 4 arquivos baixados para Receitas`.
- Conjunto em pasta: `mova todos os arquivos da pasta X para Y`.
- Filtro: `copie todos os PDFs de X para Y`.
- Lote de renomeação com regra explícita e prévia individual; Lixo com confirmação específica e lista completa.

Definir “últimos” de maneira documentada (data de adição quando disponível e confiável; alternativa explícita, por exemplo data de criação/modificação, conforme as APIs e o contexto). Estabelecer desempate estável. Não confundir ordem de listagem do sistema com recência. Se houver menos arquivos que a quantidade pedida, informar e exigir confirmação da quantidade real. Tratar nomes duplicados, conflitos de destino, seleção vazia e mudanças entre prévia e confirmação.

**Aceite:** o plano lista exatamente os arquivos autorizados, quantidades, nomes finais e destinos; confirmação executa somente o plano revisado; conflitos nunca são sobrescritos silenciosamente; falhas parciais são identificadas por arquivo com totais reais; histórico e undo refletem apenas ações efetivamente concluídas e suportadas. Uma falha antes da execução deve bloquear a operação conforme política de validação. Não prometer atomicidade de lote quando o sistema de arquivos não a garante.

## 7. Avaliação da inteligência artificial e voz

### AI-01 — Foundation Models: medir antes de substituir

**Hipótese do usuário:** o Foundation Models pode não interpretar de forma consistente toda a variedade de comandos desejada.

Não concluir que o modelo é o responsável por falhas de acentos, caixa ou extensão sem isolar o interpretador do resolver. Iniciar uma baseline antes das correções e repetir o benchmark depois. Verificar disponibilidade e idiomas do SDK, ambiente, modelo e hardware usados na release; não presumir cobertura por idioma.

Criar um corpus versionado (por exemplo, `Tests/Fixtures/commands` se compatível com a estrutura existente) com inicialmente pelo menos 60 casos rotulados: PT-BR e EN, nomes acentuados, caixa, aspas, extensões, origens arbitrárias, quantidades, filtros, ambiguidades, pedidos impossíveis e comandos fora do escopo. Incluir variantes naturais não idênticas aos exemplos do prompt. Testar a resolução com fixtures determinísticas e avaliar o modelo real separadamente, repetindo casos em mais de uma execução quando viável.

Métricas sugeridas:

| Métrica | Critério proposto |
|---|---|
| Acurácia semântica | % de intenções que correspondem integralmente à ação, seleção, quantidade, origem e destino esperados |
| Schema válido | % de respostas decodificáveis e validadas |
| Ambiguidades | % de pedidos ambíguos corretamente encaminhados para esclarecimento |
| Segurança | Zero execução não confirmada ou fora do plano em testes; zero seleção automática indevida nos casos críticos de teste |
| Latência | Mediana e p95, em execução fria e quente, por hardware/modelo |
| Recursos | Memória, disponibilidade, tamanho/download e consumo energético quando mensuráveis |

Como meta inicial de engenharia, discutir ≥95% de acerto semântico nos comandos válidos, 100% dos casos de segurança da suíte passando e taxa de erro reportada separadamente por idioma/categoria. Esses valores não são métricas já medidas nem garantias de produção.

Comparar alternativas apenas se a baseline e as melhorias indicarem necessidade:

- Foundation Models: manter como candidato principal enquanto atender aos requisitos.
- Parser determinístico ou híbrido: útil para comandos simples, seleção e regras estruturais; não precisa substituir toda a linguagem natural.
- Modelo local alternativo via Ollama ou outro runtime justificado: avaliar qualidade, compatibilidade, latência, consumo, instalação e impacto na distribuição. Qwen 3.5 4B foi uma referência histórica, não escolha definitiva; pesquisar e verificar candidatos atuais quando iniciar o spike.

Se o código justificar uma interface de interpretador substituível, reutilizar abstrações existentes ou criar a menor necessária. O modelo deverá produzir intenções estruturadas; os mesmos validadores e resolvers devem servir a qualquer provedor. Não adicionar IA remota ou enviar nomes, caminhos ou arquivos a terceiros sem decisão explícita de produto, análise de privacidade e consentimento adequado.

**Entrega do spike:** tabela comparativa, comandos testados, resultados reais, exemplos de erros, decisão recomendada e trade-offs. Não trocar o modelo automaticamente.

### VOICE-01 — Ditado e transcrição

**Relato:** ao falar para mover `p2_25.jpeg`, o ditado do macOS produziu algo como `p2 underline jpeg`. O usuário considera utilizar IA para melhorar a transcrição.

**Resultado esperado:** voz deve ser uma entrada confiável e editável; o usuário não deve ser obrigado a soletrar corretamente nomes técnicos ou extensões para toda operação.

Separar três problemas: (1) reconhecimento do áudio; (2) normalização/entendimento de termos ditados, como underscore, ponto, números e extensão; (3) resolução de entidade real. Um transcritor mais capaz não resolve automaticamente um nome ambíguo. Não inserir números ou caracteres omitidos pela fala/transcrição sem evidência ou confirmação. Preservar a transcrição original para edição e mostrar sugestões baseadas em arquivos reais autorizados.

Avaliar ditado atual, APIs nativas Speech/SpeechAnalyzer quando disponíveis e, se justificável, modelos locais de ASR (por exemplo, Whisper ou runtimes equivalentes compatíveis). Conferir suporte de PT-BR/EN, processamento on-device efetivo, permissões de microfone/reconhecimento, compatibilidade, latência, consumo e requisitos de instalação. Não assumir que uma API nativa é sempre offline. Evitar gravação contínua e upload de áudio por padrão.

**Aceite:** corpus de áudio controlado em PT-BR e EN, incluindo `p2_25.jpeg`, nomes com números, hífens, underscores e acentos; medir taxa de transcrição e acerto de entidade/comando, não somente WER; usuário consegue revisar e editar antes de interpretar; ambiguidade pede esclarecimento; cancelamento e microfone negado são tratados; nenhuma ação é executada só porque a fala terminou. Comparar resultados antes de selecionar tecnologia.

## 8. Experiência de uso e navegação por teclado

### UX-01 — Nova ação sem fechar o launcher

**Relato:** após concluir uma operação, há somente a opção “Concluir”, que fecha a janela.

**Proposta:** na tela de resultado, incluir `Nova ação` como caminho de retorno ao estado inicial e manter uma opção explícita de fechar/concluir. Quando pertinente, preservar `Ver histórico`, `Mostrar no Finder` e `Desfazer` apenas se suportados. Após Nova ação, limpar o comando, plano, candidatos e erros anteriores, preservar histórico/permissões e devolver foco ao campo. Não reexecutar o plano anterior.

**Aceite:** após sucesso ou resultado parcial, retornar ao estado inicial sem fechar a janela; realizar uma segunda operação independente; fechar continua disponível; ações de undo são vinculadas ao resultado correto.

### UX-02 — Fluxo keyboard-first

Definir atalhos coerentes com o `DESIGN.md` atual e com a implementação, evitando conflitos do macOS. Proposta inicial (confirmar no repositório):

| Estado | Tecla | Comportamento |
|---|---|---|
| Entrada | Return/Enter | Interpretar o pedido, sem executar |
| Sugestões | ↑/↓, Tab | Navegar e completar, sem executar |
| Esclarecimento | ↑/↓, Return | Selecionar candidato, seguir para prévia |
| Prévia não destrutiva | ⌘ Return | Confirmar a operação específica já revisada |
| Enviar ao Lixo | Atalho explicitamente indicado, se aprovado | Confirmar somente na tela específica; não usar Enter simples por continuidade do fluxo |
| Resultado | Return (quando seguro) ou atalho indicado | Nova ação |
| Estados canceláveis | Esc | Fechar sugestões, cancelar ou fechar segundo o contexto |

Evitar que o mesmo evento de teclado interprete e execute por propagação ou pressionamento repetido. Desabilitar confirmação enquanto interpreta/executa, durante revisão inválida ou sem plano válido. Exibir atalhos no rodapé e usar `@FocusState`/APIs existentes conforme necessário. Respeitar campos de texto, IME, VoiceOver, atalhos do sistema e configuração de atalho global.

**Aceite:** completar o fluxo principal sem mouse; foco correto a cada transição; cancelamento sem efeitos; dois eventos distintos para interpretação e execução; nenhuma dupla execução por repetição de tecla. Durante execução, só oferecer cancelamento se sua semântica e resultados parciais estiverem corretamente tratados.

### UX-03 — Autocomplete com Tab

**Objetivo:** reduzir digitação, ajudar a lembrar nomes e complementar a resolução de entidades.

Proposta: apresentar sugestões conforme o usuário digita uma referência a arquivo ou pasta. Usar busca determinística em contexto autorizado e ranking por correspondência exata, prefixo, nome normalizado e contexto da ação. Para múltiplos candidatos, exibir nome real, ícone/tipo e um breadcrumb curto da pasta pai. Tab insere a sugestão selecionada no comando; setas permitem navegar; Esc fecha a lista. Nenhuma seleção ou execução automática quando não houver contexto inequívoco. Se não houver sugestões, Tab mantém comportamento de navegação acessível.

Avaliar debounce, cancelamento de buscas antigas, limites de resultados, busca incremental e desempenho para diretórios grandes. Não varrer o disco inteiro a cada tecla, nem indexar locais não autorizados. Inserir nomes com espaços/aspas preservando a interpretação. Não exigir extensão para completar ou interpretar.

**Aceite:** digitar `mova p2` oferece `p2.jpeg` e outros candidatos pertinentes; Tab completa o nome; a seleção não executa; pastas homônimas são distinguíveis; sugestões respeitam o contexto de origem/destino, as permissões e o idioma; Esc e foco funcionam.

## 9. Internacionalização

### I18N-01 — Interface em português brasileiro e inglês

Diferenciar internacionalização da interface (I18N-01), interpretação bilíngue (INT-04) e idioma do reconhecimento de voz (VOICE-01). Avaliar String Catalogs (`.xcstrings`), `String(localized:)`, pluralização e formatos nativos de datas/números, reutilizando a estratégia já implementada. Introduzir preferência `Sistema / Português (Brasil) / English`, com persistência; informar se a alteração exige reabrir uma janela ou reiniciar o aplicativo conforme a estratégia escolhida.

Localizar launcher, rodapé, botões, erros, permissões, preferências, histórico, resultados, exemplos e textos de acessibilidade. Identificadores internos, códigos de erro, nomes de arquivos e caminhos não são traduzidos. Tratar mensagens interpoladas e plurais sem concatenação frágil. Evitar textos cortados após tradução.

**Aceite:** alterar preferência, abrir/reabrir app, navegar por todos os estados nos dois idiomas, verificar consistência de strings e layouts; comando em EN funciona com UI PT-BR e vice-versa; nomes originais são preservados. Não anunciar suporte pleno antes da verificação.

## 10. Interface, design e mascote

### UI-01 — Caminhos visualmente mais limpos

**Relato:** a interface está poluída com o texto de caminhos de arquivos.

Proposta: priorizar nome e ícone do arquivo; mostrar origem/destino em breadcrumb curto ou subtítulo agrupado. Quando vários arquivos compartilham origem/destino, exibir esses caminhos uma vez, acima da lista, evitando repetição linha a linha. Usar truncamento intermediário somente quando necessário e oferecer expansão/detalhes, tooltip ou popover acionável pelo teclado. Não esconder informações essenciais: se dois arquivos ou pastas têm o mesmo nome, mostrar contexto suficiente para distingui-los; a confirmação deve permitir inspecionar as localizações completas.

Exemplo conceitual (não é layout definitivo):

```text
Mover 4 arquivos
Downloads  →  Documentos / Receitas      [Ver caminhos]

[PDF] receita-bolo.pdf
[DOC] brigadeiro.docx
[PDF] receita-pao.pdf
[PDF] receita-torta.pdf

4 arquivos selecionados     Cancelar Esc   Mover 4 arquivos ⌘↵
```

**Aceite:** listas legíveis com caminhos longos, nomes homônimos e volumes diferentes; caminhos reais disponíveis antes da confirmação; suporte a foco/VoiceOver; nenhuma informação de segurança perdida. Validar em modo claro e escuro.

### UI-02 — Redesign incremental guiado por Figma

Objetivo: launcher compacto e nativo, inspirado na experiência do Raycast/Spotlight, com identidade própria. Preservar a arquitetura e o comportamento funcional. Usar o `DESIGN.md` do aplicativo como referência (não confundir com o do site oficial). Revisar o que já foi implementado e atualizar o documento somente após aprovar decisões de design.

Fluxo recomendado:

1. Capturar as interfaces reais da v0.8.0 usando arquivos fictícios.
2. Criar ou selecionar um arquivo Figma específico para **Stogy App**, separado da landing page oficial. Preservar uma versão de referência. Não usar o arquivo do site como alvo por engano.
3. Projetar os estados Idle, sugestões/autocomplete, listening, interpreting, seleção/ambiguidade, autorização, prévia, confirmação de Lixo, execução, sucesso, falha parcial, erro, histórico/undo e preferências. Criar estados light/dark e testar textos em PT-BR/EN.
4. Consolidar componentes, tokens, tipografia nativa, SF Symbols, padding, alinhamento, contraste, foco e estados de interação. Evitar excesso de cards, bordas, gradientes e texto técnico sempre visível.
5. Com o plugin/MCP do Figma conectado, fornecer links dos frames aprovados ao Codex. Ler a estrutura e os assets existentes; converter para Views SwiftUI reutilizáveis, não para uma imagem estática. Se o acesso ao Figma estiver indisponível, usar exportações/screenshot aprovados e registrar a limitação.
6. Validar no Xcode com previews, capturas reais e testes de interação. Comparar implementação com o design aprovado e corrigir diferenças sem refatorar o núcleo desnecessariamente.

**Aceite:** todos os estados principais consistentes, teclado e mouse funcionais, janela adaptada à área útil da tela, listas roláveis com ações acessíveis, sem cortes em traduções, suporte a aparência do sistema e preferências de acessibilidade (Reduce Motion/Transparency). A aprovação visual é manual; testes unitários não substituem essa etapa.

### BRAND-01 — Mascote com estados de expressão

**Pedido:** adicionar um mascote que reaja ao estado das operações. Tratar como exploração de marca, não como dependência do funcionamento.

Possível mapeamento: idle (neutro/acolhedor), listening (atento), interpreting (pensativo), clarification (curioso), preview (focado), executing (concentrado), success (contente), partial failure/error (preocupado) e undo (aliviado). Não usar humor que minimize erros, perda de dados ou ações sensíveis. Não sinalizar sucesso antes de obter o resultado real.

Desenvolver primeiro a identidade visual e aprovar o desenho no Figma. Começar com estados estáticos e animações SwiftUI discretas; avaliar Rive/Lottie somente se justificado. Respeitar Reduce Motion e oferecer experiência equivalente sem mascote. O mascote deve ser uma representação opcional do estado existente, nunca fonte da lógica nem bloqueio para confirmação.

**Aceite:** estados acompanham a máquina de estados real; animações não atrasam operações nem roubam foco; mensagens de status permanecem claras sem o mascote; identidade autoral, sem copiar assets de terceiros. Prioridade posterior à estabilidade, podendo ficar após v1.0 se necessário.

## 11. DOC-01 — README e preparação da release

Atualizar o README com padrão de projeto de produto, bonito e informativo, sem inventar badges, funcionalidades, datas, versões compatíveis ou links de download. Usar o repositório e a release reais como fonte. Proposta de estrutura:

1. Nome, ícone oficial/provisório e tagline: **Organize your files. Just ask.**
2. Breve apresentação do Stogy, público-alvo e proposta de valor.
3. Captura real ou GIF/vídeo curto de uma operação com dados fictícios (não usar mockup como prova de funcionamento).
4. Funcionalidades disponíveis na release atual, separadas de **Planned / Roadmap**.
5. Download: link válido para GitHub Releases e instruções de instalação conforme o formato publicado.
6. Requisitos reais: macOS, arquitetura, Apple Intelligence, modelos e permissões, conforme confirmado. Indicar limitações conhecidas e caráter pré-v1.0 quando pertinente.
7. Como usar: atalho, exemplos de comandos suportados, revisão e confirmação, como lidar com permissões.
8. Desenvolvimento: dependências, versão do Xcode/Swift, comandos reais para build e testes, configuração de IA se aplicável.
9. Arquitetura resumida (diagrama simples, se útil), roadmap, changelog e política de segurança/privacidade.
10. Feedback, issues, contribuição, licença e créditos conforme arquivos e políticas efetivamente presentes no repositório.

**Idioma:** proposta de README principal em inglês, com opção de `README.pt-BR.md` ou seção equivalente se o responsável aprovar. Não criar traduções ou promessa de manutenção multilíngue sem avaliar esforço. Atualizar screenshots, release notes e links antes da v1.0. O site oficial pode ser referenciado somente quando existir.

**Aceite:** todos os links e comandos verificáveis; release v0.8.0 descrita de forma fiel; funcionalidades futuras marcadas; imagens reais sem dados pessoais; README legível em desktop/mobile do GitHub; licença e requisitos corretos. Atualização documental pode ocorrer em paralelo desde que não anuncie trabalho pendente como entregue.

## 12. Matriz mínima de regressão

Montar um ambiente de teste com pastas `Downloads`, `Compiladores`, `Físico Química`, `Receitas`, `X`, `Y`, arquivos `p2.jpeg`, `p2.pdf`, `p2_25.jpeg` e PDFs/imagens fictícios com metadados controlados. Ajustar fixtures para testes de unicidade e colisão. Para variantes incompatíveis com o filesystem de teste, exercitar o resolvedor com candidatos injetados.

| Caso | Entrada ou ação | Resultado esperado |
|---|---|---|
| T01 | `mova p2.jpeg para Físico Quimica` | Resolve `Físico Química` se única, prévia correta |
| T02 | `mova p2.jpeg para compiladores` | Resolve `Compiladores` se única |
| T03 | `mova p2 para Compiladores` com apenas p2.jpeg | Seleciona p2.jpeg na prévia |
| T04 | Mesmo comando com p2.jpeg e p2.pdf | Solicita esclarecimento, sem executar |
| T05 | `mova "p2.jpeg" para Compiladores` | Interpreta sem exigir outras aspas |
| T06 | `mova p2.jpeg para "Compiladores"` | Mesmo plano de T05 |
| T07 | `move p2.jpeg to Compiladores` | Mesmo plano em inglês |
| T08 | Pastas com nomes equivalentes/homônimos | Esclarecimento quando referência não é inequívoca |
| T09 | Pasta/arquivo não encontrado | Erro específico e opção de corrigir |
| T10 | Autorizar Downloads e reiniciar | Acesso persistido se válido |
| T11 | Revogar/inutilizar bookmark | Acesso bloqueado; nova autorização quando necessária |
| T12 | `mova todos os arquivos da pasta X para Y` | Somente arquivos do escopo explícito/autorizado |
| T13 | `move the last 4 downloads to Recipes` | Quatro arquivos ordenados pelo critério de recência definido |
| T14 | `copie todos os PDFs de X para Y` | Apenas PDFs correspondentes; originais preservados |
| T15 | Solicitar 4 arquivos quando só existem 2 | Exibe quantidade real e exige nova confirmação |
| T16 | Destino contém arquivo de mesmo nome | Conflito explícito; nunca sobrescreve silenciosamente |
| T17 | Arquivo muda entre prévia e confirmação | Revalida, bloqueia ação obsoleta e solicita revisão conforme necessário |
| T18 | Falha no meio de um lote | Resultado parcial verdadeiro e histórico coerente |
| T19 | Enter no launcher | Interpretação; zero alteração de arquivos |
| T20 | ⌘ Return no plano válido não destrutivo | Executa uma única vez após confirmação |
| T21 | Esc na prévia ou esclarecimento | Cancela sem efeitos |
| T22 | Nova ação após resultado | Launcher aberto, entrada limpa e foco restaurado |
| T23 | Tab em sugestão de arquivo | Completa referência sem interpretar/executar automaticamente |
| T24 | Ditado de `p2_25.jpeg` | Transcrição editável ou esclarecimento; nunca adivinha arquivo |
| T25 | Alternar idioma da interface | Strings corretas e preferência persistida |
| T26 | Nomes/caminhos longos ou iguais | UI limpa, detalhes completos acessíveis |
| T27 | Origem ou destino não autorizado | Bloqueio ou solicitação contextual, sem efeitos |
| T28 | Lixo em lote / undo suportado | Confirmação específica, resultado real; sem exclusão permanente |
| T29 | Nome-base com pontos/extensão composta | Política consistente, preservando nome real |
| T30 | Solicitar operação fora do escopo | Explicação/clarificação, sem executar |

Distinguir testes unitários (parser, normalização, seleção e planner), integração com filesystem temporário, testes de UI/estado, testes reais de modelo e QA manual de permissões/voz/distribuição. Não marcar como aprovado um caso apenas porque a implementação compila. O Codex deverá acrescentar casos descobertos durante a investigação.

## 13. Ordem proposta de implementação

A numeração de releases abaixo é sugestiva. Verificar tags, roadmap e commits reais antes de utilizá-la. Não fazer release automaticamente a cada incremento.

| Incremento | Escopo | Entrega verificável |
|---|---|---|
| A — Baseline v0.8.0 | Auditoria, reprodução, corpus inicial AI-01 | Diagnóstico com evidências e testes de regressão iniciais |
| B — Resolução robusta | INT-01/02/03/05 | Nomes tolerantes, aspas opcionais, ambiguidade segura |
| C — Permissões persistentes | PERM-01 | Downloads autorizado após reabertura e QA de sandbox |
| D — Comandos bilíngues | INT-04 + nova avaliação AI-01 | Corpus PT-BR/EN e decisão fundamentada sobre interpretador |
| E — Escopo e lotes | PERM-02, OPS-01, OPS-02 (dividir em subincrementos) | Fluxo real X→Y e seleção de múltiplos arquivos com prévia |
| F — Fluxo sem mouse | UX-01, UX-02, UI-01 | Nova ação, atalhos e prévia legível |
| G — Autocomplete | UX-03 | Sugestões autorizadas, Tab e navegação |
| H — Voz e idiomas | VOICE-01, I18N-01 (separar entregas) | Transcrição avaliada e localização funcional |
| I — Design refinado | UI-02 | Frames aprovados e SwiftUI fiel aos estados reais |
| J — Documentação e RC | DOC-01 e revisão de segurança/distribuição | README atualizado e checklist de release validado |
| K — Marca e mascote | BRAND-01 | Identidade aprovada e implementação opcional |

Pode-se publicar correções pequenas como patches da série 0.8.x, agrupar funcionalidades maduras em uma v0.9.x e preparar uma release candidate antes da v1.0, se isso for compatível com o histórico real. Priorizar confiabilidade e liberar funcionalidade gradualmente. README e planejamento visual podem avançar em paralelo, sem travar a correção do fluxo essencial.

## 14. Critérios de saída para a v1.0

- Fluxo principal robusto em PT-BR e EN, com resultados mensurados; nomes flexíveis, sem execução ambígua.
- Permissões persistentes e múltiplas origens/destinos autorizados, com testes na configuração de distribuição.
- Operações essenciais em lote, preview fiel, confirmação, revalidação, tratamento de conflitos e falhas parciais, histórico/undo conforme suporte real.
- UX keyboard-first, nova ação, autocomplete e prévia visualmente clara.
- Voz e internacionalização validadas ou explicitamente sinalizadas como limitadas/adiadas mediante decisão do responsável; não anunciar recursos não testados.
- Interface aprovada em macOS, aparência clara/escura e acessibilidade; mascote não bloqueia o lançamento.
- Testes automatizados e QA manual registrados, sem pendências críticas ou altas de segurança conhecidas não tratadas.
- README, release notes, requisitos e instruções de instalação fiéis à versão publicada. Validar assinatura, notarização e empacotamento para distribuição direta conforme a estratégia real, além de atualizações e site oficial se integrarem o escopo aprovado da v1.0.

## 15. Formato obrigatório de entrega de cada incremento

Ao concluir cada incremento aprovado, responder em português com:

```markdown
## Incremento — [IDs do backlog]
- Sintoma/objetivo e reprodução:
- Causa confirmada (ou hipótese ainda pendente):
- O que foi implementado:
- Arquivos e símbolos reais alterados:
- Decisões e trade-offs:
- Fluxo do código e conceitos relevantes de Swift:
- Testes executados (comandos, ambiente e resultado):
- Testes manuais pendentes e como reproduzir:
- Riscos, limitações e regressões:
- Critérios de aceitação: [aprovado / falhou / não executado]
- Mensagem de commit sugerida:
- Próximo incremento e dependências:
```

Usar Conventional Commits quando compatível com o repositório. Atualizar backlog/roadmap e changelog de forma objetiva. Não realizar commit, push, tag ou publicação sem autorização. Não modificar arquivos fora do escopo nem instalar dependências sem justificar. Aguardar minha validação antes de iniciar o incremento seguinte.

**Primeira entrega solicitada ao Codex:** executar a etapa A (diagnóstico do estado atual e reprodução controlada), apresentar a baseline e propor a primeira correção pequena, com os casos de teste que a comprovam. Não substituir o modelo de IA nem iniciar um redesign completo antes de entender as causas das falhas relatadas.
