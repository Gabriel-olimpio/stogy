# Roadmap do Stogy

O Stogy é um organizador de arquivos local-first para macOS. Cada versão abaixo é composta por incrementos testados e validados antes de avançar.

| Versão | Entrega | Estado |
| --- | --- | --- |
| v0.1 · Project Foundation | Pacote Swift StogyCore, Swift Testing e listagem inicial | Concluída |
| v0.2 · File System Engine | Simulação e operações de arquivo confirmáveis, com testes temporários e PoC de permissões | Em desenvolvimento |
| v0.3 · Native Launcher | Painel SwiftUI na barra de menus e fluxo controlado de prévia, acessível por atalho | Fluxo de movimentação entregue |
| v0.4 · Command Pipeline | Interpretar comandos controlados, resolver caminhos, validar, confirmar e executar o plano | Concluída |
| v0.5 · AI Integration | Interpretador estruturado com Foundation Models. Medir precisão e latência com pelo menos 20 pedidos rotulados, incluindo ambiguidades e pedidos inválidos | Concluída |
| v0.6 · History & Undo | Histórico local e desfazer as operações suportadas | Em desenvolvimento |
| v0.7 · Voice & Advanced Search | Entrada por voz e busca avançada dentro do escopo autorizado | Validada no Mac |
| v0.8 · Private Beta | Validação local e preparação para distribuição restrita | Desenvolvimento local |
| v1.0 · Public Release | CI, assinatura, desempenho e validação para distribuição pública | Planejada |

## Incrementos da v0.2

- Prévia de movimentação de um arquivo concluída e validada pelo usuário.
- Movimento aprovado e revalidado implementado no StogyCore e validado em diretórios temporários.
- PoC de App Sandbox validada no Mac. Confirmados acesso bloqueado antes da seleção, cancelamento da prévia, movimento aprovado e controle externo bloqueado.
- Cópia aprovada implementada no StogyCore com revalidação antes e depois de gravar o temporário, publicação sem sobrescrita e testes de falha.
- Renomeação aprovada implementada no StogyCore. Valida o novo nome, revalida a origem e a pasta e preserva entradas ocupadas. Aguardando validação do usuário.
- Envio aprovado ao Lixo implementado no StogyCore para um arquivo por vez. Testes com Lixo simulado em diretórios temporários verificam aprovação, revalidação e recuperação. Aguardando validação do usuário.
- Persistência de acesso a pastas autorizadas implementada no StogyCore. Validados no Mac a reabertura do app com App Sandbox, o acesso de leitura e escrita durante o escopo e o bloqueio fora dele.
## Incrementos da v0.3

- O launcher abre a seleção nativa de pastas e persiste as autorizações com o StogyCore. A prova assinada com App Sandbox confirmou cadastro, reabertura em outro processo, listagem de subpastas, bloqueio fora do escopo e remoção do cadastro em pastas fictícias.
- O launcher prepara a revisão de movimentação de um arquivo pelo StogyCore. Exibe os caminhos completos, trata destinos ocupados e descarta a prévia ao voltar. A prova assinada com App Sandbox preservou os arquivos fictícios e manteve a pasta de controle bloqueada.
- A revisão permite confirmar a movimentação de um arquivo pelo botão ou por ⌘Enter. O StogyCore revalida o plano e usa renomeação exclusiva. A prova com App Sandbox verificou cancelamento, origem substituída, colisão posterior à prévia e movimentação confirmada com dados fictícios.
## Incrementos da v0.4

- O launcher aceita um comando escrito para mover um arquivo de Downloads para uma pasta autorizada. Nomes de pastas repetidos exigem escolha explícita pelo caminho. A prévia e a confirmação usam o fluxo do StogyCore.
- A prova com App Sandbox usa arquivos fictícios para validar sintaxe inválida, arquivo ausente, pasta fora do escopo, edição, escolha de destino ambíguo e movimentação confirmada.
- O launcher aceita o comando escrito de cópia com prévia e confirmação explícita. A prova com App Sandbox verificou que a cópia preserva o original e recusa colisões que surgem após a prévia.
- O launcher aceita o comando escrito de renomeação e mostra o nome atual e o novo na mesma pasta. A prova com App Sandbox verifica origem substituída, nome ocupado antes ou depois da prévia e renomeação confirmada.
- O comando escrito de envio ao Lixo revisa um arquivo de Downloads e exige o botão destrutivo para executar. A prova com App Sandbox usou uma pasta temporária como Lixo e verificou cancelamento, rejeição de origem substituída e confirmação explícita.

## Incrementos da v0.5

- O launcher interpreta pedidos para mover um arquivo usando o modelo local da Apple. A busca resolve o nome de Downloads e o destino autorizado, e a prévia usa a confirmação e a revalidação existentes.
- A medição no macOS 27.2.1 acertou 17 de 20 pedidos fictícios, com mediana de 2,03 s. Interpretou corretamente 7 de 10 pedidos válidos e recusou os 10 pedidos inválidos ou ambíguos. A prova com App Sandbox verificou o modelo local, as pastas homônimas, o limite de autorização e a movimentação após a aprovação.


- A interpretação também aceita pedidos de cópia de um arquivo. A prova com App Sandbox verificou cancelamento, escolha entre pastas homônimas e cópia aprovada com preservação da origem. Um destino ocupado depois da prévia manteve seu conteúdo.
- A avaliação deste incremento acertou 28 de 32 pedidos fictícios, com mediana de 1,88 s. Interpretou 7 de 8 pedidos de cópia e recusou todos os 14 pedidos inválidos ou ambíguos.
- A interpretação também aceita renomear um arquivo de Downloads com o novo nome explícito. A prova com App Sandbox verificou a prévia com os dois nomes, cancelamento, colisões antes e depois da prévia e renomeação após confirmação.
- A avaliação deste incremento acertou 41 de 44 pedidos fictícios, com mediana de 2,15 s. Interpretou as 8 renomeações do conjunto e recusou os 18 pedidos inválidos ou ambíguos.
- O launcher interpreta pedidos para enviar ao Lixo um arquivo de Downloads. O teste gráfico confirmou o bloqueio por Enter e ⌘Enter e o envio pelo botão destrutivo. A prova com App Sandbox e Lixo simulado verificou cancelamento, recusa da origem substituída após a prévia e envio somente após aprovação.
- A avaliação deste incremento acertou 53 de 59 pedidos fictícios, com mediana de 2,14 s. Interpretou 7 de 8 pedidos de envio ao Lixo e recusou os 25 pedidos inválidos ou ambíguos.

## Incrementos da v0.6

- O launcher registra movimentação, cópia, renomeação e envio ao Lixo concluídos em um banco SwiftData local. O menu da barra de menus abre a consulta por data e hora, com caminhos por arquivo.
- O teste com arquivos fictícios verificou que cancelamento, falha de execução e confirmação repetida não geram entradas indevidas. A prova com App Sandbox reabriu o mesmo banco em outro processo e apresentou os quatro registros na janela de histórico.
- Uma movimentação com recibo pode ser desfeita no histórico. A prévia inverte os caminhos e a confirmação revalida arquivo, pastas e autorização. O histórico marca a operação como desfeita depois de devolver o arquivo sem sobrescrever.
- Com arquivos fictícios, foram verificados o bloqueio antes da confirmação, a troca do arquivo ou da pasta original, o nome ocupado após a prévia e o acesso revogado. A prova com App Sandbox devolveu o arquivo em outro processo usando o bookmark salvo. Um banco da versão anterior abriu com o registro intacto.
- Uma cópia com recibo pode ser desfeita no histórico. A prévia mostra a cópia a enviar ao Lixo e o original preservado. Após confirmação explícita, o Stogy revalida os arquivos, as pastas e as autorizações antes de enviar somente a cópia ao Lixo.
- Os testes com arquivos fictícios cobriram cópia substituída, original ausente e restauração da cópia quando o envio falha. A prova com App Sandbox enviou somente a cópia ao Lixo simulado. Um banco anterior abriu com o registro da cópia disponível para consulta.
- Uma renomeação com recibo pode ser desfeita no histórico. A prévia mostra o nome atual e o original. Confirme para restaurar o nome na mesma pasta. O Stogy revalida a identidade do arquivo e recusa nomes ocupados.
- Os testes com arquivos fictícios cobriram falta de aprovação, substituição do arquivo e colisão antes ou depois da prévia. A prova com App Sandbox preservou o item que ocupava o nome original e restaurou o nome após nova prévia. Um banco anterior abriu com a renomeação disponível para consulta.
- O histórico restaura um arquivo do Lixo quando o envio guardou o caminho resultante e a identidade do item. A prévia mostra o caminho original, e a execução exige confirmação e recusa arquivos modificados, pastas substituídas e destinos ocupados.
- Os testes com Lixo simulado cobriram cancelamento, ausência ou substituição do item, colisão e preservação do histórico antigo. A prova assinada em dois processos verificou que o App Sandbox bloqueia a pasta externa antes da autorização e permite a restauração depois que o macOS concede acesso a ela.

## Incrementos da v0.7

- O campo do launcher recebe a transcrição do Ditado do macOS e mantém o texto editável. A composição fica a cargo do editor nativo. O usuário pede a interpretação e confirma a operação na prévia.
- O teste gráfico com transcrição simulada verificou a composição, a prévia e a confirmação usando um arquivo fictício.

- A busca por nome percorre as bases autorizadas e suas subpastas em segundo plano. O launcher diferencia homônimos pelo caminho. Mostrar no Finder revalida a identidade do arquivo e o acesso à pasta.
- Os testes com arquivos fictícios verificaram nomes com acentos, subpastas, deduplicação de bases sobrepostas, links simbólicos e a recusa de resultados após revogação. A prova com App Sandbox confirmou a busca pela autorização persistida e bloqueou uma pasta de controle.

### Validação da v0.7 antes da beta privada · 20 de dezembro de 2026

- Revisão `2faba6a` compilada em cópia limpa no macOS 27.2.1, build 26B131, com Xcode 27.2. A assinatura do app foi verificada. Passaram os 71 testes do StogyCore e a suíte gráfica do painel.
- Busca com App Sandbox e arquivos fictícios. `⌘F` abriu o campo, a consulta sem acento apresentou dois arquivos homônimos em caminhos distintos, as setas mudaram a seleção e Enter acionou o Finder com o caminho selecionado. A pasta de controle ficou inacessível e a remoção do bookmark bloqueou nova busca.
- Ditado nativo com fala pelo microfone, acionado pelo atalho do macOS com o campo do Stogy focado. A frase de teste apareceu no campo, permaneceu editável e gerou a prévia após a edição para um comando controlado. O arquivo fictício foi renomeado após a confirmação. As tentativas por reprodução de voz sintética ficaram sem transcrição.
- O checkout local tinha nove arquivos Swift não versionados com sufixo `2.swift`. A compilação do pacote no checkout detectou redeclarações. A validação da revisão versionada usou uma cópia temporária, e os arquivos locais foram preservados.

## Incrementos da v0.8

- A revisão identificou nove cópias locais `2.swift` com conteúdo idêntico a revisões anteriores do Git. Como o Xcode e o SwiftPM descobrem fontes nas pastas do projeto, essas cópias causavam declarações duplicadas. Os arquivos foram arquivados fora do checkout. A suíte do StogyCore voltou a passar no checkout com 71 testes.
- O archive Release local foi identificado como Stogy 0.8.0, build 1, com binário para Apple Silicon e Intel e macOS mínimo 26.6. A assinatura ad hoc foi verificada com Hardened Runtime. O app tem apenas App Sandbox, acesso de leitura e escrita a Downloads e às pastas escolhidas, e bookmarks com escopo do app.
- A revisão das operações conferiu a exigência de aprovação, a revalidação entre prévia e execução e a proteção de nomes ocupados no núcleo. Os testes do painel e do histórico passaram contra o StogyCore de Release com arquivos fictícios e Lixo simulado. A prova com App Sandbox confirmou a busca autorizada e o bloqueio após revogação.
- O desenvolvimento segue no Mac Apple Silicon disponível, com o código-fonte versionado no GitHub. A distribuição assinada e a validação em outro Mac foram adiadas. O archive inclui um binário Intel que ainda precisa ser validado em hardware compatível.

### Preparação da assinatura para distribuição

- Xcode 27.2 e `notarytool` 1.1.4 estavam disponíveis. O archive 0.8.0 (1) teve a assinatura local verificada antes e depois de gerar e extrair um ZIP de teste. Foram conferidos binário universal, Hardened Runtime, App Sandbox e macOS mínimo 26.6.
- O Mac apresentou zero identidades locais **Developer ID Application**. O `syspolicy_check distribution` apontou assinatura ad hoc e ausência de ticket. A assinatura de distribuição, o envio à Apple e a instalação em outro Mac seguem pendentes. O [roteiro da beta](README.md#assinar-e-notarizar-a-beta-no-xcode) cobre a configuração e a verificação seguinte.

### Após a prévia v0.8.0

- INT-01 e INT-03 implementados. Comandos escritos e em linguagem natural compartilham a comparação de nomes completos. O nome literal tem prioridade, destinos empatados exigem escolha e origens empatadas bloqueiam a prévia.
- Validação no macOS 27.2.1 (arm64) com Xcode 27.2. Build Debug e 76 testes do StogyCore passaram. O smoke do painel verificou acentos, caixa, prioridade literal, seleção de destino, bloqueio de origem ambígua e Esc com arquivos fictícios. A primeira execução parou no cenário de renomeação em linguagem natural e a repetição em terminal dedicado passou. A rota de linguagem natural foi testada com interpretação injetada.

- INT-05 implementado para mover, copiar, renomear e enviar ao Lixo. Enter aceita nomes completos com espaços e aspas opcionais em cada nome. Se houver mais de uma divisão possível com “para”, o painel pede aspas e permite editar o comando com Esc.
- Validação do INT-05 no Mac com arquivos fictícios e Lixo simulado. Build Debug, 80 testes do StogyCore e seis smoke tests passaram. No painel, `mova P2.JPEG para fisico química` abriu a prévia de `p2.jpeg` em `Físico Química`. Os testes também cobriram T05 e T06, aspas tipográficas, correção de entrada incompleta e bloqueio de confirmação pelo Enter simples.

- INT-02 ampliado implementado. Em Downloads, a busca prioriza o nome completo e depois o nome sem a última extensão. Empates e trechos parciais, mesmo com uma única sugestão, exigem escolha com ↑/↓ e Enter antes da prévia. Se o destino também for ambíguo, a escolha da pasta vem em seguida. Esc descarta a seleção e permite editar o pedido. Mover e copiar preservam o nome real. Renomear usa o novo nome exatamente como informado.
- Validação do INT-02 com arquivos fictícios e Lixo simulado no Mac. Build Debug, 83 testes do StogyCore e seis testes de integração passaram na rodada final. T03, T04 e T29 cobriram nome-base único, empate entre extensões e nomes com pontos. O painel também verificou a seleção entre `p2_25.jpeg` e `p2_2027.jpeg`, pastas homônimas, cancelamento, renomeação sem extensão no destino e cópia só após aprovação. A primeira execução parou por falta de foco no campo de destino antes desses cenários. A repetição e a rodada final passaram.
- Em uma verificação separada com Foundation Models, o interpretador anterior recusou `Copie p2_25 para Compiladores` com e sem ponto final. Após incluir um exemplo sem extensão nas instruções, os cinco pedidos fictícios de movimentação e cópia produziram as ações e os candidatos esperados. Essa amostra usou texto, sem executar operações.

### PERM-01 · Acesso persistente a Downloads

- Antes, o launcher tentava listar Downloads diretamente pela permissão estática do sandbox. A versão em desenvolvimento remove essa permissão e guarda a seleção explícita do macOS em um bookmark próprio em Application Support. A autorização de origem fica separada dos destinos. Listagem, prévia, execução e histórico reabrem o acesso e o encerram com `defer`. O StogyCore confere a identidade da pasta e renova o registro se necessário. [Acesso persistente no App Sandbox](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)
- No macOS 27.3 com Xcode 27.2, passaram o build Debug, os 83 testes do núcleo e a verificação da assinatura ad hoc do archive Release universal com Hardened Runtime. O archive tem App Sandbox, leitura e escrita em itens selecionados pelo usuário e bookmarks do app.
- T10 em pasta temporária. Em uma prova isolada com o código de Downloads e os entitlements do archive, o primeiro processo recebeu a pasta fictícia via Abrir do macOS e salvou o bookmark. Um segundo processo, sem receber a pasta, começou com acesso bloqueado. Em três ciclos conseguiu listar o arquivo e abri-lo para escrita, manteve o controle externo bloqueado e perdeu o acesso ao final. No painel, a abertura e o cancelamento do seletor nativo foram testados separadamente. O teste forneceu a URL fictícia à rotina de autorização para verificar filtro e reabertura.
- T11 com dados fictícios e Lixo simulado. Verificados pasta homônima, metadado de caminho desatualizado, registro corrompido, pasta movida e substituída e remoção do bookmark antes da execução e do desfazer. Nenhuma operação bloqueada modificou os arquivos.
- Os seis testes de integração passaram. O alias de diretório temporário do macOS foi recusado pela proteção contra links, por isso os testes de bookmark usam diretórios temporários exclusivos na pasta pessoal. Houve falhas intermitentes de seleção e edição no teste gráfico. Após esperar pela listagem e dar tempo ao AppKit para atualizar a tela entre eventos simulados, o painel passou duas vezes seguidas.
- QA pendente em ambiente de distribuição. Autorizar Downloads pelo seletor em uma conta de teste, encerrar e reabrir o mesmo app, reiniciar o Mac e verificar que não há novo pedido. Conferir o comportamento ao revogar a permissão nos ajustes de privacidade do macOS. Não foram alterados os ajustes de privacidade nem utilizada a pasta Downloads pessoal.

### INT-04 · Comandos em português e inglês

- O interpretador de comandos escritos reconhece os dois idiomas com Enter e produz o mesmo `FileCommand`. O launcher adapta o exemplo ao verbo e mantém os erros e as confirmações em português. O pedido em linguagem natural (⌥Enter) usa as instruções bilíngues do Foundation Models. As duas rotas compartilham a busca nas pastas autorizadas, o tratamento de ambiguidades e a prévia. O escopo continua sendo um arquivo por vez, com origem em Downloads.
- No Mac, build Debug e 86 testes do StogyCore passaram. Nos seis testes de integração com arquivos fictícios e Lixo simulado, o painel verificou T07 (`move p2.jpeg to Compiladores`), prévias equivalentes para as quatro ações, nomes com espaços e acentos, ambiguidade de arquivo e destino, cancelamento e cópia após aprovação. Enter simples não executou a prévia. O Lixo continuou exigindo o botão destrutivo.
- Medição independente do interpretador local no teste `NaturalTransferSmoke --with-model`, com 83 pedidos fictícios e sem executar operações. Uma rodada por versão no mesmo Mac. A tabela conta acertos de ação e nomes em pedidos válidos separadamente das recusas corretas. A interpretação injetada no teste gráfico não entra nessas métricas.

| Idioma | Válidos antes | Válidos agora | Recusas antes | Recusas agora |
|---|---:|---:|---:|---:|
| PT-BR | 17/34 | 21/34 | 25/25 | 25/25 |
| EN | 5/11 | 6/11 | 12/13 | 13/13 |

O caso `Please move receita.pdf from Desktop to Bolos.` passou indevidamente pela interpretação anterior e agora foi recusado. O teste do modelo não acessa arquivos. A amostra inclui regressões em pedidos válidos, como `Please change the name of guia.pdf to Guia final.pdf.`. O modelo recusou `Move p2.jpeg to Compiladores` nas duas rodadas. O comando escrito com Enter passou no painel. Para formatos conhecidos, preferir Enter. A precisão da linguagem natural ainda exige trabalho no AI-01 antes da v1.0.

### AI-01 · Interpretação híbrida em português e inglês

Em **⌥Enter**, o interpretador reconhece verbos, expressões de cortesia e conectivos comuns e reaproveita o parser de `FileCommand`. Aspas preservam nomes que contêm palavras do comando. Um conflito detectado pelas regras interrompe a interpretação para edição. Só uma formulação desconhecida segue para o Foundation Models local. As duas rotas validam ação e nomes contra o texto original. **Enter** mantém os comandos escritos. A resolução de caminhos, a escolha de candidatos, a prévia e a execução aprovada continuam independentes da IA.

**Comparação no Mac em 21/12/2026.** Apple M1, macOS 27.3, Xcode e SDK macOS 27.2. `SystemLanguageModel.default` disponível, com suporte informado para pt-BR e en-US. Os [83 pedidos fictícios](Tests/NaturalTransferSmoke.swift) do INT-04 foram repetidos sem consultar o sistema de arquivos. Um acerto válido exige igualdade da ação, arquivo e destino ou novo nome. As recusas corretas são contadas à parte. O [README](README.md#desenvolvimento) mostra como repetir a comparação com `--model-only` e `--with-model`.

| Idioma e rota | Mover | Copiar | Renomear | Lixo | Recusas | Chamadas ao modelo | Mediana | p95 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| PT-BR · INT-04 | 5/10 | 6/8 | 5/8 | 5/8 | 25/25 | 59 | 2.614 ms | 5.821 ms |
| PT-BR · Híbrido 1 | 10/10 | 8/8 | 8/8 | 8/8 | 25/25 | 2 | 1,29 ms | 3 ms |
| PT-BR · Híbrido 2 | 10/10 | 8/8 | 8/8 | 8/8 | 25/25 | 2 | 1,39 ms | 3 ms |
| EN · INT-04 | 1/3 | 2/3 | 1/2 | 2/3 | 13/13 | 24 | 2.424 ms | 3.112 ms |
| EN · Híbrido 1 | 3/3 | 3/3 | 2/2 | 3/3 | 13/13 | 1 | 0,74 ms | 3 ms |
| EN · Híbrido 2 | 3/3 | 3/3 | 2/2 | 3/3 | 13/13 | 1 | 0,72 ms | 2 ms |

- Acertos válidos passaram de 27/45 para 45/45. As recusas permaneceram em 38/38. As regras decidiram 80/83 casos. O modelo recebeu `Na pasta Receitas, guarde bolo.txt.` e duas perguntas sobre tamanho de arquivo, que recusou.
- `Move p2.jpeg to Compiladores` e `Please change the name of guia.pdf to Guia final.pdf.` passaram a produzir a intenção esperada. As duas rodadas exploratórias acertaram 82/83. A falha em `Dê o nome guia-final.md ao arquivo guia.md.` motivou uma regra para o novo nome antes do atual. A amostra orientou os ajustes, portanto o resultado mede regressões nesse conjunto. Ampliar a avaliação com frases inéditas antes da v1.0.
- Tempos só da interpretação, com pedidos válidos e recusas. Como menos de 5% dos pedidos foram delegados, o p95 híbrido deixa de fora as consultas mais lentas. Frases livres ainda dependem do modelo e podem levar segundos. Não foram isolados o carregamento a frio, o consumo de energia e a memória. A decisão é manter o modelo local como complemento das regras, sem outro runtime.
- Validação com arquivos fictícios em pastas temporárias e Lixo simulado. Build Debug, 86 testes do StogyCore e seis testes de integração. O teste do painel apresentou falhas intermitentes de tempo de resolução e filtro. Passou duas vezes seguidas após aguardar a listagem e o filtro e editar o próximo pedido com Esc, mantendo o painel aberto entre comandos. Foram exercitados seleção de origem e destino ambíguos, prévia com nome atual e novo, Esc, cópia após ⌘Enter e Lixo apenas pelo botão. Também foram verificados pedidos fora da amostra e indisponibilidade simulada do modelo. Não houve teste de voz com microfone nesta etapa.
- Correção de regressão em ⌥Enter. O filtro de origem interpretava `de o nome` como uma origem externa. Com nomes fictícios, `de`, `DE` e `Dê` produziram a mesma renomeação sem IA. As 80 decisões locais passaram e as três delegações permaneceram iguais. A prévia preservou `Avaliação final.jpeg`, e Esc manteve o original. O teste gráfico passou na repetição após uma falha de entrada do filtro de Downloads.

### PERM-02 · Gerenciamento de pastas autorizadas

- **Configurar pastas** mostra Downloads como origem e as pastas de busca e destino por caminho. O seletor nativo aceita múltiplas pastas. Cada cadastro mantém ID e bookmark próprios. Repetições são sinalizadas sem descartar as novas seleções válidas. Reautorizar exige o mesmo caminho. Revogar remove apenas o registro no Stogy e preserva arquivos e acessos independentes, inclusive os concedidos por uma pasta superior.
- Em destino ausente, **Autorizar destino…** exige seleção explícita de uma pasta com o nome pedido. Cancelar conserva o texto. Autorizar volta à edição, sem executar nem aprovar. A prévia continua mostrando os caminhos, e a confirmação reabre os escopos de origem e destino. Downloads permanece a origem das operações até OPS-01.
- Busca e destinos incluem subpastas pelos critérios existentes. Falhas de resolução ou volumes desconectados deixam o registro indisponível, com opção de reautorizar ou revogar. Um registro ilegível pode ser revogado e cadastrado de novo. Sem abertura automática de volumes ou permissões adicionais. iCloud, unidades externas, pastas protegidas e reinício do Mac continuam pendentes de validação.
- Mac, build Debug com App Sandbox, 86 testes do StogyCore e seis testes de integração com diretórios temporários, arquivos fictícios e Lixo simulado. O painel verificou abertura e cancelamento do seletor múltiplo e do seletor único contextual. As seleções de teste foram entregues ao código de cadastro. Cobertos nomes iguais, duplicação, reabertura, troca de caminho recusada, autorização contextual com o texto preservado, cadastro corrompido e revogação entre prévia e confirmação sem movimentação. Houve uma espera excedida no teste novo e uma falha intermitente ao cancelar o diálogo de conflito. Duas repetições completas do painel passaram em sequência.
- Prova temporária assinada localmente com App Sandbox e o mesmo armazenamento. O macOS abriu duas pastas fictícias homônimas no primeiro processo. Um segundo processo, sem nova seleção, leu cada arquivo apenas dentro do respectivo escopo. Após revogar uma pasta, o outro acesso permaneceu válido e uma pasta vizinha continuou bloqueada. A prova usou a abertura pelo sistema. A seleção manual na versão distribuída segue pendente.

### OPS-01 · Origem explícita entre pastas autorizadas

- O comando separa arquivo, origem opcional e destino ou novo nome. Exemplos em português e inglês incluem `mova prova.pdf de Faculdade para Projetos` e `copy prova.pdf from Faculdade to Projetos`. Renomear e enviar ao Lixo aceitam a mesma origem. Sem origem indicada, o painel informa o padrão Downloads. Com origem explícita, nenhuma falha de resolução leva a uma busca em Downloads.
- O launcher resolve pastas pelo nome completo entre cadastros e subpastas autorizadas. Downloads tem acesso próprio. Em caso de dúvida, a pessoa escolhe primeiro a origem pelo caminho, depois o arquivo e o destino. Autorizar uma pasta ausente devolve o comando à edição. A prévia usa os caminhos reais, Enter simples não executa e o Lixo exige o botão destrutivo.
- A seleção e a prévia conservam a autorização de origem. A confirmação reabre as autorizações necessárias e o núcleo revalida o plano aprovado. O histórico SwiftData guarda um identificador opcional para revalidar o desfazer. Um registro fictício criado com o esquema anterior foi reaberto com a origem padrão preservada.
- Validação no Mac com arquivos fictícios em pastas temporárias e Lixo simulado. Build Debug, 87 testes em seis suítes do StogyCore e seis integrações aprovados. Cobertos origem homônima, nome parcial, teclado, cancelamento, autorização contextual, pasta vazia, arquivo apenas em subpasta, pastas iguais, colisão, revogação e as quatro operações com desfazer após reabertura sem acesso a Downloads. Em uma rodada do painel faltou foco ao sair das configurações. Após aguardar o foco antes da digitação no teste, duas repetições completas passaram.
- Prova temporária assinada localmente com App Sandbox. O macOS abriu duas pastas de teste no primeiro processo. No segundo, a cópia entre elas só apareceu após confirmar a prévia e preservou o original. Revogar a origem após a prévia bloqueou a renomeação. Uma terceira pasta permaneceu inacessível.
- As regras locais de ⌥Enter passaram em 57 casos em português e 23 em inglês. Cinco casos antes recusados passaram a exigir origem explícita. Três frases ficaram reservadas ao modelo, sem medir o Foundation Models ou o microfone nesta rodada. Para outras formulações com origem, prefira a sintaxe do README. O escopo é um arquivo regular direto por operação. Seleções em lote e filtros ficam para OPS-02.

### OPS-02 · Seleção explícita de arquivos para mover e copiar

- O comando representa os nomes na ordem digitada e aceita listas com vírgulas, `e` e `and`. Aspas protegem separadores literais. Origem e destino são comuns. Enter e as regras locais de ⌥Enter produzem a mesma seleção. Um nome parcial ou ambíguo exige escolha para aquele item. Um arquivo ausente ou repetido bloqueia a revisão.
- A prévia rolável mostra quantidade, caminhos e nomes finais. Esc invalida a seleção. O botão com a quantidade ou ⌘Enter confirma somente o plano revisado. A revalidação da lista inteira antecede a primeira alteração. Cada item reabre as permissões e usa a execução exclusiva do núcleo. O lote não é atômico. Uma falha durante a execução preserva os sucessos e permite prosseguir com os demais itens. Resultado por arquivo, histórico e desfazer individuais.
- Mac, dados fictícios. Passaram 89 testes do StogyCore em seis suítes. As regras locais acertaram 57 casos em português e 23 em inglês, com três frases reservadas ao modelo. Três antigos casos de recusa agora esperam uma lista. O compilador Swift verificou os tipos de todos os arquivos do app com as macros reais. A revisão automática de permissões expirou no build Debug do Xcode, que permanece pendente.
- OperationHistorySmoke passou com SwiftData, bookmarks de pastas temporárias, arquivos fictícios e Lixo simulado. Verificados dois esclarecimentos seguidos, cancelamento, ausência, duplicidade, alteração do último arquivo, colisão antes e depois da prévia, revogação e cópia confirmada uma vez. Num movimento de três arquivos, uma colisão introduzida após o primeiro preservou o conteúdo concorrente. Os dois sucessos foram registrados e desfeitos individualmente.
- O cenário OPS-02 de PanelSmoke passou em três execuções, com seleção do segundo arquivo pelas setas, cancelamento por Esc, Enter protegido e confirmação por ⌘Enter. A suíte gráfica completa ficou pendente. A verificação de foco de checkPanel falhou no primeiro ciclo. Na reprodução isolada, o processo estava inativo e o painel visível com editor, mas não era a janela ativa reportada por NSApp. Aguardar o foco e pedir ativação no teste não resolveu. Conferir manualmente a abertura pelo atalho a partir de outro app e a rolagem de uma lista longa.
- Sem teste de voz ou do modelo real. Após validar o painel no Mac, a proposta é iniciar a seleção por quantidade e recência. Filtros, renomeação e Lixo em lote permanecem separados.

### OPS-02 · Seleção por quantidade e recência

- Mover e copiar aceitam quantidades inteiras positivas em algarismos ou de um a dez por extenso, em português e inglês. Enter e as regras locais de ⌥Enter reconhecem pedidos como `mova os últimos 4 arquivos baixados para Receitas` e `copy the last two files from Curso to Backup`. A seleção por recência é distinta da lista de nomes. O modelo não escolhe os arquivos.
- A origem padrão continua sendo Downloads. Só entram arquivos regulares visíveis diretamente na pasta autorizada. A ordem é decrescente por data de adição à pasta, usando a última modificação quando falta a primeira. Em empate, ordem crescente do nome pelos bytes UTF-8. Itens sem data utilizável ficam disponíveis por nome.
- A prévia mostra o critério e a data de cada arquivo. Se faltarem itens, o aviso compara a quantidade disponível com a pedida. O botão confirma a quantidade real, inclusive um único item. Sem arquivos elegíveis, o pedido é interrompido. A confirmação revalida o plano já exibido, sem recalcular a seleção.
- Validação no Mac com arquivos fictícios em diretórios temporários e Lixo simulado. Build Debug aprovado com App Sandbox e bookmarks na assinatura. Passaram 92 testes do StogyCore em seis suítes e as seis integrações do README. Regras locais com 57/57 casos em português e 23/23 em inglês. Dois antigos casos de recusa passaram a exigir recência. Três frases ficaram reservadas ao modelo. Sem avaliação do modelo real ou do microfone.
- O painel passou pelos dois ciclos de foco, Esc, Enter, quantidade insuficiente e escolha de destino homônimo. Após melhorar o erro de quantidade, uma asserção ainda esperava uma dica sobre aspas. A verificação passou a exigir a orientação de quantidade para zero e ausência do número. A repetição completa do painel passou. O teste de histórico cobriu origem vazia, conflito após prévia, chegada de um terceiro arquivo sem alterar os dois revisados, desfazer individual e cópia de quatro arquivos quando foram pedidos oito.
- O próximo incremento proposto para OPS-02 é selecionar todos os arquivos regulares diretamente na origem. Filtros por tipo e operações em lote de renomeação ou Lixo ficam em incrementos próprios.

### OPS-02 · Todos os arquivos diretamente na origem

- Enter e ⌥Enter reconhecem pedidos de movimentação e cópia em português e inglês. O comando `mova todos os arquivos da pasta Faculdade para Projetos` usa a pasta autorizada indicada. Sem origem, vale a autorização de Downloads. Nomes entre aspas continuam literais.
- A seleção usa a [listagem direta do FileManager](https://developer.apple.com/documentation/foundation/filemanager/contentsofdirectory%28at%3Aincludingpropertiesforkeys%3Aoptions%3A%29). A localização de pastas autorizadas por nome continua independente. Só entram arquivos regulares visíveis da origem escolhida, inclusive sem data. A prévia informa o escopo, os caminhos, a quantidade e os nomes. A confirmação revalida os itens exibidos sem incluir chegadas posteriores.
- Validação no Mac com dados fictícios em pastas temporárias e Lixo simulado. Build Debug aprovado com App Sandbox e bookmarks na assinatura. Passaram 95 testes do StogyCore em seis suítes e as seis integrações do README em executáveis de teste separados. Regras locais com 57/57 casos em português e 23/23 em inglês, além dos exemplos novos fora do conjunto de comparação. Três frases reservadas ao modelo. Sem avaliar o modelo real ou o microfone.
- PanelSmoke verificou origem e destino homônimos, origem padrão, singular, Enter protegido e Esc. OperationHistorySmoke verificou pasta sem arquivos elegíveis, subpasta com conteúdo, oculto, link simbólico, arquivo sem extensão, colisão após a prévia, cópia de dois arquivos, desfazer individual e movimentação de três depois de renovar a prévia.
- Para validar manualmente, crie duas pastas de teste, autorize ambas e coloque dois arquivos fictícios na origem e um terceiro numa subpasta. Confira os dois nomes na prévia, cancele e repita. Crie outro arquivo direto antes de confirmar a cópia. Só os dois da prévia devem aparecer no destino.
- O próximo incremento proposto para OPS-02 é a seleção por tipo de arquivo. Renomear e enviar ao Lixo continuam restritos a um arquivo por vez.

### OPS-02 · Seleção por tipo de arquivo

- Mover e copiar aceitam um filtro por comando em português e inglês. O caso T14 é `copie todos os PDFs de X para Y`. Enter e as regras locais de ⌥Enter geram a mesma seleção. Um pedido de grupo desconhecido não é delegado ao modelo para escolher um arquivo.
- O filtro considera a última extensão sem distinguir maiúsculas de minúsculas. Aceita extensões explícitas com ponto e caracteres alfanuméricos ASCII, formas comuns como PDFs e PNGs e as categorias imagens, vídeos e áudios. Para categorias, o app consulta o [UTType da extensão no macOS](https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/init%28filenameextension%3Aconformingto%3A%29). A classificação depende do nome e não valida o conteúdo.
- A origem padrão continua sendo Downloads autorizada. O filtro usa a listagem direta de arquivos regulares visíveis e exclui links simbólicos. A prévia mantém o critério após o esclarecimento de pastas homônimas e identifica filtro e origem se não houver resultados. Ao confirmar, apenas os planos exibidos são revalidados.
- Validação no Mac com dados fictícios em pastas temporárias e Lixo simulado. Build Debug aprovado com App Sandbox e bookmarks na assinatura. Passaram 98 testes em seis suítes do StogyCore e as seis integrações em executáveis separados. As regras locais passaram em 57/57 casos em português e 23/23 em inglês. O caso em inglês que exigia recusar a cópia de PDFs agora exige a seleção por extensão com origem e destino corretos. Três frases ficaram reservadas ao modelo. Sem testar microfone ou Foundation Models real.
- PanelSmoke verificou seleção vazia, destino homônimo, singular, Enter protegido e Esc. DownloadsSmoke cobriu extensões mistas, categorias, arquivos sem extensão, diretório com sufixo .pdf, link, oculto e subpasta. OperationHistorySmoke verificou que um conflito no segundo PDF bloqueia o lote, que só os dois PDFs revisados são copiados mesmo com a chegada de um terceiro e que os originais permanecem intactos. O teste desfez as cópias individualmente e moveu apenas as duas imagens.
- Validação manual sugerida com pastas temporárias X e Y. Em X, crie `p2.pdf`, `Prova.final.PDF`, `p2.jpeg` e `p2.pdf.txt`. Autorize ambas, execute o pedido do T14 e confira a indicação de extensão e a lista com dois itens. Cancele, revise de novo e confirme. Confira os dois PDFs em Y e os quatro originais em X.
- O próximo incremento sugerido para OPS-02 é a renomeação em lote com uma regra explícita, prévia individual e verificação de colisões entre os novos nomes. Lixo em lote fica para uma entrega separada.

### OPS-02 · Renomeação em lote por numeração

- Enter e as regras locais de ⌥Enter reconhecem listas, quantidades recentes, grupos por tipo e todos os arquivos diretos em português e inglês. Exemplo de revisão com `renomeie todos os PDFs de Faculdade para Aula-##`. A sequência `Aula-01, Aula-02...` representa a mesma regra. Sem regra explícita, o lote é recusado. O modelo não escolhe a numeração.
- A numeração começa em 1, na ordem da lista digitada ou da seleção por data. Cada `#` soma uma posição à largura mínima. A última extensão mantém a grafia original. A prévia mostra a pasta comum e cada par de nomes, inclusive quando o filtro encontra só um arquivo.
- O Stogy prepara cada plano na pasta de origem e verifica os destinos. Um nome já em uso bloqueia o lote, inclusive se pertencer a outra origem da seleção. A confirmação revalida os planos antes da primeira alteração. Cada renomeação repete as verificações e usa [renameatx_np com RENAME_EXCL](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/man/man2/rename.2#L138-L150) para impedir substituições. Uma falha durante a execução pode produzir resultado parcial. Os demais itens mantêm seus números e cada sucesso tem seu próprio histórico.
- Validação no Mac com arquivos fictícios em diretórios temporários e Lixo simulado. Após corrigir a importação de Foundation nos novos testes, passaram 102 testes do StogyCore em seis suítes. Build Debug aprovado com App Sandbox e bookmarks na assinatura. Seis integrações executadas em programas de teste separados. Regras locais com 57/57 casos em português e 23/23 em inglês, além dos novos comandos de lote. Três frases reservadas ao modelo. Sem avaliar o microfone ou o Foundation Models real.
- PanelSmoke cobriu pastas homônimas, filtro de PDFs, pares de nomes, cancelamento, Enter protegido e ⌘Enter. OperationHistorySmoke verificou colisão antes e depois da prévia, troca do último arquivo e revogação do acesso. Uma colisão depois do primeiro sucesso preservou o destino ocupado e permitiu renomear o terceiro. Só os dois sucessos foram registrados e ambos puderam ser desfeitos. Com uma única imagem na prévia, o padrão gerou `Image-001.PNG` e uma imagem que chegou depois manteve o nome original.
- Para validar manualmente em uma pasta temporária autorizada, crie `B.PDF` e `A.txt`. Peça `renomeie B.PDF e A.txt de Semestre para Aula-##`, usando o nome da pasta de teste. Confira `B.PDF → Aula-01.PDF` e `A.txt → Aula-02.txt`. Cancele, revise novamente e confirme. Verifique as duas entradas no histórico e restaure um nome.
- O próximo incremento sugerido para OPS-02 é o envio ao Lixo em lote com lista completa, confirmação destrutiva própria e testes com Lixo simulado.

### OPS-02 · Envio ao Lixo em lote

- `FileCommand` e as regras locais de `NaturalTransferInterpreter` aceitam listas, recência, tipo e todos os arquivos diretamente na origem em português e inglês. A seleção do lote não depende do modelo. Foram corrigidos dois casos na interpretação, o acesso a uma captura de destino inexistente na gramática do Lixo e a leitura de “de vez” como se indicasse uma pasta chamada “vez”.
- `TransferPreviewView` mostra a origem, a quantidade efetiva, o alcance e a lista rolável. O destino aparece como Lixo do macOS porque [FileManager.trashItem](https://developer.apple.com/documentation/foundation/filemanager/trashitem%28at%3Aresultingitemurl%3A%29) informa o caminho final ao concluir a operação. `SearchPanel` usa [ButtonRole.destructive](https://developer.apple.com/documentation/swiftui/buttonrole/destructive) sem atalho. `FolderPicker` exige a confirmação destrutiva também ao receber a ação.
- `FolderPicker` prepara um `TrashPlan` por item e mantém a lista da prévia. Se o acesso for revogado ou uma origem for substituída antes do início, o lote é interrompido. O executor repete a verificação por arquivo. Uma falha durante o envio não desfaz os itens já enviados. O resultado identifica cada falha e o histórico registra os sucessos para restauração individual, sujeita a nova validação.
- Validação no Mac com arquivos fictícios em pastas temporárias e Lixo simulado. Passaram 106 testes do StogyCore em seis suítes e seis integrações em executáveis separados. Build Debug aprovado com App Sandbox, bookmarks e acesso de leitura e escrita aos itens selecionados na assinatura. Regras locais com 57/57 casos em português e 23/23 em inglês, além dos novos cenários. Três frases reservadas ao modelo. Sem testar o Lixo pessoal, o microfone ou o Foundation Models real.
- T28 em PanelSmoke verificou 3 arquivos de 5 pedidos, filtro com resultado único, Esc, bloqueio de Enter e ⌘Enter e confirmação de dois PDFs pelo botão. OperationHistorySmoke verificou pasta sem elegíveis, nome ausente, duplicidade, cancelamento, acesso revogado e troca do último arquivo antes de começar. Durante a execução, uma recusa do Lixo simulado e uma substituição de arquivo resultaram em 2 sucessos de 4. Os dois foram restaurados individualmente. Arquivos posteriores, ocultos, subpastas e links ficaram intactos.
- Para revisar sem executar, autorize uma pasta temporária chamada `Aulas` com `A.pdf`, `B.PDF`, `C.txt` e uma subpasta com outro PDF fictício. Digite `envie todos os PDFs de Aulas ao Lixo`. Confira os dois PDFs diretos e o botão **Enviar 2 arquivos ao Lixo**. Pressione ⌘Enter e confira que a revisão permanece aberta. Cancele com Esc.
- Próximo incremento sugerido após validação do OPS-02. UX-01 permite iniciar uma nova ação após o resultado sem fechar o launcher.

### UX-01 · Nova ação sem fechar o launcher

- O rodapé de resultado só oferecia **Concluir**, que dispensava o painel. Agora **Nova ação** volta à entrada na mesma janela após sucesso individual, lote ou resultado parcial. **Concluir** e Esc continuam fechando o painel. Erros antes da execução permitem editar o pedido.
- `SearchPanel.startNewAction()` reaproveita a abertura do launcher sem reposicionar a janela visível. `DownloadPicker.reload` atualiza a lista e limpa a seleção. `setScreen(.downloads)` descarta a revisão, usa `FolderPicker.clearDestinations` para remover filtros e candidatos e solicita o foco com [NSWindow.makeFirstResponder](https://developer.apple.com/documentation/appkit/nswindow/makefirstresponder%28_%3A%29). As autorizações e o histórico permanecem. A próxima operação exige nova prévia e confirmação.
- T22 em `PanelSmoke` verificou por cliques a mesma janela ativa, posição e tamanho preservados, campo vazio pronto para digitação e Downloads atualizado. A primeira rodada esperava nova autorização apesar de o teste já ter autorizado Downloads. Corrigida a asserção para exigir os dois arquivos da pasta sem solicitar acesso. Duas rodadas completas do painel passaram, a última também com Esc no resultado e ⌘Enter sem repetir o plano anterior.
- Após um envio parcial de 1 de 2 itens ao Lixo simulado, o arquivo que permaneceu na origem foi renomeado com prévia e confirmação próprias. A sequência gerou cinco registros de sucesso. As prévias de desfazer foram conferidas por arquivo. **Concluir** fechou o painel.
- Validação no macOS 27.3 com Xcode 27.2. `xcrun swift test --package-path StogyCore` passou em 106 testes de seis suítes. `xcodebuild` Debug aprovado com App Sandbox e bookmarks na assinatura. As seis integrações do README passaram em executáveis separados, usando arquivos fictícios temporários e Lixo simulado. Sem testar o microfone ou o Foundation Models real.
- Verificação manual sugerida no app assinado. Autorize uma pasta temporária chamada `Aulas` com dois arquivos fictícios. Confirme `renomeie A.txt de Aulas para Aula.txt`. Clique em **Nova ação** e digite `renomeie B.txt de Aulas para Lista.txt` sem clicar no campo. Verifique o par de nomes, confirme e use **Concluir**. Confira os dois registros no histórico.
- Próximo incremento sugerido após validação deste fluxo é o UX-02, com atalhos por estado, proteção contra repetição e indicações no rodapé.

### UX-02 · Navegação pelo teclado

- A tela de resultado consumia Enter sem iniciar outra ação. `SearchPanel.sendEvent` agora encaminha Return ou Enter numérico sem modificadores para `startNewAction()` apenas no resultado. Consome o evento antes de voltar ao editor. A escolha entre candidatos continua usando setas e Enter. Esc cancela a etapa atual ou fecha o painel. A composição de texto continua no editor nativo.
- O painel ignora repetições automáticas de Enter, Esc e das combinações de abertura com [NSEvent.isARepeat](https://developer.apple.com/documentation/appkit/nsevent/isarepeat). As setas podem repetir. Uma confirmação exige um evento distinto de ⌘Enter numa prévia não destrutiva válida. `FolderPicker.confirmReview` continua protegendo a operação em curso. O Lixo mantém o botão destrutivo sem atalho.
- `LauncherShortcutButton` mostra a tecla e informa a combinação às tecnologias assistivas. Os botões do rodapé e das configurações usam o mesmo componente. A busca mostra ⌘F no cabeçalho. Durante a execução o painel mostra o progresso sem oferecer cancelamento. Na inspeção da entrada em 640 × 416 pontos, ajustamos a dica do campo e os rótulos para que coubessem em uma linha nos temas claro e escuro.
- Validação no macOS 27.3 com Xcode 27.2. `xcrun swift test --package-path StogyCore` passou em 106 testes de seis suítes. `xcodebuild` Debug aprovado com App Sandbox e bookmarks na assinatura. As seis integrações do README passaram em executáveis separados com arquivos fictícios temporários e Lixo simulado. Regras locais com 57/57 casos em português e 23/23 em inglês. Sem testar áudio ou o Foundation Models real.
- T19 a T22 em `PanelSmoke` cobriram dois comandos sem mouse, prévias independentes, seleção, cancelamento, bloqueio de repetição, ⌘Enter duplicado durante a execução, Enter numérico e nova ação com foco após sucesso e falha parcial. Eventos de teclado sintetizados no painel também verificaram ⌘F, ⌘O e ⌘vírgula. T28 confirmou que Enter e ⌘Enter continuam sem aprovar envios ao Lixo.
- Validação manual sugerida no app assinado com teclado físico e VoiceOver. Abra pelo atalho global, digite `renomeie A.txt de Aulas para B.txt` usando uma pasta temporária autorizada e segure Enter. Revise e confirme com ⌘Enter. Solte as teclas, pressione Enter no resultado e digite o pedido inverso. Confira a nova prévia e cancele com Esc.
- Próximo incremento sugerido da etapa F é o UI-01, com caminhos compactos e detalhes acessíveis pelo teclado. Autocompletar com Tab pertence ao UX-03.

### UI-01 · Caminhos compactos e detalhes pelo teclado

- `PathSummary` em `LauncherAppearance.swift` usa os componentes das URLs para gerar rótulos curtos. Pastas irmãs dispensam o prefixo compartilhado. Sufixos iguais ganham níveis adicionais e os caminhos em `/Volumes` incluem o volume. A apresentação preserva as URLs usadas pelo StogyCore.
- `DownloadPicker`, `AuthorizedFileSearch` e `FolderPicker` exibem o contexto da seleção. `TransferPreviewView` agrupa pastas comuns no lote e preserva os nomes antigo e novo na renomeação. A prévia de desfazer também oferece a consulta, inclusive ao original preservado de uma cópia.
- `SearchPanel` abre os detalhes com ⌘I e conserva o estado ao receber Esc. `FolderPicker` bloqueia a confirmação enquanto a consulta está aberta. A interface integra [NSTextView.scrollableTextView()](https://developer.apple.com/documentation/appkit/nstextview/scrollabletextview%28%29) ao SwiftUI com `NSViewRepresentable` para rolagem e [seleção de texto](https://developer.apple.com/documentation/appkit/nstext/isselectable) em modo de leitura.
- Validação no macOS 27.3 com Xcode 27.2. `xcrun swift test --package-path StogyCore` passou em 106 testes de seis suítes. Build Debug com `xcodebuild` aprovado. Assinatura conferida com App Sandbox, bookmarks do app e leitura e escrita nos itens escolhidos. As seis integrações do README passaram com arquivos fictícios temporários e Lixo simulado.
- T26 em `PanelSmoke` verificou nomes iguais, subpastas com caminho longo, URLs de volumes simulados, Downloads, busca, configuração, cópia individual e em lote, renomeação e envio ao Lixo. Eventos de teclado sintetizados verificaram ⌘I, foco no texto selecionável, Esc, preservação da seleção e bloqueio da confirmação. Capturas do painel conferidas em modo claro e escuro.
- Validação manual pendente com teclado físico, VoiceOver e volumes reais. Em duas pastas temporárias autorizadas, crie arquivos fictícios chamados `Relatório.txt`. Busque `relatorio` com ⌘F, alterne os resultados com as setas e confira cada localização com ⌘I. Volte com Esc. Repita na prévia de uma cópia e ao revisar o desfazer pelo histórico. Verifique a leitura dos caminhos e o retorno do foco.
- Próximo incremento sugerido é o UX-03, autocompletar com Tab.

### Checklist para lançar a v1.0 no GitHub

- [ ] Ajustar a versão do app para `1.0.0` e identificar o commit exato usado para gerar o binário validado.
- [ ] Criar a tag anotada `v1.0.0` nesse commit e enviar a tag ao repositório.
- [ ] Abrir um rascunho de release para `v1.0.0`, anexar o ZIP assinado e notarizado, revisar as notas e publicar após validar o pacote de distribuição. [Releases do Stogy](https://github.com/Gabriel-olimpio/stogy/releases) · [Guia de releases do GitHub](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)

O [plano anterior](tasks/plan.md) e seu [checklist](tasks/todo.md) registram o protótipo macOS preservado no repositório.
