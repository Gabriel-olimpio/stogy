# Stogy — Design System & UI Specification

> Documento complementar ao [AGENTS.md](AGENTS.md). Define a direção visual e a experiência do aplicativo. A primeira versão do launcher está prevista para a v0.3 no [ROADMAP.md](ROADMAP.md).

## 1. Direção de produto

Stogy é um organizador de arquivos nativo para macOS, local-first e orientado a comandos. Referências de interação: Raycast e Spotlight. Criar identidade própria; não copiar logotipo, assets ou telas de terceiros. O usuário abre por um atalho global configurável, digita ou fala, revisa um plano concreto, confirma e recebe o resultado. Não é um chatbot: evitar balões de conversa, navegação pesada e explicações longas no fluxo principal.

Princípios: keyboard-first; uma tarefa por estado; informação relevante antes de decoração; segurança visível; aparência nativa; consistência entre estados; acessibilidade; feedback imediato. Nenhuma animação deve bloquear o trabalho ou autorizar uma operação.

## 2. Layout e tokens iniciais

Valores em pontos (pt), propostos para prototipação, não exigências de pixel perfect. Ajustar no Xcode com a janela real e VoiceOver.

| Token | Valor inicial |
|---|---|
| Largura do painel | 640 pt; reduzir conforme área útil da tela |
| Altura | conteúdo variável; aproximadamente 300–480 pt; máximo sugerido 520 pt ou área útil da tela |
| Raio externo | 16 pt |
| Raio de linha/botão | 8 pt |
| Padding principal | 16 pt |
| Espaçamentos | 4, 8, 12, 16, 24 pt |
| Campo de comando | 56 pt de altura mínima |
| Linha de ação | 42 pt de altura mínima |
| Linha de arquivo com metadados | 48–56 pt de altura mínima |
| Footer | 44 pt de altura mínima |
| Fonte | SF (system font), sem fontes externas |
| Campo de comando | 19 pt, regular |
| Texto principal | 14 pt, regular ou medium |
| Título de estado | 16 pt, semibold |
| Metadados | 12 pt |
| Ícones | SF Symbols, 16–20 pt, peso regular/medium |
| Separadores | sutis, ~1 pt; não criar contorno em cada item |

Paleta conceitual (somente referência visual; utilizar cores semânticas adaptativas na implementação):

| Papel | Escuro | Claro |
|---|---|---|
| Surface (fallback opaco) | #141416 | #F7F7F8 |
| Surface elevated / selection | #29292E | #E7E7EA |
| Primary text | #EDEDF0 | #1B1B1F |
| Secondary text | #A1A1AA | #5C5C66 |
| Divider | #303034 | #DADAE0 |
| Accent (proposta provisória) | #A7B5FF | #4658B7 |

Na revisão visual da v0.4, o launcher usa fundo carvão e ação principal violeta no modo escuro, e fundo claro com ação principal azul no modo claro. O texto usa `Color.primary` e `Color.secondary`. Não fixar modo escuro. Usar vermelho apenas para ações destrutivas/erros, verde para sucesso e amarelo/laranja para alertas; sempre acompanhar de texto/ícone. Validar contraste, foco e legibilidade. Material/translucidez é opcional; preferir uma única camada de material no painel, com fallback opaco em Reduce Transparency. Evitar aplicar Liquid Glass em todos os itens, blur manual, gradientes decorativos, sombras pesadas e cartões dentro de cartões.

## 3. Estrutura visual

Painel único com três regiões persistentes: `CommandInputView` (topo), conteúdo variável (centro, rolável quando necessário) e `ActionFooterView` (rodapé). Cabeçalho/rodapé não devem sair da tela ao rolar uma lista extensa. Não usar sidebar no launcher. Settings e histórico detalhado podem ter janelas separadas se necessário.

### 3.1 Idle — Launcher

```text
╭─────────────────────────────────────────────────────────╮
│ [icon] O que deseja fazer com seus arquivos?       [mic] │
├─────────────────────────────────────────────────────────┤
│ Ações rápidas                                           │
│ › [icon] Mover arquivos                            ⌘ 1 │
│   [icon] Copiar arquivos                           ⌘ 2 │
│   [icon] Renomear arquivos                         ⌘ 3 │
│   [icon] Mover para o Lixo                         ⌘ 4 │
│   [icon] Histórico de operações                   ⌘ H │
├─────────────────────────────────────────────────────────┤
│ stogy                                  Selecionar ↵ Esc │
╰─────────────────────────────────────────────────────────╯
```

Campo tem foco ao abrir. Ações rápidas preenchem o comando ou abrem um fluxo de seleção; nunca executam imediatamente. Na primeira integração de voz, mostre como acionar o Ditado do macOS com a tecla Microfone ou o atalho do sistema. O texto entra no próprio campo e permanece editável. O editor do AppKit recebe as teclas durante a composição, e **Interpretar** abre a prévia pelo fluxo existente. Um controle de microfone próprio só aparece quando puder iniciar uma captura autorizada.

#### Comandos em português e inglês

O idioma do comando independe da interface. Mostre um exemplo de sintaxe no idioma do verbo digitado. Preserve o texto original, os nomes reais e os caminhos nas duas rotas. Enter revisa o comando escrito e ⌥Enter interpreta um pedido em linguagem natural. As mensagens, os esclarecimentos e as confirmações seguem o idioma da interface. Pedidos de exclusão em qualquer idioma passam pela mesma confirmação destrutiva do Lixo.

A dica de sintaxe mostra onde indicar a origem e identifica Downloads como padrão. Com origem explícita, permita revisar o comando mesmo sem acesso a Downloads. Resolva ambiguidades na ordem origem, arquivo e destino. Mostre os caminhos das pastas homônimas, sem pré-selecionar nenhuma. ↑/↓ destaca uma opção e Enter avança até a prévia. Esc devolve o comando para edição.

#### Sugestões durante a digitação

No campo de comandos, identificar o nome sob o cursor. Mostrar até oito sugestões no centro do painel, com ícone, nome real e pasta pai em formato compacto. Distinguir pastas homônimas e permitir consultar o caminho destacado com ⌘I. Manter o foco no texto, com indicação visual e acessível da linha selecionada. Preservar a composição nativa do macOS.

No rodapé, oferecer **Fechar sugestões** (Esc), setas para selecionar, **Completar** (Tab) e **Revisar** (Enter). Tab substitui apenas o nome em edição, com aspas quando necessário, sem iniciar revisão nem executar. Esc preserva o texto. Sem sugestões, manter a navegação nativa de Tab. Enter revisa o texto escrito, independentemente do destaque.

Completar arquivos diretamente em Downloads ou na origem explícita autorizada e inequívoca. Oferecer pastas para a origem e o destino de transferências. Deixar o novo nome de uma renomeação e o destino do Lixo sob controle do usuário. A revisão continua responsável por esclarecer homônimos.

#### Acesso a Downloads

Quando faltar uma autorização válida, mantenha o campo de comandos, **Pastas autorizadas** e **Configurar pastas** disponíveis. Mostre uma explicação breve e a ação **Autorizar Downloads**. Com o campo vazio, Enter abre o seletor de pastas do macOS. Cancelar preserva o texto. Após a autorização, recarregue a lista com o filtro atual e devolva o foco ao campo. A abertura do launcher com permissão válida dispensa o seletor.

#### Configurar pastas

Mostrar Downloads em **Origem padrão** e as demais pastas em **Origens, destinos e busca**. Manter o título e o rodapé fixos, com lista rolável, nomes, caminhos e avisos para cadastros indisponíveis ou apenas de leitura. Cada acesso tem sua própria ação de revogação. Explicar a cobertura de subpastas e autorizações sobrepostas.

**Adicionar pastas…** ou **⌘O** abre o seletor múltiplo do macOS. A reautorização, **Autorizar origem…** e **Autorizar destino…** usam seleção única. Em origem ou destino ausente, oferecer edição, configuração e autorização contextual. Cancelar mantém o pedido. Autorizar devolve o texto ao campo com foco para uma nova revisão. Nunca confirmar automaticamente.

#### Busca por nome em pastas autorizadas

O botão **Pastas autorizadas** e o atalho **⌘F** abrem a busca no mesmo painel. Mantenha o campo focado e mostre o nome e a pasta de cada resultado, inclusive para arquivos homônimos. As setas selecionam. **Enter** ou **Mostrar no Finder** revela o resultado com o acesso e a identidade revalidados. **Esc** retorna ao campo de comandos. Indique quando alguma pasta não pôde ser consultada e ofereça acesso a **Configurar pastas**.

### 3.2 Review — Pré-visualização

Priorizar o ícone e o nome do arquivo. Usar nomes curtos de pastas com `›` entre níveis e `→` entre origem e destino. Omitir o prefixo comum de pastas irmãs. Preservar o nome do volume em caminhos de `/Volumes` e incluir os níveis necessários para distinguir homônimos. Permitir quebra de linha para nomes longos.

**Ver caminhos** (⌘I) abre os caminhos completos em texto selecionável, somente para leitura, com foco no texto e rótulo para VoiceOver. Usar os caminhos do plano para cada item, inclusive em lotes. Em envios ao Lixo, identificar o destino como **Lixo do macOS**. Enquanto os detalhes estiverem abertos, bloquear a confirmação. **Esc** fecha apenas os detalhes e mantém a seleção ou a prévia. Oferecer a mesma consulta na prévia de desfazer.

```text
╭─────────────────────────────────────────────────────────╮
│ Mova os últimos 4 arquivos baixados para Receitas        │
├─────────────────────────────────────────────────────────┤
│ Mover 4 arquivos                                        │
│ Downloads → Documentos/Receitas                         │
│                                                         │
│ [pdf] receita_bolo.pdf                                  │
│ [pdf] receita_pao.pdf                                   │
│ [xls] ingredientes.xlsx                                 │
│ [pdf] receita_gelato.pdf                                │
│                                                         │
│ 4 arquivos • Nenhum conflito identificado                │
├─────────────────────────────────────────────────────────┤
│ [Voltar Esc]                        [Mover 4 arquivos ⌘↵]│
╰─────────────────────────────────────────────────────────╯
```

Mostrar origem, destino real, quantidade e ação. Agrupar origem/destino quando comuns a todos; em operações heterogêneas, exibir destino por linha. Em renomeação, mostrar nome antigo → novo. Caminhos completos acessíveis via detalhes/tooltip e VoiceOver. Se lista longa, rolagem e contador; nunca ocultar itens do plano confirmado. Confirmar com botão explícito; Enter simples não confirma. Ao editar ou voltar, invalidar a aprovação anterior e reconstruir o plano.

Nos lotes de movimentação e cópia, mostrar a quantidade no título e no botão, os caminhos comuns e uma linha para cada arquivo, na ordem do pedido. Usar a mesma lista para exibir o resultado, com o total efetivo e o motivo ao lado de cada falha. Durante a escolha de candidatos, identificar o nome solicitado e sua posição na lista.

Na seleção por recência, ordenar do mais recente ao mais antigo. Mostrar por arquivo a data usada e se ela corresponde à adição à pasta ou à modificação. Se houver menos itens que o pedido, destacar a diferença acima da lista, manter o aviso visível ao rolar e usar o total real no título e no botão, inclusive para um único arquivo. Sem arquivos elegíveis, informar a origem e oferecer edição sem botão de confirmação. Uma nova busca exige uma nova prévia.

Ao pedir todos os arquivos, manter uma indicação de escopo acima da lista rolável, inclusive quando houver apenas um arquivo. Explicar que a seleção inclui somente arquivos visíveis diretamente na pasta e ignora subpastas e links simbólicos. Sem itens elegíveis, identificar a origem e permitir editar o comando, sem confirmação. Ao confirmar, usar somente a lista revisada.

Na seleção por tipo, mostrar a extensão ou categoria usada acima da lista, ao lado da indicação de escopo. Preservar o filtro ao escolher entre pastas homônimas. Usar o total de correspondências no título e no botão, inclusive no singular. Se não houver correspondências, indicar o filtro e a pasta de origem e oferecer edição sem confirmação.

Na renomeação em lote, mostrar a pasta comum uma vez, a ordem de numeração e a preservação das extensões. Cada linha rolável deve exibir nome antigo → nome novo por inteiro e permitir consultar os dois caminhos. Manter o filtro ou o aviso de quantidade insuficiente quando aplicável. Usar “Renomear” com a quantidade real no título e no botão. Conservar os mesmos pares no resultado, identificando falhas individuais sem renumerar os itens restantes.

### 3.3 Ambiguity — Esclarecimento

Exibir pergunta curta e lista de opções reais (nome + caminho). Setas selecionam, Enter escolhe e volta ao planejamento; não executa. Se nada encontrado, explicar e oferecer editar/cadastrar pasta autorizada. Não inventar resultados ou selecionar destino ambíguo automaticamente.

### 3.4 Trash — Revisão destrutiva

Em lote, usar “Enviar 128 arquivos ao Lixo?” com a quantidade real. Mostrar a origem, o filtro ou as datas e o aviso de quantidade insuficiente quando aplicável. Manter a lista completa rolável, com o nome por extenso e o caminho acessível de cada item. Explicar que subpastas ficam de fora e que o envio ao Lixo não é uma exclusão permanente. Não prometer recuperação garantida.

Exigir o botão com `role: .destructive` e a quantidade real, inclusive para um único resultado. Enter e ⌘Enter não confirmam. Manter Cancelar e Esc disponíveis antes da execução. Durante o envio, mostrar o progresso. No resultado, indicar o total concluído e identificar cada falha na lista revisada.

### 3.5 Processing / Execution

O fluxo de linguagem natural para mover, copiar, renomear ou enviar um arquivo ao Lixo começa em **Interpretar** ou **⌥Enter**. Exibir o pedido original durante a interpretação e mostrar os caminhos resolvidos na prévia. Reconhecer formas conhecidas em português e inglês mesmo sem o modelo. Para frases livres, consultar o modelo local. Se ele for necessário e estiver indisponível, ou se o pedido for incompleto ou conflitante, oferecer a volta para edição. Manter a mesma escolha de candidatos e confirmação em ambas as rotas. Distinguir interpretação, busca e execução. `ProgressView` indeterminado enquanto não houver progresso mensurável; contador n/m quando houver. Desabilitar envio duplicado. Ações disponíveis dependem do estado. Cancelar interpretação quando suportado; cancelar execução só se o núcleo suportar, explicando que operações concluídas permanecem. Não mostrar porcentagem falsa.

### 3.6 Result / Error

No resultado individual ou em lote, inclusive parcial, mostrar **Nova ação** como botão principal à direita e **Concluir** como secundário. Enter inicia uma nova ação. Concluir e Esc fecham o painel. Nova ação mantém a janela na mesma posição, limpa comando, candidatos, plano e erros da operação, atualiza Downloads e devolve o foco ao campo vazio. Preservar permissões e histórico. Nunca repetir a operação anterior. Durante a execução, manter apenas o progresso. Em falhas antes do resultado, preservar a opção de editar o pedido.

Sucesso: “4 arquivos movidos”, destino, botão fechar, opção desfazer apenas se suportada. Falha parcial: “3 de 4 arquivos movidos”, com lista de falhas e motivos; não esconder sucessos nem mostrar sucesso global. Erros de permissão devem indicar como autorizar a pasta. Desfazer tem seu próprio plano e confirmação.

### 3.7 History / Settings

O histórico abre em uma janela própria a partir da barra de menus. A lista ordena as operações concluídas por data e hora, da mais recente à mais antiga. Cada linha mostra a ação, a quantidade e o resultado. Expanda a linha para consultar os caminhos por arquivo. Nas movimentações com dados de revalidação, ofereça **Desfazer movimentação** nos detalhes. Abra uma prévia separada com o caminho atual e o original. Exija o botão **Devolver arquivo** e marque a movimentação como desfeita após a execução. Nas cópias com dados de revalidação, ofereça **Desfazer cópia**. A prévia identifica a cópia e o original preservado. O botão destrutivo **Enviar cópia ao Lixo** exige confirmação explícita, e a conclusão marca a cópia como desfeita. Nas renomeações com dados de revalidação, ofereça **Desfazer renomeação**. A prévia mostra o nome atual, o nome original e a pasta. Exija **Restaurar nome original** e mostre **Renomeação desfeita** após a execução. Se o nome original estiver ocupado, explique o conflito. Nos envios ao Lixo com dados de revalidação, ofereça **Restaurar do Lixo**. Se o macOS exigir acesso, solicite a pasta registrada pelo seletor do sistema. Apresente o item no Lixo e o caminho original na prévia. Exija o botão **Restaurar arquivo** e mostre **Arquivo restaurado** após a execução. Se o item tiver desaparecido ou o destino estiver ocupado, explique o bloqueio. Settings: atalho configurável, pastas autorizadas, aparência (sistema por padrão), voz e preferências de privacidade. Evitar informações sensíveis em previews, logs e fixtures.

## 4. Implementação em SwiftUI e AppKit

| Componente | API / técnica |
|---|---|
| Menu bar | `MenuBarExtra`; menu com Abrir Stogy, Histórico, Ajustes, Sair |
| Launcher separado | `NSPanel` + `NSHostingView` + controller AppKit; implementar depois da view estática |
| Atalho global | `KeyboardShortcuts` (SPM), configurável; sugestão inicial ⌥Space, sujeita a conflitos |
| Layout | `VStack`, `HStack`, `Spacer`, `Divider`, `ScrollView`, `LazyVStack` quando lista grande |
| Texto | `TextField`, `@FocusState`, `.focused`, `.onSubmit` |
| Ícones | `Image(systemName:)`: `folder`, `document`, `arrow.right`, `doc.on.doc`, `pencil`, `trash`, `mic`, `clock.arrow.circlepath`, `checkmark.circle`, `exclamationmark.triangle`; validar nomes com SF Symbols no SDK |
| Seleção | `List(selection:)` ou linhas com seleção própria, foco e acessibilidade; não substituir comportamento nativo sem necessidade |
| Teclado | `.keyboardShortcut` para ações locais, `.onKeyPress`/foco quando necessário; não interceptar teclas de edição do TextField |
| Aparência | `Material`, `RoundedRectangle`, `.background`, `.clipShape`, `.overlay`; `NSVisualEffectView` apenas se necessário para material atrás da janela |
| Estado | `@Observable` + `@MainActor` para ViewModel; `@State` para estado local |
| Preview | `#Preview` com dados fictícios e variantes light/dark |
| Feedback | `ProgressView`, `Button(role: .destructive)`, `Label` |

`MenuBarExtra` é a entrada na barra de menus; sua janela padrão não equivale ao launcher central global. O `PanelController` gerencia exibição do NSPanel, foco inicial, posição na tela ativa, fechar por Esc, reabertura e ciclo de vida. Validar que o painel pode se tornar key window e receber teclado; painéis borderless/nonactivating podem exigir configuração específica. Verificar múltiplos monitores, Spaces e fullscreen na prática. Não presumir que `keyboardShortcut` é global. Evitar ativação permanente/foco roubado; não solicitar permissões extras sem necessidade. Ao abrir, limpar plano pendente antigo conforme política definida; nunca confirmar automaticamente.

## 5. Componentização e estado

Estrutura futura (não criar tudo agora):

```text
StogyApp/
  Presentation/
    DesignSystem/
      StogyTheme.swift
      Components/
        CommandInputView.swift
        ActionRow.swift
        FileRow.swift
        ActionFooterView.swift
        ShortcutHint.swift
    Launcher/
      LauncherView.swift
      LauncherViewModel.swift
      LauncherState.swift
      OperationPreviewView.swift
      ClarificationView.swift
      OperationResultView.swift
    History/
    Settings/
  Windowing/
    LauncherPanelController.swift
  Resources/
    Assets.xcassets
```

Introduzir componentes somente quando usados. `LauncherView` compõe as regiões e apresenta o estado atual. `LauncherViewModel` coordena chamadas ao StogyCore, não implementa operações de arquivos. `StogyCore` não importa SwiftUI. Dados fictícios de UI não consultam o disco.

Estados sugeridos (nomes conceituais): `idle`, `interpreting`, `resolving`, `needsClarification`, `reviewing`, `executing`, `result`, `failed`. Guardar estado de gravação/transcrição separado quando necessário. Usar dados associados para revisão/resultado, em vez de vários booleanos independentes. Confirmar apenas se existe um plano validado em `reviewing`; capturar a identidade/versão desse plano; invalidar se comando/seleção mudar. O executor revalida o mesmo plano. Não permitir execução concorrente por duplo clique/atalho. Evitar trabalho de disco/IA que bloqueie a main actor.

Atalhos do launcher

Mostrar a tecla ao lado da ação e fornecer o nome do atalho como dica de acessibilidade. No rodapé, indicar as setas quando houver escolha. Durante a execução, exibir o progresso sem controles de confirmação ou cancelamento. Cada evento de teclado pode provocar uma única transição. Manter a composição de texto sob controle do editor nativo e permitir repetição das setas.

- O atalho global atual é ⌃⌥Espaço.
- Na entrada, **⌘F** abre a busca e **⌘,** abre a configuração de pastas. Na configuração e em uma pasta ausente, ⌘O abre o seletor.
- Return e Enter numérico são equivalentes. Ignorar repetição automática de Enter, Esc e dos atalhos de abertura. No resultado, Enter sem modificadores inicia **Nova ação**. ⌘Enter e ⌥Enter mantêm o resultado.
- Enter no campo abre a seleção ou prepara a prévia de um comando escrito. **⌥Enter** interpreta um pedido em linguagem natural.
- Setas e Enter na lista: selecionar/abrir opção; respeitar edição do texto e foco.
- Esc: cancelar revisão ou fechar launcher, conforme estado; durante execução, não fingir cancelamento.
- ⌘Enter em revisão não destrutiva: confirmar o plano apresentado, se válido. Ignorar repetição.
- Exclusão/Lixo: confirmação explícita por botão destrutivo com foco acessível; nenhum atalho global de confirmação.
- ⌘H não deve ser capturado sem verificar conflito com Hide padrão do macOS; escolher outro atalho para histórico se necessário (ex.: ⌘⇧H).

## 6. Animações e mascote (pós-MVP)

Não criar mascote, identidade final ou dependência de animação agora. Reservar ponto de composição opcional no indicador de estado/empty state; não ocupar espaço permanente na lista nem espalhar lógica de marca no núcleo. Manter feedback textual independente.

Fase 1: transições nativas de opacidade/posição de 120–180 ms como ponto de partida, `withAnimation`, `.transition`, `.animation(_:value:)`; usar `symbolEffect` com moderação. Respeitar `accessibilityReduceMotion` e Reduce Transparency. Não atrasar abertura ou confirmação. Indicadores de processamento refletem trabalho real.

Fase 2: mascote original, pequeno e expressivo, com estados visuais `idle`, `thinking`, `success`, `warning` (talvez `listening`). Em idle, ícone estático/discreto; pensando, animação curta/repetição controlada; sucesso, reação breve; erro, expressão e texto informativo sem distração. Nunca comunicar erro/sucesso somente pelo mascote. Começar com assets vetoriais ou SwiftUI Shapes; avaliar Rive ou Lottie apenas se houver necessidade real de animação complexa, após validar suporte/licença/peso e acessibilidade. Desligar movimento repetitivo quando janela fechada.

## 7. Implementação incremental da UI · Native Launcher

1. Criar `LauncherView` estática em uma janela comum, utilizando `#Preview` e dados fictícios. Campo, lista e footer, sem NSPanel, IA, voz, ou acesso a arquivos.
2. Extrair componentes e tokens somente onde houver repetição. Fazer previews light/dark e listas longa/vazia.
3. Prototipar a prévia de movimentação com dados fictícios. Usar o mesmo layout para copiar, renomear e enviar ao Lixo à medida que essas ações forem integradas.
4. Modelar estados e ViewModel; simular transições sem efeitos externos; validar foco, teclado e bloqueio de confirmação duplicada.
5. Conectar a listagem e a prévia do StogyCore a um fluxo controlado com arquivos fictícios. Na v0.4, conectar interpretação, resolução e confirmação ao pipeline de comandos.
6. Adicionar MenuBarExtra, NSPanel, NSHostingView e atalho global. Testar reabertura, foco, tela ativa, permissões, Spaces e fullscreen.
7. Refinar foco, acessibilidade e estados de permissão. Acrescentar histórico, voz e busca avançada nas versões do roadmap.

Critérios de aceitação do launcher: comando com foco ao abrir; teclado e mouse operáveis; tela escura/clara legível; lista extensa rolável sem perder confirmação; preview exibe exatamente a ação e itens aprovados; confirmação não pode ocorrer durante busca, com ambiguidades ou após edição; erro/falha parcial claros; nenhuma operação em preview; nenhuma dependência de IA para previews; nenhuma permissão além do necessário.

## 8. Referências oficiais e de inspiração

- Raycast: https://manual.raycast.com/quickstart | https://manual.raycast.com/keyboard-shortcuts | https://manual.raycast.com/action-panel
- SwiftUI: https://developer.apple.com/documentation/swiftui
- Xcode previews: https://developer.apple.com/documentation/swiftui/previews-in-xcode
- Focus: https://developer.apple.com/documentation/swiftui/focus
- Menu bar: https://developer.apple.com/documentation/swiftui/building-and-customizing-the-menu-bar-with-swiftui
- NSPanel: https://developer.apple.com/documentation/appkit/nspanel
- NSHostingView: https://developer.apple.com/documentation/swiftui/nshostingview
- Materials: https://developer.apple.com/design/human-interface-guidelines/materials
- SF Symbols: https://developer.apple.com/design/human-interface-guidelines/sf-symbols
- SwiftUI animations: https://developer.apple.com/documentation/swiftui/animations
- Accessibility: https://developer.apple.com/documentation/swiftui/accessible-appearance
- KeyboardShortcuts: https://github.com/sindresorhus/KeyboardShortcuts

Decisões abertas: cor de marca, ícone/logotipo final, mascote, animações avançadas, medidas ajustadas no Mac real. Os conceitos deste documento não são telas compiladas nem testadas no Xcode. O progresso de implementação é registrado no ROADMAP.md.
