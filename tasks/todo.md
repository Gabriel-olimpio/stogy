# Stogy 0.1 · Checklist de implementação

O comportamento aprovado e as decisões técnicas propostas estão no [plano](plan.md). Use o esquema `Stogy` para build e teste no Xcode. A partir da criação do projeto e do target de testes, os comandos de referência são `xcodebuild -project Stogy.xcodeproj -scheme Stogy -destination 'platform=macOS' build` e o mesmo comando com `test`. Registre os comandos reais se a estrutura criada for diferente.

## Etapa 1 · Atalho e Downloads

### STG-01 · Abrir o Stogy pelo teclado

**Dependências** — Nenhuma. **Escopo** — M. **Arquivos prováveis** — Projeto Xcode, entrada do app, controlador e tela do painel.

- [x] Ícone na barra de menus, fora do Dock, com comandos para abrir o painel e encerrar o app
- [x] O atalho abre um único painel a partir de outro app e coloca o foco no campo de busca. Esc fecha o painel, devolve o foco e o atalho continua funcionando.
- [x] **Verificação** — Build no Xcode, ciclos automatizados de abertura e teste manual do atalho, digitação imediata e retorno do foco em outro app.

#### Registro de 14/12/2026 · STG-01

Implementada para macOS 13.0 ou posterior. O SwiftUI exibe o menu e o campo de busca. O AppKit reaproveita um único `NSPanel` flutuante sem ativar o app. O atalho fixo **⌃⌥Espaço** usa `RegisterEventHotKey` do sistema. Se o registro falhar, o menu informa a indisponibilidade e mantém a opção de abrir.

Verificações no macOS 27.2.1, arm64, Xcode 27.2 e Swift 6.4.2, a partir da raiz do repositório:

```sh
xcodebuild -project Stogy.xcodeproj -scheme Stogy -destination 'platform=macOS,arch=arm64' -derivedDataPath /private/tmp/Stogy-STG01.oGiODBaM -quiet build
open /private/tmp/Stogy-STG01.oGiODBaM/Build/Products/Debug/Stogy.app
xcrun swiftc -swift-version 6 -module-cache-path /private/tmp/Stogy-STG01.oGiODBaM/ModuleCache.noindex Stogy/SearchPanel.swift Tests/PanelSmoke.swift -o /private/tmp/Stogy-STG01.oGiODBaM/PanelSmoke
/private/tmp/Stogy-STG01.oGiODBaM/PanelSmoke
```

O diretório em `/private/tmp` foi temporário. Para repetir, use um diretório de build próprio nos quatro comandos.

- [x] Build Debug e verificação da assinatura local passaram. O app iniciou com `LSUIElement=true`, política de ativação `accessory` e App Sandbox ativo. O sistema reconheceu o símbolo `folder.fill`.
- [x] Um segundo registro exclusivo de ⌃⌥Espaço retornou `eventHotKeyExistsErr` com o Stogy aberto, teve sucesso com ele encerrado e voltou a detectar a reserva após a reabertura.
- [x] O teste isolado [PanelSmoke](../Tests/PanelSmoke.swift) passou em dois ciclos. Cada ciclo chamou a abertura duas vezes, verificou um único painel ativo com o editor focado, inseriu texto e enviou Esc diretamente ao painel. A segunda abertura começou com o campo vazio.
- [x] **Menu.** Conferir visualmente o ícone de pasta na barra de menus e exercitar **Abrir Stogy** e **Encerrar Stogy**.

#### Correção de foco · 14/12/2026

O teste manual confirmou a abertura pelo atalho, mas o campo só aceitava teclas depois de um clique. O teste automatizado passou a enviar uma tecla assim que o painel abre e reproduziu a falta de foco. O painel agora seleciona o campo pelo AppKit e trata Esc mesmo quando o campo está desfocado.

O build passou no Xcode 27.2. O teste corrigido passou em dois ciclos com digitação imediata, fechamento e reabertura. O segundo ciclo confirmou Esc com o campo desfocado. No reteste manual, o usuário confirmou a abertura pelo atalho, a digitação sem clique e o retorno do foco ao app de origem após Esc.

### STG-02 · Escolher um download

**Dependências** — STG-01. **Escopo** — M. **Arquivos prováveis** — Tela do painel, listagem de Downloads e testes.

- [x] Exibe os arquivos diretamente em Downloads, ordenados pela data de entrada com fallback para a de modificação. Subpastas ficam fora. A lista reflete alterações ao reabrir.
- [x] Digitar filtra pelo nome e as setas selecionam um resultado. Enter confirma o arquivo escolhido e Esc volta à lista. Lista vazia, falta de resultados e acesso negado têm mensagens próprias.
- [x] **Verificação automatizada.** Build no macOS 27.2.1 arm64 com Xcode 27.2. Testes com arquivos temporários cobriram ordenação, filtro, exclusão de subpastas e links simbólicos, além de selecionar pelo teclado e ver um novo arquivo após reabrir. Um bundle de teste com os entitlements do Stogy confirmou a leitura de um arquivo temporário em Downloads. A leitura usa o caminho real da pasta, resolvendo o link do contêiner criado pelo App Sandbox.
- [x] **Ensaio manual.** O usuário confirmou a abertura pelo atalho global, o filtro dos Downloads e a seleção do arquivo só pelo teclado.

Comandos para reproduzir o build e os testes a partir da raiz do repositório:

```sh
stogy_build=$(mktemp -d)
xcodebuild -project Stogy.xcodeproj -scheme Stogy -destination 'platform=macOS,arch=arm64' -derivedDataPath "$stogy_build" -quiet build
xcrun swiftc -swift-version 6 Stogy/Download.swift Tests/DownloadsSmoke.swift -o "$stogy_build/DownloadsSmoke"
"$stogy_build/DownloadsSmoke"
xcrun swiftc -swift-version 6 Stogy/Download.swift Stogy/DownloadPicker.swift Stogy/SearchPanel.swift Tests/PanelSmoke.swift -o "$stogy_build/PanelSmoke"
"$stogy_build/PanelSmoke"
```

### Marco 1 · Painel utilizável

- [x] Build e testes da etapa passam. O usuário confirmou o atalho e a seleção pelo teclado. A atualização com um arquivo recém-adicionado passou no teste automatizado.

## Etapa 2 · Movimento completo

### STG-03 · Encontrar um destino cadastrado

**Dependências** — STG-02 para conectar a tela. **Escopo** — M. **Arquivos prováveis** — Configuração de bases, persistência do acesso, busca de destinos e testes.

- [x] Cadastra e remove pastas-base pelo seletor do macOS. As bases voltam após reiniciar. A interface sinaliza bases indisponíveis e permite recadastrá-las.
- [x] A busca lista as bases e respectivas subpastas pelo nome digitado, com caminho suficiente para distinguir pastas homônimas. Só oferece destinos dentro das bases autorizadas.
- [x] **Verificação automatizada.** Busca com duas subpastas homônimas, filtro sem exigência de caixa ou acento, exclusão de links simbólicos, persistência das bases, abertura da busca de destinos com Enter e retorno com Esc. Um bundle de teste usou os entitlements do Stogy para persistir dois bookmarks de pastas temporárias em Downloads, restaurá-los em outra execução e excluir dos resultados uma base removida.
- [x] **Ensaio no Mac.** No app assinado da revisão `17752d4`, cadastrei duas pastas-base pelo seletor do macOS, reiniciei o app e confirmei pelo teclado que os caminhos `A/Reports` e `B/Reports` continuavam disponíveis e distinguíveis.

Nesta etapa, as pastas-base eram autorizadas para leitura. A STG-04 habilita também a escrita e pede o recadastro das bases antigas. Os bookmarks ficam nas preferências do app.

```sh
stogy_build=$(mktemp -d)
xcodebuild -project Stogy.xcodeproj -scheme Stogy -destination 'platform=macOS,arch=arm64' -derivedDataPath "$stogy_build" -quiet build
xcrun swiftc -swift-version 6 Stogy/DestinationFolder.swift Tests/DestinationsSmoke.swift -o "$stogy_build/DestinationsSmoke"
"$stogy_build/DestinationsSmoke"
xcrun swiftc -swift-version 6 Stogy/Download.swift Stogy/DownloadPicker.swift Stogy/DestinationFolder.swift Stogy/DownloadMove.swift Stogy/FolderPicker.swift Stogy/SearchPanel.swift Tests/PanelSmoke.swift -o "$stogy_build/PanelSmoke"
"$stogy_build/PanelSmoke"
```

### STG-04 · Mover um arquivo ao pressionar Enter

**Dependências** — STG-03. **Escopo** — M. **Arquivos prováveis** — Operação de arquivos, fluxo do painel e testes.

- [x] Enter move o arquivo selecionado para a pasta exibida, fora da thread de interface. Pressionamentos repetidos iniciam apenas uma operação.
- [x] Sucesso fecha o painel e mostra o destino. Falha mantém a seleção. Destino ocupado resulta em conflito ou aviso, preservando os dois caminhos.
- [x] **Verificação automatizada.** Build do esquema Stogy no Xcode 27.2. Os testes com arquivos temporários cobriram sucesso, destino ocupado, origem e destino iguais, origem ausente, destino indisponível e Enter repetido.
- [x] **Ensaio no Mac.** No app assinado da revisão `17752d4`, abri o painel pelo atalho global a partir de outro app e movi um download descartável para `A/Reports` só pelo teclado. Em `B/Reports`, a colisão manteve a origem e o destino selecionados e preservou o conteúdo distinto dos dois arquivos. Ao tentar novamente em `A/Reports`, o painel fechou e o aviso **Arquivo movido** exibiu o caminho final completo.

### Marco 2 · Um download organizado

- [x] Build e testes passam. Um arquivo de teste percorre o fluxo do atalho até uma pasta cadastrada. Um conflito preserva origem e destino.

## Etapa 3 · Conflitos e validação

### STG-05 · Resolver o conflito sem substituir

**Dependências** — STG-04. **Escopo** — M. **Arquivos prováveis** — Tela de conflito, operação de arquivos e testes.

- [x] Mostra caminho, tamanho e data de modificação de cada arquivo. **Escolher outra pasta** recebe o foco inicial e volta à busca preservando a seleção.
- [x] **Excluir download** pede confirmação com o caminho correto e envia só o arquivo de Downloads ao Lixo. Se um dos arquivos mudar durante a confirmação, atualiza o conflito antes de aceitar outra decisão.
- [x] **Verificação automatizada.** MoveSmoke e PanelSmoke passaram. Os testes cobriram cancelar, escolher outra pasta, alterações independentes na origem e no destino, troca da origem durante a preparação para o Lixo e falha ao enviar ao Lixo. Se a origem já estiver ocupada ao restaurar, o arquivo preparado permanece no caminho informado.
- [x] **Ensaio no Mac.** No app assinado da revisão `2917d50`, o conflito mostrou os dois caminhos, tamanhos e datas, com **Escolher outra pasta** como ação inicial. A confirmação mostrou o caminho completo do download. Após confirmar, a origem desapareceu de Downloads e o Finder exibiu o conteúdo esperado no Lixo. A comparação byte a byte confirmou que o destino não mudou.

### STG-06 · Substituir preservando a versão anterior

**Dependências** — STG-05. **Escopo** — M. **Arquivos prováveis** — Operação de substituição, fluxo de conflito e testes.

- [x] **Substituir no destino** pede confirmação. Depois do sucesso, o conteúdo novo está no caminho escolhido, sai de Downloads e a versão anterior está no Lixo.
- [x] Em falha, os conteúdos antigo e novo permanecem recuperáveis. Se a troca concluir e o envio ao Lixo falhar, a versão anterior é retida, o app mostra seu caminho e uma nova tentativa não repete a troca.
- [x] **Verificação automatizada.** MoveSmoke e PanelSmoke passaram no Mac. As verificações cobriram confirmação desatualizada, cancelamento, falha na instalação, retenção da versão anterior após falha no Lixo, nova tentativa limitada ao backup e dispensa do aviso após recuperação manual.
- [x] **Ensaio no Mac.** No app assinado da revisão `ca93556`, confirmei a substituição com dois arquivos descartáveis. O conteúdo novo estava no destino, o download saiu de Downloads e a visualização do Finder mostrou o conteúdo anterior no Lixo. A revisão integrada `6bee521` passou no build assinado e no teste de painel para dispensa do aviso de recuperação.

### STG-07 · Fazer o ensaio da versão 0.1

**Dependências** — STG-06. **Escopo** — P. **Arquivos prováveis** — Este checklist, com os resultados do ensaio.

- [ ] Compile e rode todos os testes. Abra a partir de outro app, organize downloads reais só pelo teclado e confira no Finder que chegaram aos caminhos anunciados.
- [ ] Com arquivos descartáveis, valide pastas de destino homônimas e as três respostas ao conflito. Verifique também Esc, perda de acesso à pasta, estado após erro e reabertura do painel.
- [ ] **Verificação** — Registre o macOS, o Xcode, os comandos usados e o resultado de cada fluxo. Considere a 0.1 validada quando os fluxos aprovados completarem no Mac e os testes de falha preservarem os dados.

#### Ensaio parcial de 2026-12-17

- macOS 27.2.1 (26B131), Xcode 27.2 (27B52), arm64. HEAD local `304a0614b7cab715105285dc5c3e1774eca3b953` com o patch integrado atribuído a `6bee521`. O objeto Git `6bee521` não existe neste checkout. O hash de `git diff --binary -- Stogy Tests | git hash-object --stdin` foi `df4e05bd2a734aa5577305cbd4f42cd646c53786`. A cópia de ensaio e o checkout tinham os mesmos arquivos de código e teste.
- Em `/private/tmp/Stogy-STG07.EOpxwZ`, o app deixado pelo build interrompido estava sem assinatura. Rodei `xcodebuild -project Stogy.xcodeproj -scheme Stogy -destination 'platform=macOS,arch=arm64' -derivedDataPath "$PWD/.build/Xcode" -quiet build`. Saiu com 0. `codesign --verify --deep --strict .build/Xcode/Build/Products/Debug/Stogy.app` passou com assinatura ad hoc.
- Compilei e executei DownloadsSmoke, DestinationsSmoke, MoveSmoke e PanelSmoke com os quatro comandos `xcrun swiftc -swift-version 6` do README, usando `stogy_build="$PWD/.build"` e `CLANG_MODULE_CACHE_PATH="$PWD/.build/SmokeCache"`. Os três primeiros passaram. PanelSmoke falhou no sandbox ao tornar o painel a janela ativa (linha 46, erro de conexão AppKit). A execução de `/private/tmp/Stogy-STG07.EOpxwZ/.build/PanelSmoke` com acesso à sessão gráfica passou, incluindo dois ciclos de foco e Esc, conflito, destino alternativo e retomada após recuperação manual.
- `open -n` iniciou o executável do bundle acima. A automação conseguiu conectar ao Finder, mas expirou ao conectar ao Stogy por caminho ou bundle ID, inclusive após tentar Ctrl+Option+Espaço no Finder. Pendem a confirmação visual do atalho, Abrir/Sair no menu, download pelo navegador, movimento e caminho no Finder, pastas homônimas, as três escolhas de conflito com comparação dos bytes antigos no Lixo e a recuperação após acesso negado no app assinado. O medidor original de cinco horas do Codex não foi verificado.
- Após a devolução do controle do Mac, a conexão de acessibilidade com `com.gabrielandre.Stogy` continuou expirando. O processo seguia ativo no caminho esperado. `sample 49234 1 10` mostrou a thread principal aguardando eventos no AppKit. A devolução do controle não incluiu confirmação de que a opção Abrir funcionou.
- O controle da área de trabalho via Nuphos `local_cua` confirmou **Abrir Stogy** pelo ícone na barra de menus, com o Dia em primeiro plano. O campo Buscar em Downloads apareceu com foco. Preparei quatro arquivos descartáveis para baixar pelo Dia e duas pastas homônimas em `/private/tmp/Stogy-STG07.EOpxwZ/rehearsal`. O navegador mudou para outra página durante o ensaio. Pausei as ações de teclado e mouse para confirmar que o Mac está livre. Os downloads ainda precisam ser verificados.
- No Dia, baixei os quatro arquivos do HTML local descartável. Cadastrei somente a pasta de ensaio. Depois de Esc e Ctrl+Option+Espaço, o campo de Downloads reabriu vazio e focado. Digitei `STG07-keyboard`, pressionei Enter, filtrei `STG07-Same` e confirmei com seta para baixo e Enter. O painel distinguiu os caminhos A e B e anunciou `/tmp/Stogy-STG07.EOpxwZ/rehearsal/B/STG07-Same/STG07-keyboard-1217.txt`. `cmp` confirmou os bytes esperados. Solicitei a revelação com `open -R`, mas a captura seguinte mostrou o Nuphos em primeiro plano, sem confirmação visual no Finder.
- A colisão de substituição mostrou os caminhos descartáveis, tamanho e data de ambos, com **Escolher outra pasta** como ação inicial. O driver recusou o clique em lote porque identificou o Dia atrás do alerta. Cliques diretos não acionaram a confirmação e o Nuphos assumiu o primeiro plano. Os três arquivos de conflito continuaram em Downloads. As três resoluções, a verificação do Lixo, a recuperação por acesso negado e Encerrar Stogy permanecem pendentes.
- Após a devolução do controle para as verificações manuais, `cmp -s` confirmou o conteúdo novo do teste de teclado em B. As três origens de conflito ainda continham os bytes novos em Downloads, e os três destinos em A ainda continham os bytes antigos. Os nomes exatos das três amostras não estavam no Lixo do usuário. O mesmo processo Stogy (PID 49234) seguia em execução. A devolução não veio acompanhada de resultados visuais. O ensaio permanece parcial.
