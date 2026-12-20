# Stogy

Stogy é um app nativo para macOS que organiza arquivos de Downloads pelo teclado. Abra o painel sobre o app que estiver usando, encontre um arquivo e mova-o para uma pasta cadastrada.

## Desenvolvimento do StogyCore

O pacote Swift local lista arquivos e prepara a prévia para mover, copiar, renomear ou enviar um arquivo ao Lixo após aprovação. Os testes usam arquivos fictícios em diretórios temporários. A partir da raiz do repositório, execute:

```sh
xcrun swift test --package-path StogyCore
```

O motor prepara um plano dentro de uma única pasta-base autorizada, em caminho canônico. Depois da confirmação, revalida o arquivo e as pastas. A movimentação ocorre em um único volume compatível com renomeação exclusiva. A cópia grava os dados e atributos estendidos em um temporário no destino e publica o arquivo completo sem sobrescrever. A cópia tem permissões próprias e não preserva a ACL nem os horários da origem. A renomeação recebe o novo nome completo e mantém o arquivo na mesma pasta. Nomes que o volume considera equivalentes a uma entrada existente são tratados como ocupados. A PoC abaixo verifica o acesso concedido pelo seletor do macOS.

No envio ao Lixo, o motor revalida a origem e usa uma pasta temporária privada ao lado do arquivo antes de chamar a API do macOS. Em caso de falha, tenta restaurar o arquivo sem sobrescrever o nome original. Se o nome estiver ocupado, informa onde o arquivo foi preservado. O macOS recebe o caminho temporário. A restauração pelo Finder para o local original fica sem garantia. Os testes substituem o Lixo por uma pasta temporária e cobrem recuperação após falhas.

Acompanhe os incrementos no [roadmap](ROADMAP.md) e as entregas no [changelog](CHANGELOG.md).

## Prova de movimentação com App Sandbox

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

## Prova de acesso persistente com App Sandbox

Na raiz do Stogy, execute com o Xcode selecionado e uma sessão gráfica ativa.

```sh
bash PoC/SandboxMove/run.sh --bookmarks
```

Clique em **Autorizar pasta de teste** e confirme **Autorizada** no seletor. A pasta foi criada para esta execução e contém apenas arquivos fictícios. O primeiro processo salva o bookmark em armazenamento temporário e encerra. O script reabre o mesmo app assinado e imprime o resultado da segunda execução.

Na segunda execução, a leitura fica bloqueada até a abertura do escopo. O bookmark permite ler o arquivo fictício e abri-lo para escrita sem alterar seus bytes. O controle em uma pasta vizinha continua bloqueado. Ao fechar o escopo, o arquivo autorizado volta a ficar inacessível.

O `FolderBookmarkStore` do StogyCore grava cada bookmark em um arquivo por identificador. A URL resolvida fica acessível durante a operação. Quando o macOS sinaliza um bookmark obsoleto, o núcleo tenta renová-lo depois de conferir a identidade da pasta. Caso a permissão tenha sido perdida ou a pasta seja outra, é necessária uma nova seleção.

A validação no Mac usou o comando **Abrir** do sistema para entregar uma pasta fictícia ao primeiro processo. Depois de renomear somente essa pasta de teste, o macOS sinalizou o bookmark antigo como obsoleto. O processo seguinte recuperou o acesso com o bookmark renovado.

## Executar o launcher macOS

O launcher foi compilado com o **Xcode 27.2** em Apple Silicon. A interface usa SwiftUI e AppKit, com acesso aos arquivos controlado pelo App Sandbox.

1. Abra `Stogy.xcodeproj` no Xcode, selecione o esquema **Stogy** e o destino **My Mac**.
2. Pressione **⌘R**. O ícone do Stogy aparece na barra de menus.
3. Abra **Configurar pastas…** pelo painel do launcher ou pelo menu da barra de menus. Clique em **Adicionar pasta** e confirme a pasta-base no seletor do macOS.
4. Encerre e reabra o Stogy. A pasta cadastrada aparece novamente nas configurações e suas subpastas aparecem na busca de destinos. Use **Recadastrar** se a pasta ficar indisponível ou precisar de permissão de escrita. **Remover** retira o cadastro do Stogy e preserva a pasta.

O launcher usa o pacote local StogyCore e guarda os bookmarks no Application Support do contêiner do app. O app reabre o escopo da pasta quando precisa buscar destinos ou executar uma operação. Cadastros anteriores continuam reconhecidos.

Para verificar pelo seletor sem usar arquivos pessoais, crie uma pasta de teste com `mktemp -d "$HOME/StogyLauncherTest.XXXXXXXX"`, crie uma subpasta fictícia e siga os passos acima usando esse caminho. Abra as configurações pela barra de menus para ir direto à seleção de pastas.

Se o Xcode exibir **Missing package product 'StogyCore'**, feche as janelas em que o pacote está aberto separadamente e feche o projeto Stogy. Reabra apenas o `Stogy.xcodeproj`. Você pode acessar o código do pacote pelo navegador do próprio projeto. Se o erro persistir, use **File → Packages → Resolve Package Versions**.

## Ditar um pedido na v0.7

1. Ative **Ditado** em **Ajustes do Sistema → Teclado** e confira o atalho configurado.
2. Abra o launcher com **⌃⌥Espaço**. Com o campo focado, pressione a tecla **Microfone** ou o atalho de Ditado do macOS e fale o pedido.
3. Encerre o Ditado com a mesma tecla ou atalho. Confira e edite o texto, depois clique em **Interpretar pedido** ou pressione **⌥Enter**.
4. Confira a prévia e confirme pelo botão da operação.

O Stogy recebe a transcrição como texto pelo editor do macOS. O sistema controla o microfone, o idioma e o tratamento do áudio. [Como usar o Ditado no Mac](https://support.apple.com/pt-br/guide/mac-help/mh40584/mac)

## Buscar arquivos nas pastas autorizadas

No launcher, clique em **Pastas autorizadas** ou pressione **⌘F**. Digite parte do nome ou da extensão. A busca compara nomes sem distinguir maiúsculas e acentos e inclui as subpastas das bases cadastradas. Cada resultado mostra o caminho da pasta para diferenciar arquivos homônimos.

Use as setas ou clique para selecionar. Pressione **Enter** ou clique em **Mostrar no Finder** para localizar o arquivo. **Esc** retorna ao campo de comandos. Cadastre ou remova bases em **Configurar pastas**. A busca ignora itens ocultos, links simbólicos e o conteúdo de pacotes.

## Pedidos em linguagem natural na v0.5

Digite um pedido e escolha **Interpretar pedido** ou pressione **⌥Enter**.

- `Quero guardar Receita.pdf na pasta Bolos.`
- `Preciso de uma cópia de Receita.pdf na pasta Bolos.`
- `Quero mudar o nome de Receita.pdf para Bolo final.pdf.`
- `Quero mandar Receita antiga.pdf para o Lixo.`

Use o nome completo de um arquivo de Downloads. Para mover ou copiar, informe a pasta autorizada. Se houver pastas com o mesmo nome, o Stogy pede que você escolha o caminho correto. Para renomear, informe o novo nome completo, com a extensão desejada. A prévia de renomeação mostra o nome atual, o novo nome e a pasta.

Confirme a movimentação, a cópia ou a renomeação pelo botão da ação ou com **⌘Enter**. Para o Lixo, revise o arquivo e confirme pelo botão destrutivo **Enviar 1 arquivo ao Lixo**. **Esc** cancela a interpretação ou volta à edição da prévia. A cópia preserva o original. Se o nome de destino estiver ocupado, a cópia ou a renomeação é recusada. Com Apple Intelligence indisponível, a busca manual e os comandos escritos abaixo continuam disponíveis.

## Comandos escritos da v0.4

Abra o launcher com **⌃⌥Espaço**. O painel acompanha a aparência clara ou escura do macOS. Digite um comando ou clique em um exemplo para preencher o campo e editar os nomes antes de revisar.

```text
mova "Relatório.pdf" para "Receitas"
copie "Relatório.pdf" para "Receitas"
renomeie "Relatório.pdf" para "Relatório final.pdf"
```

Use `mova` ou `mover` para movimentar, `copie` ou `copiar` para copiar e `renomeie` ou `renomear` para mudar o nome. Coloque os nomes completos entre aspas. O arquivo é buscado em Downloads. Para mover ou copiar, o segundo nome é uma pasta das bases autorizadas. Para renomear, é o novo nome completo do arquivo, incluindo a extensão desejada. A busca usa os nomes como aparecem no Finder, incluindo acentos e maiúsculas.

Pressione **Enter** para revisar. Se houver pastas com o mesmo nome, selecione o caminho correto com **↑/↓** e pressione **Enter**. A prévia mostra os caminhos de origem e destino ou, na renomeação, o nome atual, o novo e a pasta. Confira o plano e pressione o botão da ação ou **⌘Enter** para confirmar. **Esc** volta ao comando para edição.

A cópia preserva o original. O Stogy grava a cópia em um arquivo temporário no destino e só publica o resultado completo se o nome estiver livre. Se surgir um arquivo com o mesmo nome depois da prévia, a cópia é recusada e o arquivo existente é preservado.

A renomeação mantém o arquivo na mesma pasta. O StogyCore revalida a origem na confirmação e usa renomeação exclusiva. Se o novo nome estiver ocupado, a operação é recusada e os arquivos são preservados.

### Enviar um arquivo ao Lixo

```text
envie "Relatório.pdf" ao Lixo
```

Use `envie` ou `enviar` com o nome completo de um arquivo de Downloads entre aspas. O destino pode ser escrito como `ao Lixo` ou `para o Lixo`. Pressione **Enter** para ver o arquivo, sua origem e o alcance da ação. Confirme pelo botão destrutivo **Enviar 1 arquivo ao Lixo**. **Esc** volta para a edição.

O StogyCore revalida o arquivo antes de enviá-lo ao Lixo do macOS. A prova do launcher com App Sandbox usou arquivos fictícios e substituiu o Lixo do macOS por uma pasta temporária. Verificou cancelamento, atalhos sem efeito na revisão, origem substituída e envio após confirmação pelo botão.

## Selecionar arquivos e pastas manualmente

1. Pressione **⌃⌥Espaço** para abrir o painel. Você também pode abrir pelo menu do Stogy.
2. Digite parte do nome do arquivo em Downloads, use **↑/↓** para navegar e pressione **Enter** para escolher.
3. Escolha uma pasta de destino com **Enter** ou clique em **Revisar movimentação**. O launcher mostra a ação, o arquivo e os caminhos completos de origem e destino.
4. Na prévia, clique em **Mover 1 arquivo** ou pressione **⌘Enter** para confirmar. Use **Esc** ou **Voltar** para descartar o plano e escolher outro destino.
5. Confira o caminho de destino no resultado. Se a operação falhar, volte para preparar outra prévia.

A busca ignora diferenças de maiúsculas e acentos. Após a confirmação, o Stogy reabre a autorização e revalida a origem e o destino do mesmo plano. O sistema executa a movimentação com renomeação exclusiva no mesmo volume. Se o nome estiver ocupado, os dois arquivos são preservados.

A prova com App Sandbox usou uma origem fictícia e uma pasta de destino autorizada por bookmark, ambas temporárias. Verificou que Enter simples e Esc preservam a origem, que mudanças entre a prévia e a confirmação bloqueiam a operação e que a confirmação válida move o arquivo para o caminho exibido.

## Histórico local da v0.6

Abra **Histórico…** pelo menu do Stogy na barra de menus. A lista mostra as operações concluídas, da mais recente à mais antiga. Expanda uma linha para consultar a origem e o destino registrados. Para um envio ao Lixo, o resultado identifica o Lixo mesmo quando o macOS não informa o caminho do item enviado.

O SwiftData grava a ação, a data e os caminhos no contêiner local do Stogy, sem sincronização com o iCloud. O histórico começa a ser preenchido a partir deste incremento.

### Desfazer uma movimentação

Expanda uma movimentação no **Histórico…** e clique em **Desfazer movimentação**. A prévia mostra o caminho atual e o caminho original. Confirme com **Devolver arquivo**. O arquivo e as pastas são revalidados, e um nome ocupado impede a volta. A operação original fica marcada como **Movimentação desfeita**.

A opção aparece nas novas movimentações que guardaram a identidade do arquivo e das pastas. Os registros anteriores continuam disponíveis para consulta.

### Desfazer uma cópia

Expanda uma cópia no **Histórico…** e clique em **Desfazer cópia**. Confira os caminhos da cópia e do original na prévia. Confirme com **Enviar cópia ao Lixo**. O Stogy revalida os dois arquivos e as pastas, preserva o original e marca a operação como **Cópia desfeita**.

A opção aparece nas novas cópias que guardaram os dados de revalidação. Se o original ou a cópia tiver mudado, o Stogy bloqueia o envio.

### Desfazer uma renomeação

Expanda uma renomeação no **Histórico…** e clique em **Desfazer renomeação**. Confira o **Nome atual**, o **Nome original** e a pasta na prévia. Clique em **Restaurar nome original** para confirmar. O Stogy revalida o arquivo e preserva qualquer item que já esteja usando o nome original.

A opção aparece nas renomeações registradas com dados de revalidação. As anteriores podem ser consultadas no histórico.

### Restaurar um arquivo do Lixo

Expanda um envio ao Lixo no **Histórico…** e clique em **Restaurar do Lixo**. Se o macOS solicitar acesso, selecione a pasta indicada. Confira o item no Lixo e o caminho original na prévia e clique em **Restaurar arquivo**. O Stogy revalida o item e o destino antes de restaurar e preserva itens que já ocupem o caminho original.

A restauração fica disponível para envios que registraram o item devolvido pelo macOS e os dados para revalidá-lo. O Stogy bloqueia a restauração se o arquivo do Lixo foi removido, trocado ou modificado, ou se a pasta original mudou.

## Archive local da beta v0.8

A etapa atual é manter o código-fonte no GitHub e testar no Mac de desenvolvimento. Para compilar e usar o Stogy nesse Mac, siga [Executar o launcher macOS](#executar-o-launcher-macos). A distribuição do app assinado e os testes em outro Mac ficam para uma etapa futura.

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

### Assinar e notarizar a beta no Xcode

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

### Testar em outro Mac

Com as verificações passando, crie o ZIP a partir do app exportado, na mesma pasta.

```sh
ditto -c -k --keepParent Stogy.app Stogy-0.8.0-macOS.zip
```

Compartilhe o ZIP por um canal privado com o testador. No outro Mac, com macOS 26.6 ou posterior, baixe e extraia o ZIP, mova o app para **Aplicativos** e abra pelo Finder. Confira o lançamento pelo Gatekeeper, o ícone na barra de menus e o atalho **⌃⌥Espaço**. Cadastre uma pasta temporária com arquivos fictícios, encontre um deles com **⌘F**, use **Mostrar no Finder**, reabra o Stogy para verificar a persistência e remova a autorização para confirmar que a pasta sai da busca. Registre a versão do macOS, a arquitetura e os resultados no roadmap.

## Build e testes do launcher

Execute na raiz do projeto. Os testes usam arquivos temporários. O teste do painel também usa uma sessão gráfica do macOS.

```sh
stogy_build=$(mktemp -d)
xcodebuild -project Stogy.xcodeproj -scheme Stogy -destination 'platform=macOS' \
  -configuration Debug -derivedDataPath "$stogy_build" build
stogy_products="$stogy_build/Build/Products/Debug"

xcrun swiftc -swift-version 6 Stogy/Download.swift Tests/DownloadsSmoke.swift \
  -o "$stogy_build/DownloadsSmoke" && "$stogy_build/DownloadsSmoke"
xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/DestinationFolder.swift Tests/DestinationsSmoke.swift \
  -o "$stogy_build/DestinationsSmoke" && "$stogy_build/DestinationsSmoke"
xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/Download.swift Stogy/DestinationFolder.swift \
  Stogy/DownloadMove.swift Tests/MoveSmoke.swift \
  -o "$stogy_build/MoveSmoke" && "$stogy_build/MoveSmoke"
xcrun swiftc -swift-version 6 -I "$stogy_products" "$stogy_products/StogyCore.o" \
  Stogy/Download.swift Stogy/DownloadPicker.swift \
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
# Requer que o modelo local da Apple esteja disponível
"$stogy_build/NaturalTransferSmoke" --with-model
```

## Histórico do protótipo

O projeto está implementado até a **STG-05**, que trata colisões sem substituir o arquivo do destino. A substituição segura (**STG-06**) e o ensaio final da versão 0.1 (**STG-07**) ainda estão pendentes. O movimento comum ainda precisa validar se o arquivo e a pasta selecionados são os mesmos no momento da operação.

- [Plano de implementação](tasks/plan.md)
- [Checklist e verificações no Mac](tasks/todo.md)
