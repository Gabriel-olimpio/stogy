# Stogy

Stogy é um organizador de arquivos para macOS que fica na barra de menus. Abra o painel com **⌃⌥Espaço**, encontre um arquivo ou digite um pedido e revise a operação antes de confirmar.

**Prévia atual** · [v0.8.0](https://github.com/Gabriel-olimpio/stogy/releases/tag/v0.8.0), disponível como código-fonte para compilar no Xcode.

## O que já funciona

- **Busca por nome** nas pastas autorizadas e suas subpastas, com caminho completo para distinguir arquivos homônimos e opção de mostrar o resultado no Finder.
- **Mover, copiar, renomear e enviar ao Lixo** um arquivo. Na versão em desenvolvimento, você pode mover ou copiar vários arquivos entre pastas autorizadas, renomeá-los em sequência na própria pasta ou enviá-los ao Lixo em lote. Selecione por nome, quantidade e recência, tipo ou todos os arquivos visíveis diretamente na origem. As operações mostram uma prévia, revalidam o arquivo e preservam destinos ocupados.
- **Comandos escritos e ditado do macOS.** Pedidos em linguagem natural usam o Foundation Models da Apple quando disponível.
- **Histórico local** das operações concluídas, com desfazer quando o registro e o estado dos arquivos permitem revalidar a ação.

## Executar o launcher macOS

Você precisa de **macOS Tahoe 26.6 ou posterior** e **Xcode 27.2** ou uma versão compatível com Swift 6.4. [Requisitos do Xcode](https://developer.apple.com/xcode/system-requirements)

```sh
git clone https://github.com/Gabriel-olimpio/stogy.git
cd stogy
open Stogy.xcodeproj
```

1. Selecione o esquema **Stogy** e o destino **My Mac**.
2. Pressione **⌘R**. O ícone de pasta aparece na barra de menus.
3. Pressione **⌃⌥Espaço** ou clique em **Abrir Stogy** no menu.

Se aparecer **Missing package product 'StogyCore'**, feche a janela do pacote aberto separadamente e reabra o `Stogy.xcodeproj`. Se o erro persistir, use **File → Packages → Resolve Package Versions**.

### Primeiro teste com um arquivo fictício

No Terminal, crie uma pasta exclusiva para o teste.

```sh
stogy_test_dir=$(mktemp -d "$HOME/StogyTeste.XXXXXXXX")
printf 'Arquivo fictício para testar o Stogy.\n' > "$stogy_test_dir/Bolo.txt"
open "$stogy_test_dir"
```

No menu do Stogy, abra **Configurar pastas… → Adicionar pastas…** e selecione a pasta criada. No launcher, pressione **⌘F**, busque `Bolo` e pressione **Enter** para mostrar o resultado no Finder. Reabra o app para conferir que o cadastro persistiu. **Revogar** retira o cadastro e preserva os arquivos.

## Como usar

### Atalhos do launcher

Na versão em desenvolvimento, os atalhos aparecem junto às ações disponíveis. O símbolo **↵** representa Return ou Enter do teclado numérico.

| Onde | Atalho | Ação |
|---|---|---|
| Sugestões | **↑/↓** e **Tab** | Destacar e inserir um nome no comando |
| Sugestões | **⌘I** ou **Esc** | Consultar o caminho ou fechar a lista |
| Entrada | **Enter** | Revisar comando escrito ou selecionar um arquivo |
| Entrada | **⌥Enter** | Interpretar um pedido em linguagem natural |
| Entrada | **⌘F** | Buscar nas pastas autorizadas |
| Seleção, configuração, prévia ou resultado com caminho | **⌘I** | Consultar os caminhos completos |
| Caminhos completos | **Esc** | Voltar à mesma tela sem executar |
| Entrada | **⌘,** | Configurar pastas |
| Configuração ou pasta ausente | **⌘O** | Abrir o seletor de pastas |
| Lista ou escolha entre candidatos | **↑/↓** e **Enter** | Navegar e escolher o item destacado |
| Prévia de mover, copiar ou renomear | **⌘Enter** | Confirmar a operação revisada |
| Resultado individual ou em lote | **Enter** | Iniciar uma nova ação |
| Entrada ou resultado | **Esc** | Fechar o painel |
| Busca, escolha ou prévia | **Esc** | Voltar sem executar |

Solte Enter antes de usar ⌘Enter para confirmar. Segurar Enter não confirma uma prévia nem repete a operação. O envio ao Lixo exige o botão destrutivo. Durante a execução, aguarde o resultado.

### Completar nomes com Tab

Na versão em desenvolvimento, digite `mova p2` e aguarde as sugestões de Downloads. Use **↑/↓** para destacar um arquivo, **⌘I** para conferir o caminho e **Tab** para inserir o nome. Continue com ` para rec` e use **Tab** para completar a pasta. Confira o comando e pressione **Enter** para revisar. **Esc** fecha as sugestões e mantém o texto. Sem sugestões, Tab segue a navegação do macOS.

Também funciona em inglês e no meio do comando. Por exemplo, em `copy p2 from Aulas to Entregas`, posicione o cursor após `p2` para procurar arquivos diretamente em `Aulas`. A origem precisa ser única e autorizada. Tab insere somente o nome. Se houver duas pastas chamadas `Aulas`, a revisão ainda pede que você escolha a pasta.

### Conferir os caminhos antes de confirmar

A prévia de um lote mostra as pastas comuns uma vez, acima dos arquivos. Por exemplo, `Originais → Entregas`. Se duas pastas se chamam `Física`, a lista mostra também a pasta que diferencia uma da outra.

Use **⌘I** ou **Ver caminhos** para conferir a localização do item destacado. Na prévia, confira a origem e o destino de cada arquivo. Para envios ao Lixo, o destino aparece como **Lixo do macOS**. Use as setas para ler o texto e **Esc** para voltar à seleção ou à prévia. A confirmação fica bloqueada enquanto os detalhes estão abertos.

### Gerenciar o acesso às pastas

Na versão em desenvolvimento, abra **Configurar pastas…** no menu ou no launcher.

- **Origem padrão** mostra o acesso a Downloads. Você pode autorizar ou revogar essa origem separadamente.
- **Origens, destinos e busca** lista os caminhos cadastrados. Use **Adicionar pastas…** ou **⌘O** e selecione uma ou mais pastas no macOS. Pastas com o mesmo nome aparecem separadas pelo caminho.
- **Revogar** remove apenas a autorização escolhida. O acesso por outra pasta autorizada continua válido. Se você autorizou tanto `Estudos` quanto `Estudos/Aulas`, revogar apenas `Aulas` mantém a busca nessa subpasta por meio de `Estudos`.
- Se um acesso ficar indisponível, reconecte o volume ou use **Reautorizar…** no mesmo caminho. Para outro caminho, faça um novo cadastro. Se o cadastro estiver ilegível, revogue-o e selecione a pasta novamente.

Se faltar uma pasta, use **Autorizar origem…**, **Autorizar destino…** ou **⌘O**, conforme o aviso. Escolha a própria pasta indicada. O Stogy volta ao texto para você revisar o comando e confirmar a prévia. Autorizar uma pasta não executa a operação.

### Buscar em pastas autorizadas

Use **⌘F** ou clique em **Pastas autorizadas**. Digite parte do nome ou da extensão. A busca inclui subpastas e ignora diferenças de maiúsculas e acentos. Use **↑/↓** para selecionar e **Enter** ou **Mostrar no Finder** para localizar o arquivo. **Esc** volta ao campo de comandos.

### Organizar um arquivo entre pastas autorizadas

Na versão em desenvolvimento, indique a origem com `de` ou `da pasta` em português e `from` em inglês. Você pode usar o nome de uma pasta cadastrada ou de uma subpasta coberta pela autorização. O comando procura o arquivo diretamente na pasta indicada. Se a origem estiver ausente ou indisponível, o Stogy interrompe a revisão. Se houver pastas de mesmo nome, escolha pelo caminho antes de selecionar o arquivo.

Sem origem no comando, o Stogy usa Downloads. Para usar essa pasta, pressione **Enter** em **Autorizar Downloads** com o campo vazio e selecione Downloads deste Mac. Você pode indicar outras pastas autorizadas mesmo sem liberar Downloads.

Nas próximas aberturas, o Stogy reutiliza a autorização enquanto ela for válida. Se a pasta mudar ou o acesso for perdido, abra novamente o painel e selecione Downloads. Se o macOS continuar bloqueando o acesso, confira **Ajustes do Sistema → Privacidade e Segurança → Arquivos e Pastas**.

Para mover manualmente, filtre os arquivos no campo principal, escolha um com **Enter** e selecione uma pasta autorizada. Na prévia v0.8.0, os comandos escritos usam nomes completos entre aspas.

Na versão em desenvolvimento, escreva em português ou inglês. Use o nome completo, o nome sem a última extensão ou um trecho do nome. Os nomes dos arquivos e pastas são preservados no idioma original.

| Português | Inglês |
|---|---|
| `mova prova.pdf de Faculdade para Compiladores` | `move prova.pdf from Faculdade to Compiladores` |
| `copie "Plano de aula.pdf" da pasta Aulas para Projetos` | `copy "Plano de aula.pdf" from Aulas to Projetos` |
| `renomeie p2.jpeg de Aulas para Prova final.jpeg` | `rename p2.jpeg from Aulas to Prova final.jpeg` |
| `envie rascunho.txt de Aulas ao Lixo` | `send rascunho.txt from Aulas to Trash` |
| `mova p2 para Físico Química` | `move p2 to Físico Química` |
| `copie "Relatório para Ana.pdf" para Projetos` | `copy "Relatório para Ana.pdf" to Projetos` |
| `renomeie p2.jpeg para Prova final.jpeg` | `rename p2.jpeg to Prova final.jpeg` |
| `envie Rascunho antigo.txt ao Lixo` | `send Rascunho antigo.txt to Trash` |

Downloads também pode ser destino, como em `copy p2 from Projetos to Downloads`. Use aspas nos nomes que contêm `de`, `para`, `from` ou `to` e para indicar uma pasta com ponto no nome, como em `mova p2 de "Turma 1.2" para Aulas`. `delete`, `trash`, `exclua` e `apague` também levam à prévia do Lixo. Em `move p2 to Trash`, o destino é o Lixo do sistema. Use `move p2 to "Trash"` para uma pasta autorizada com esse nome.

Pressione **Enter** para revisar o comando. O Stogy procura primeiro o nome completo e depois o nome sem a última extensão (`aula.v2` em `aula.v2.pdf`). Se houver empate ou apenas correspondências parciais, escolha com **↑/↓** e pressione **Enter**. Por exemplo, `p2` pode sugerir `p2_25.jpeg` e `p2_2027.jpeg`. Até uma sugestão parcial única exige escolha. Se houver pastas homônimas, escolha pelo caminho.

Confira a prévia. Mover e copiar preservam o nome real. Ao renomear um único arquivo pelo nome, escreva o novo nome inteiro, incluindo a extensão desejada. Use o botão da ação para confirmar. **⌘Enter** também confirma mover, copiar ou renomear. O envio ao Lixo exige o botão destrutivo com a quantidade de arquivos. **Esc** volta à edição.

### Mover ou copiar uma lista de arquivos

Na versão em desenvolvimento, escreva os arquivos na ordem desejada, seguidos da origem e do destino comuns. Use vírgulas, `e` em português ou `and` em inglês. Coloque entre aspas os nomes que contêm esses separadores.

- `mova prova.pdf e resumo.txt de Faculdade para Compiladores`
- `copie "Arte e Cultura.pdf", notas.txt e mapa.png de Estudos para Projetos`
- `copy "A, B and C.pdf" and notes.txt from Estudos to Projetos`

**Enter** abre a revisão. **⌥Enter** também aceita essas listas pelas regras locais. Quando um nome é ambíguo ou parcial, use as setas e **Enter** para escolher o arquivo indicado. A prévia mostra a quantidade, as pastas e a lista rolável com os nomes finais. **Esc** volta à edição. Confirme pelo botão com a quantidade ou com **⌘Enter**.

O Stogy bloqueia a lista se faltar um arquivo, se duas referências selecionarem o mesmo caminho ou se houver conflito antes da execução. Ao confirmar, todos os itens são revalidados antes de começar. Depois o Stogy processa cada arquivo na ordem da prévia, verificando-o novamente. Um conflito surgido durante a execução preserva o destino ocupado e permite que os demais itens prossigam. Confira os resultados por arquivo. No histórico, cada sucesso tem seu próprio registro e pode ser desfeito separadamente quando houver dados para revalidar.

O comando considera apenas os arquivos indicados diretamente na pasta de origem. Sem origem explícita, usa Downloads.

### Mover ou copiar os arquivos mais recentes

Use **Enter** para revisar ou **⌥Enter** para interpretar o pedido pelas regras locais. Informe um número inteiro positivo em algarismos ou escreva de um a dez por extenso em português ou inglês.

- `mova os últimos 4 arquivos baixados para Receitas`
- `copie os três arquivos mais recentes de Faculdade para Projetos`
- `move the last 4 downloads to Receitas`
- `copy the two most recent files from Faculdade to Projetos`

Sem origem indicada, a busca usa Downloads. Para outra origem, peça os arquivos mais recentes da pasta autorizada. O Stogy considera arquivos regulares visíveis diretamente nessa pasta. Ele ignora links simbólicos e não entra em subpastas.

A prévia mostra a data usada em cada linha. O Stogy ordena pela **adição à pasta**, que pode diferir do horário do download. Quando essa informação falta, usa a **última modificação**. Em caso de empate, o nome em ordem crescente pelos bytes UTF-8 decide. Arquivos sem nenhuma dessas datas ficam fora da seleção por recência e continuam disponíveis por nome.

Se houver menos arquivos que o pedido, confira o aviso e a quantidade real no botão. Se não houver nenhum elegível, o Stogy interrompe a revisão. Confirme pelo botão ou com **⌘Enter**. Arquivos que chegarem depois da prévia ficam de fora. Para atualizar a seleção, pressione **Esc** e revise o pedido novamente.

### Mover ou copiar todos os arquivos de uma pasta

- `mova todos os arquivos da pasta Faculdade para Projetos`
- `copie todos os arquivos de "Curso de Swift" para Backup`
- `copy all files from Faculdade to Backup`

**Enter** e **⌥Enter** reconhecem esses pedidos localmente. Só entram arquivos regulares visíveis diretamente na origem, mesmo sem data disponível. Subpastas, arquivos ocultos e links simbólicos ficam de fora. Sem origem indicada, o Stogy usa a pasta Downloads se ela estiver autorizada. Para selecionar um arquivo chamado literalmente `todos os arquivos`, use aspas.

Confira a quantidade, os caminhos e cada nome na prévia. Se a origem estiver vazia ou só contiver itens excluídos da seleção, o Stogy informa a pasta e não oferece confirmação. **Enter** sozinho não transfere arquivos. Use o botão com a quantidade ou **⌘Enter** para confirmar. Para incluir arquivos que chegaram depois, volte com **Esc** e faça uma nova prévia.

### Mover ou copiar por tipo

- `copie todos os PDFs de X para Y`
- `mova todas as imagens da pasta Faculdade para Projetos`
- `copie todos os arquivos .csv para Planilhas`
- `move all .png files from Photos to Backup`
- `copy all videos from Curso to Backup`

Use **Enter** ou **⌥Enter**. O filtro considera a última extensão, sem diferenciar maiúsculas e minúsculas. Assim, `Prova.final.PDF` entra no grupo de PDFs e `Prova.pdf.txt` fica de fora. O Stogy não inspeciona o conteúdo. Use aspas para tratar `"todos os PDFs"` como nome literal.

Peça um tipo por vez. Para uma extensão exata, use um ponto seguido de letras de A a Z ou dígitos, como `.swift` ou `.mp3`. Para uma categoria, peça imagens, vídeos ou áudios (`images`, `videos` ou `audio files`). O macOS identifica os formatos da categoria pela extensão. Por exemplo, `.jpg` seleciona apenas essa extensão, enquanto a categoria de imagens inclui também arquivos `.jpeg` e `.png`.

Confira o filtro e os nomes na prévia. Valem as mesmas regras de origem e confirmação da seleção de todos os arquivos. Sem correspondências, **Esc** permite editar o pedido. A seleção por recência continua separada do filtro por tipo.

### Renomear em lote

Indique o grupo e termine o novo nome com um ou mais sinais de `#`. Cada sinal representa uma posição na numeração mínima. Com `Aula-##`, o Stogy começa em `Aula-01`, segue com `Aula-02` e, depois de `Aula-99`, usa `Aula-100`. O exemplo expandido `Aula-01, Aula-02...` também funciona.

- `renomeie todos os PDFs de Faculdade para Aula-##`
- `renomeie capa.png e mapa.jpeg de Viagem para Foto-###`
- `renomeie os últimos 3 arquivos de Curso para Material-##`
- `rename all files from Notes to Lesson-##`

Listas seguem a ordem digitada. Nos demais grupos, os arquivos mais recentes vêm primeiro, com os mesmos critérios de data e desempate da seleção por recência. O filtro por tipo e a seleção de todos incluem também os arquivos sem data, ao final. A regra vale mesmo que o grupo resulte em um único arquivo.

O Stogy mantém a pasta e a última extensão de cada arquivo, inclusive as maiúsculas. Por exemplo, `capa.png` e `mapa.jpeg` viram `Foto-001.png` e `Foto-002.jpeg`. Arquivos sem extensão continuam sem extensão. Deixe a extensão fora da regra.

**Enter** ou **⌥Enter** abre a prévia. Confira cada par de nomes, use **Esc** para voltar ou confirme pelo botão **Renomear** com a quantidade ou por **⌘Enter**. Um nome já ocupado, inclusive por outro arquivo da seleção, bloqueia o lote antes do início. Se um conflito surgir durante a execução, o Stogy preserva o item ocupado, indica a falha e mantém a numeração dos demais. Cada sucesso fica no histórico e pode ser desfeito separadamente quando a revalidação permitir.

### Enviar arquivos ao Lixo em lote

Use uma lista de nomes, um tipo, uma quantidade de arquivos recentes ou todos os arquivos de uma pasta autorizada.

- `envie capa.png e mapa.jpeg de Viagem ao Lixo`
- `exclua todos os PDFs de Aulas`
- `send the last 3 files from Notes to Trash`
- `envie todos os arquivos da pasta Rascunhos ao Lixo`

**Enter** ou **⌥Enter** abre a prévia. Confira a pasta, a quantidade real e a lista completa. Sem origem explícita, o Stogy usa Downloads autorizado. Arquivos ocultos, links simbólicos e subpastas ficam de fora. Se um nome for ambíguo, escolha o arquivo antes de revisar o lote.

**Esc** volta à edição. Só o botão destrutivo, por exemplo **Enviar 2 arquivos ao Lixo**, confirma o envio. **Enter** e **⌘Enter** não confirmam, mesmo com um único resultado. O Stogy não apaga permanentemente os arquivos.

A confirmação revalida a seleção inteira antes de começar e cada item na hora do envio. Arquivos que chegarem depois da prévia ficam de fora. Se algo falhar durante o envio, confira o resultado por arquivo. O histórico permite tentar restaurar cada sucesso separadamente enquanto o item estiver disponível e o nome original estiver livre.

### Ditar ou escrever em linguagem natural

Digite um pedido como `Quero guardar Receita.pdf na pasta Bolos.` ou `Please move Receita.pdf from Aulas to Bolos.` e pressione **⌥Enter** ou clique em **Interpretar**.

Na versão em desenvolvimento, o Stogy reconhece pedidos comuns nos dois idiomas mesmo sem Apple Intelligence. Use aspas para nomes com conectivos, como `Please copy "Road to Rome.pdf" into "Arte e Cultura".` Quando a frase foge das formas conhecidas, o Stogy pode consultar o modelo local da Apple. Se faltar informação ou o modelo estiver indisponível, use **Esc** e reformule com **Enter**. A prévia e a confirmação são as mesmas nos dois casos.

Para ditar, ative o [Ditado do macOS](https://support.apple.com/pt-br/guide/mac-help/mh40584/mac) em **Ajustes do Sistema → Teclado** e use o atalho do sistema com o campo do Stogy focado. Encerre o ditado, confira o texto e peça a interpretação.

### Iniciar outra ação

Após uma operação individual ou em lote, pressione **Enter** ou clique em **Nova ação** para continuar na mesma janela. O Stogy atualiza Downloads e deixa o campo vazio e pronto para digitar. Cada novo pedido passa por sua própria prévia e confirmação.

Se parte do lote falhar, confira os motivos antes de sair do resultado. **Nova ação** não repete os itens que falharam. O histórico mantém as operações concluídas e as pastas continuam autorizadas. Para fechar o painel, use **Concluir** ou **Esc**.

### Consultar o histórico e desfazer

Abra **Histórico…** no menu do Stogy e expanda uma operação para ver seus caminhos. Quando o registro contém os dados de revalidação, você pode devolver um arquivo movido, enviar somente a cópia ao Lixo, restaurar o nome de um arquivo ou recuperar um item do Lixo. Cada ação tem sua própria prévia e confirmação. Se o arquivo tiver mudado ou o destino estiver ocupado, a restauração pode ser bloqueada.

O histórico guarda qual autorização permitiu acessar a origem. Para desfazer, mantenha disponíveis as autorizações usadas na operação. Registros antigos continuam usando Downloads como origem. O App Sandbox limita o acesso às pastas autorizadas. As autorizações e o histórico ficam no contêiner local do Stogy.

## Desenvolvimento

O launcher usa SwiftUI e AppKit. O pacote local **StogyCore** prepara, revalida e executa as operações. Na raiz do repositório, rode os testes com arquivos fictícios em pastas temporárias.

```sh
xcrun swift test --package-path StogyCore
```

Acompanhe o [roadmap](ROADMAP.md), o [changelog](CHANGELOG.md) e o [guia de interface](DESIGN.md). Para relatar um problema, [abra uma issue](https://github.com/Gabriel-olimpio/stogy/issues/new) com a versão do macOS, os passos e o resultado observado.

<details>
<summary>Como o StogyCore executa operações de arquivo</summary>

O motor prepara um plano com caminhos canônicos e valida a origem e o destino dentro de suas respectivas pastas autorizadas. Depois da confirmação, revalida o arquivo e as pastas. A movimentação ocorre em um único volume compatível com renomeação exclusiva. A cópia grava os dados e atributos estendidos em um temporário no destino e publica o arquivo completo sem sobrescrever. A cópia tem permissões próprias e não preserva a ACL nem os horários da origem. A renomeação recebe o novo nome completo e mantém o arquivo na mesma pasta. Nomes que o volume considera equivalentes a uma entrada existente são tratados como ocupados. A PoC abaixo verifica o acesso concedido pelo seletor do macOS.

No envio ao Lixo, o motor revalida a origem e usa uma pasta temporária privada ao lado do arquivo antes de chamar a API do macOS. Em caso de falha, tenta restaurar o arquivo sem sobrescrever o nome original. Se o nome estiver ocupado, informa onde o arquivo foi preservado. O macOS recebe o caminho temporário. A restauração pelo Finder para o local original fica sem garantia. Os testes substituem o Lixo por uma pasta temporária e cobrem recuperação após falhas.

</details>

<details>
<summary>Build e testes de integração do launcher</summary>

Execute na raiz do projeto. Os testes usam arquivos temporários. O teste do painel também usa uma sessão gráfica do macOS.

```sh
stogy_build=$(mktemp -d)
xcodebuild -project Stogy.xcodeproj -scheme Stogy -destination 'platform=macOS' \
  -configuration Debug -derivedDataPath "$stogy_build" build
stogy_products="$stogy_build/Build/Products/Debug"

xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/Download.swift Tests/DownloadsSmoke.swift \
  -o "$stogy_build/DownloadsSmoke" && "$stogy_build/DownloadsSmoke"
xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/Download.swift Stogy/DestinationFolder.swift Tests/DestinationsSmoke.swift \
  -o "$stogy_build/DestinationsSmoke" && "$stogy_build/DestinationsSmoke"
xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/Download.swift Stogy/DestinationFolder.swift \
  Stogy/DownloadMove.swift Tests/MoveSmoke.swift \
  -o "$stogy_build/MoveSmoke" && "$stogy_build/MoveSmoke"
xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/Download.swift Stogy/DownloadPicker.swift Stogy/CommandSuggestions.swift \
  Stogy/DestinationFolder.swift Stogy/DownloadMove.swift Stogy/FolderPicker.swift \
  Stogy/LauncherAppearance.swift Stogy/NaturalTransferInterpreter.swift \
  Stogy/SearchPanel.swift Stogy/AuthorizedFileSearch.swift \
  Stogy/OperationHistory.swift Stogy/TransferPreviewView.swift Tests/PanelSmoke.swift \
  -o "$stogy_build/PanelSmoke" && "$stogy_build/PanelSmoke"
xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/Download.swift Stogy/DestinationFolder.swift Stogy/DownloadMove.swift Stogy/FolderPicker.swift \
  Stogy/LauncherAppearance.swift Stogy/NaturalTransferInterpreter.swift Stogy/OperationHistory.swift \
  Tests/OperationHistorySmoke.swift \
  -o "$stogy_build/OperationHistorySmoke" && "$stogy_build/OperationHistorySmoke"
xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/NaturalTransferInterpreter.swift Tests/NaturalTransferSmoke.swift -o "$stogy_build/NaturalTransferSmoke"
"$stogy_build/NaturalTransferSmoke"
# Compare os mesmos pedidos fictícios com o modelo local disponível
"$stogy_build/NaturalTransferSmoke" --model-only
"$stogy_build/NaturalTransferSmoke" --with-model
```

</details>

<details>
<summary>Provas de movimentação e bookmarks com App Sandbox</summary>

#### Prova de movimentação com App Sandbox

Rode na raiz do repositório, com o Xcode selecionado e uma sessão gráfica ativa:

```sh
bash PoC/SandboxMove/run.sh
```

O script compila e assina um app local e cria uma pasta exclusiva de teste chamada `StogySandboxMoveTest.*` no diretório pessoal. A pasta contém somente os arquivos fictícios da prova. O script imprime o seu caminho e o caminho do log.

1. Confira o aviso de acesso bloqueado e clique em **Selecionar pasta de teste**.
2. Selecione a pasta **Autorizada** e clique em **Autorizar pasta**.
3. Confira origem e destino. Clique em **Cancelar** para conferir que o arquivo continua em Origem. Reabra o seletor e autorize a mesma pasta.
4. Clique em **Confirmar movimento**. A PoC verifica que o arquivo saiu de Origem, que os bytes em Destino permanecem íntegros e que o controle fora da pasta selecionada segue bloqueado.

O acesso concedido pelo seletor vale durante a prévia e a execução. A PoC encerra esse acesso ao cancelar ou terminar. Ao terminar, use os caminhos impressos para localizar o app e a pasta de teste.

#### Prova de acesso persistente com App Sandbox

Na raiz do Stogy, execute com o Xcode selecionado e uma sessão gráfica ativa.

```sh
bash PoC/SandboxMove/run.sh --bookmarks
```

Clique em **Autorizar pasta de teste** e confirme **Autorizada** no seletor. A pasta foi criada para esta execução e contém apenas arquivos fictícios. O primeiro processo salva o bookmark em armazenamento temporário e encerra. O script reabre o mesmo app assinado e imprime o resultado da segunda execução.

Na segunda execução, a leitura fica bloqueada até a abertura do escopo. O bookmark permite ler o arquivo fictício e abri-lo para escrita sem alterar seus bytes. O controle em uma pasta vizinha continua bloqueado. Ao fechar o escopo, o arquivo autorizado volta a ficar inacessível.

O `FolderBookmarkStore` do StogyCore grava cada bookmark em um arquivo por identificador. A URL resolvida fica acessível durante a operação. Quando o macOS sinaliza um bookmark obsoleto, o núcleo tenta renová-lo depois de conferir a identidade da pasta. Caso a permissão tenha sido perdida ou a pasta seja outra, é necessária uma nova seleção.

A validação no Mac usou o comando **Abrir** do sistema para entregar uma pasta fictícia ao primeiro processo. Depois de renomear somente essa pasta de teste, o macOS sinalizou o bookmark antigo como obsoleto. O processo seguinte recuperou o acesso com o bookmark renovado.

</details>

## Archive local da beta v0.8

O archive Release dá suporte à preparação da distribuição. A prévia atual é executada pelo [Xcode](#executar-o-launcher-macos).

<details>
<summary>Gerar o archive Release local</summary>

Na raiz do projeto, gere o archive Release em uma pasta temporária e confira a assinatura e as permissões.

```sh
stogy_beta_dir=$(mktemp -d)
stogy_archive="$stogy_beta_dir/Stogy-0.8.0.xcarchive"
xcodebuild -project Stogy.xcodeproj -scheme Stogy -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$stogy_archive" archive
stogy_app="$stogy_archive/Products/Applications/Stogy.app"
codesign --verify --strict "$stogy_app"
codesign -d --xml --entitlements - "$stogy_app" | plutil -p -
```

O archive local usa assinatura ad hoc. Para distribuir a beta diretamente a outros Macs, use uma identidade **Developer ID Application** e a notarização da Apple antes de compartilhar o app. [Notarização para macOS](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

</details>

### Assinar e notarizar a beta no Xcode

<details>
<summary>Configurar Developer ID, notarizar e validar o app</summary>

1. Entre com a Apple Account da equipe em **Xcode → Settings → Accounts**. O titular de uma inscrição ativa no Apple Developer Program pode selecionar a equipe e criar uma identidade em **Manage Certificates → + → Developer ID Application**. Mantenha a chave privada nas Chaves do macOS. [Certificados Developer ID](https://developer.apple.com/help/account/certificates/create-developer-id-certificates) · [Gerenciar identidades no Xcode](https://developer.apple.com/documentation/xcode/sharing-your-teams-signing-certificates)
2. Confira a identidade local com `security find-identity -v -p codesigning`. A lista deve incluir **Developer ID Application** após a instalação da identidade local. Uma equipe com acesso a um certificado Developer ID gerenciado pela Apple pode selecioná-lo no fluxo de distribuição do Xcode. [Certificados gerenciados pela Apple](https://developer.apple.com/help/account/certificates/cloud-managed-certificates/)
3. Abra o archive `Stogy-0.8.0.xcarchive` no Xcode e selecione **Stogy 0.8.0 (1)** em **Window → Organizer → Archives**. Em **Distribute App**, selecione **Custom → Direct Distribution → Upload** com a equipe correta. No fluxo que apresenta **Developer ID**, selecione essa opção e então **Upload**. [Distribuição no Xcode](https://developer.apple.com/documentation/xcode/customizing-your-distribution-method) · [Notarização no Organizer](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
4. Após a aceitação da Apple, volte ao Organizer e exporte o app notarizado. No Terminal, entre na pasta exportada e valide o `Stogy.app`.

```sh
codesign --verify --strict Stogy.app
codesign -dv --verbose=4 Stogy.app
xcrun stapler validate Stogy.app
syspolicy_check distribution Stogy.app
```

A conferência deve mostrar a autoridade **Developer ID Application**, o `TeamIdentifier` da equipe e o ticket validado pelo `stapler`. O `syspolicy_check` faz a verificação local de distribuição. [Como a Apple anexa o ticket](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

</details>

### Testar em outro Mac

<details>
<summary>Empacotar e validar o app assinado em outro Mac</summary>

Com as verificações passando, crie o ZIP a partir do app exportado, na mesma pasta.

```sh
ditto -c -k --keepParent Stogy.app Stogy-0.8.0-macOS.zip
```

Compartilhe o ZIP por um canal privado com o testador. No outro Mac, com macOS 26.6 ou posterior, baixe e extraia o ZIP, mova o app para **Aplicativos** e abra pelo Finder. Confira o lançamento pelo Gatekeeper, o ícone na barra de menus e o atalho **⌃⌥Espaço**. Cadastre uma pasta temporária com arquivos fictícios, encontre um deles com **⌘F**, use **Mostrar no Finder**, reabra o Stogy para verificar a persistência e remova a autorização para confirmar que a pasta sai da busca. Registre a versão do macOS, a arquitetura e os resultados no roadmap.

</details>

## Histórico do protótipo

As etapas STG-01 a STG-07 estão no [plano original](tasks/plan.md) e no [checklist de validação no Mac](tasks/todo.md). Para ver o estado atual da prévia, consulte o [roadmap](ROADMAP.md).
