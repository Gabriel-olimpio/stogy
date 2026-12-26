# Changelog do Stogy

## Em desenvolvimento

- **Autocompletar com Tab** nos comandos escritos em português e inglês. Use ↑/↓ para escolher um arquivo ou pasta autorizada, ⌘I para conferir o caminho e Esc para fechar a lista. Tab preserva o restante do comando e a revisão continua separada da confirmação.

- **Caminhos compactos** nas buscas, nas pastas autorizadas e nas prévias. Pastas homônimas ganham contexto e lotes mostram as pastas comuns uma única vez. **⌘I** abre os caminhos completos e **Esc** volta sem confirmar.

- **Navegação pelo teclado** com atalhos visíveis no launcher. Return ou Enter numérico inicia uma nova ação no resultado, inclusive parcial. Segurar Enter ou Esc não avança por várias telas. A prévia e a confirmação continuam separadas, com botão obrigatório para o Lixo.

- **Nova ação** permite digitar outro comando na mesma janela após uma operação individual ou em lote, inclusive com falhas parciais. O campo volta vazio e focado. **Concluir** e **Esc** fecham o painel.

- **Envio ao Lixo em lote** por nomes, recência, tipo ou todos os arquivos diretamente na pasta autorizada. A prévia lista cada arquivo e exige confirmação pelo botão destrutivo. O Stogy revalida o lote e cada item, informa falhas parciais e registra cada sucesso no histórico para restauração individual quando possível.

- **Renomeação em lote** por numeração explícita, como `renomeie todos os PDFs de Faculdade para Aula-##`. A prévia mostra cada nome antigo e novo na pasta de origem. A confirmação revalida o lote, preserva as extensões e bloqueia sobrescritas. O histórico permite desfazer cada sucesso individualmente.

- **Seleção por tipo** para mover ou copiar arquivos por extensão ou categoria, como PDFs, imagens, vídeos e áudios. A prévia identifica o filtro e mostra apenas os arquivos correspondentes diretamente na origem.

- **Todos os arquivos de uma pasta** para mover ou copiar em português e inglês. A prévia mostra apenas os arquivos visíveis diretamente na origem. Subpastas, links simbólicos e arquivos que chegarem depois da prévia ficam de fora.

- **Seleção por quantidade e recência** para mover ou copiar arquivos de Downloads e de outras pastas autorizadas. A prévia identifica a data usada por arquivo, avisa quando há menos itens que o pedido e mantém a seleção até a confirmação.

- **Listas explícitas para mover e copiar** em português e inglês. A prévia reúne todos os arquivos e a confirmação revalida a seleção inteira antes de começar. O resultado identifica falhas por arquivo e o histórico registra cada sucesso para desfazer individualmente.

- **Origem explícita** em português e inglês. Comandos como `mova prova.pdf de Faculdade para Compiladores` e `copy prova.pdf from Faculdade to Projetos` usam as pastas autorizadas. Renomear e enviar ao Lixo também aceitam origem. O painel pede esclarecimento para pastas homônimas e o histórico conserva a origem para desfazer. Sem origem indicada, o padrão continua sendo Downloads.

- **Configurar pastas** permite adicionar várias pastas pelo seletor do macOS, conferir os caminhos, reautorizar e revogar acessos individualmente. Downloads tem controle próprio. Se faltar um destino, é possível autorizá-lo e voltar ao comando para revisão.

- **Interpretar pedido** (⌥Enter) reconhece frases comuns em português e inglês sem depender da Apple Intelligence. O Stogy recorre ao Foundation Models para outras formulações e mantém a prévia e a confirmação de cada operação.

- O launcher aceita comandos em português e inglês para mover, copiar, renomear ou enviar um arquivo de Downloads ao Lixo. Os dois idiomas usam a mesma seleção de candidatos, prévia e confirmação. O modelo local também recebe instruções para interpretar pedidos em inglês.

- O Stogy guarda a autorização de Downloads entre aberturas. Se ela estiver ausente ou inválida, o launcher oferece **Autorizar Downloads**. Cancelar preserva o texto e mantém disponíveis as buscas em outras pastas autorizadas.

- Os comandos aceitam nomes de arquivo sem extensão ou parciais. As setas e Enter permitem escolher o arquivo antes de revisar a ação, inclusive quando também é preciso escolher a pasta de destino.

- O launcher aceita comandos escritos com ou sem aspas em cada nome, inclusive nomes com espaços. Enter abre a prévia. Se a divisão entre os nomes for ambígua, o painel orienta a usar aspas.

- Comandos encontram arquivos e pastas pelo nome completo mesmo com diferenças de acentos e maiúsculas. O nome exato tem prioridade e empates exigem seleção.

## v0.8.0 · Prévia em código-fonte

- Identificada a versão 0.8.0 no app e preparado o archive Release local para a beta privada, com verificação da assinatura e das permissões.

## v0.7

- Adicionada a busca por nome em pastas autorizadas e subpastas, com caminho por resultado e opção de mostrar o arquivo no Finder.

- Adicionada entrada pelo Ditado do macOS no campo de comando. O painel orienta como acionar o Ditado e respeita a composição do editor antes de interpretar o pedido.

## v0.6

- Adicionada a restauração pelo histórico de arquivos enviados ao Lixo. A prévia mostra o item e o caminho original. A confirmação revalida ambos e preserva nomes ocupados.

- Adicionado o desfazer de renomeações pelo histórico. A prévia mostra o nome atual e o original. A confirmação revalida o arquivo e restaura o nome sem sobrescrever.

- Adicionado o desfazer de cópias pelo histórico. A prévia distingue a cópia e o original, e a confirmação destrutiva envia somente a cópia revalidada ao Lixo.

- Adicionado o desfazer de movimentações pelo histórico, com prévia, confirmação e revalidação da identidade e das autorizações. A devolução recusa nomes ocupados.

- Adicionado o histórico local das operações concluídas, com data, ação e caminhos consultáveis em uma janela acessível pela barra de menus.

## v0.5

- Adicionados pedidos em linguagem natural para enviar um arquivo de Downloads ao Lixo. O launcher mostra a origem e exige a confirmação pelo botão destrutivo.

- Adicionados pedidos em linguagem natural para renomear um arquivo de Downloads. A prévia mostra os dois nomes e a pasta, e a confirmação revalida se o novo nome está livre.

- Adicionados pedidos em linguagem natural para copiar um arquivo de Downloads. A cópia exige confirmação da prévia, preserva o original e recusa um destino ocupado.

- Adicionada interpretação de pedidos para mover um arquivo, usando Foundation Models no Mac. A resolução, a prévia e a confirmação continuam no fluxo de movimentação do Stogy.

## v0.4

- Atualizado o visual do launcher em modo claro e escuro, com exemplos clicáveis, prévias em cartões e destaque para a confirmação de envio ao Lixo.

- Adicionado o comando escrito `envie "arquivo.ext" ao Lixo`. O launcher revisa o arquivo e só autoriza o envio pelo botão destrutivo. O StogyCore revalida a origem e usa o Lixo do macOS.

- Adicionado o comando escrito `renomeie "arquivo.ext" para "novo nome.ext"`. O launcher mostra os dois nomes e a pasta. Após a aprovação, o StogyCore revalida o plano e só publica o novo nome se estiver livre.

- Adicionado o comando escrito `copie "arquivo.ext" para "Pasta"`. A prévia identifica a ação de cópia e, após aprovação, o StogyCore revalida o plano e publica a cópia completa sem sobrescrever um destino ocupado.

- Adicionado o comando escrito `mova "arquivo.ext" para "Pasta"` ao launcher. A resolução usa Downloads e as pastas autorizadas, pede escolha quando há pastas homônimas e abre a prévia para confirmação explícita.

## v0.3

- O launcher executa a movimentação do arquivo somente após aprovação explícita da prévia. O StogyCore revalida as duas pastas e o arquivo e usa renomeação exclusiva para preservar destinos ocupados.

- A seleção de arquivo e destino no launcher agora abre a prévia do StogyCore com caminhos completos e ação de voltar. A prévia valida a origem e o destino em diretórios autorizados independentes e sinaliza colisões sem alterar arquivos.

- O launcher permite cadastrar, recadastrar e remover pastas autorizadas pelo seletor do macOS. O StogyCore salva as novas autorizações no contêiner do app e recupera o acesso após a reabertura.
- O App Sandbox foi validado em dois processos com arquivos fictícios. A pasta selecionada e suas subpastas ficaram disponíveis durante o escopo, e a pasta de controle permaneceu bloqueada.

## v0.2

- Adicionado o armazenamento de bookmarks com escopo de segurança no StogyCore. Ao reabrir a pasta, o núcleo confere sua identidade e renova a permissão persistida quando o macOS sinaliza um bookmark obsoleto.
- A PoC com App Sandbox guarda a autorização da pasta temporária em um processo e verifica o acesso restaurado em outro processo do mesmo app assinado.

- Adicionado o envio aprovado de um arquivo ao Lixo pela API do macOS, com revalidação da origem e tentativa de restauração sem sobrescrita quando o envio falha.
- Testes com arquivos fictícios cobrem cancelamento, substituição da origem, links simbólicos e recuperação usando uma pasta temporária como Lixo.

- Adicionada a renomeação aprovada de um arquivo na mesma pasta, com validação de nome, revalidação após a prévia e proteção contra sobrescrita.
- Testes temporários cobrem aprovação, nomes inválidos, nomes ocupados, links simbólicos quebrados e substituição da origem.

- Adicionada a cópia aprovada de um arquivo. O motor verifica novamente a origem e as pastas, preserva o original e só publica a cópia completa quando o destino está livre.
- Testes de cópia cobrem mudanças durante a transferência, falha de gravação e limpeza do temporário.

- Adicionada uma PoC assinada com App Sandbox. O seletor concede acesso a uma pasta de teste, e o StogyCore revalida e move o arquivo depois da confirmação.

- O StogyCore agora prepara e executa a movimentação de um arquivo após aprovação explícita. Revalida a identidade da origem e das pastas e usa renomeação exclusiva para preservar destinos ocupados.
- Testes temporários cobrem aprovação recusada, alterações após a prévia, destino ocupado e escopo de caminhos.

- Adicionada a simulação de movimentação. Retorna o caminho proposto e identifica origem inválida, pasta de destino inválida e nome ocupado.
- Acrescentados testes com arquivos temporários para verificar a prévia sem efeitos no disco, colisões e links simbólicos.
- Atualizada a metodologia de desenvolvimento e documentado o roadmap que antecipa o launcher nativo.

## v0.1 · Project Foundation

- Criado o pacote Swift StogyCore com suíte Swift Testing.
- Adicionada a listagem de arquivos regulares diretamente dentro de uma pasta.
