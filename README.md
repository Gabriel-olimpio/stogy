# Stogy

Stogy é um app nativo para macOS que organiza arquivos de Downloads pelo teclado. Abra o painel sobre o app que estiver usando, encontre um arquivo e mova-o para uma pasta cadastrada.

## Desenvolvimento do StogyCore

O pacote Swift local contém a listagem de arquivos, a prévia e a movimentação com aprovação. Os testes usam diretórios temporários. A partir da raiz do repositório, execute:

```sh
xcrun swift test --package-path StogyCore
```

O motor prepara um plano dentro de uma única pasta-base autorizada, em caminho canônico. Depois da confirmação, revalida o arquivo e as pastas e move em um único volume compatível com renomeação exclusiva. A integração com as permissões do app fica para a PoC com App Sandbox. Acompanhe os incrementos no [roadmap](ROADMAP.md) e as entregas no [changelog](CHANGELOG.md).

## Executar o protótipo macOS

O projeto tem como alvo o **macOS 13 ou posterior** e foi compilado com o **Xcode 27.2** em Apple Silicon. A interface usa SwiftUI e AppKit, com acesso aos arquivos controlado pelo App Sandbox.

1. Abra `Stogy.xcodeproj` no Xcode, selecione o esquema **Stogy** e o destino **My Mac**.
2. Pressione **⌘R**. O ícone do Stogy aparece na barra de menus.
3. No menu, abra **Configurar pastas…** e adicione uma pasta-base. A busca inclui essa pasta e suas subpastas. Se uma base cadastrada na versão de leitura pedir acesso de escrita, use **Recadastrar**.

## Como usar

1. Pressione **⌃⌥Espaço** para abrir o painel. Você também pode abrir pelo menu do Stogy.
2. Digite parte do nome do arquivo em Downloads, use **↑/↓** para navegar e pressione **Enter** para escolher.
3. Busque a pasta de destino e confira o caminho exibido. Pressione **Enter** para mover. Use **Esc** para voltar ou fechar o painel.

A busca ignora diferenças de maiúsculas e acentos. Quando já existe um arquivo com o mesmo nome no destino, o painel exibe os dados dos dois arquivos. Você pode escolher outra pasta ou, após confirmar, enviar o download ao Lixo.

## Build e testes do protótipo

Execute na raiz do projeto. Os testes usam arquivos temporários. O teste do painel também usa uma sessão gráfica do macOS.

```sh
stogy_build=$(mktemp -d)
xcodebuild -project Stogy.xcodeproj -scheme Stogy -destination 'platform=macOS' \
  -derivedDataPath "$stogy_build" build

xcrun swiftc -swift-version 6 Stogy/Download.swift Tests/DownloadsSmoke.swift \
  -o "$stogy_build/DownloadsSmoke" && "$stogy_build/DownloadsSmoke"
xcrun swiftc -swift-version 6 Stogy/DestinationFolder.swift Tests/DestinationsSmoke.swift \
  -o "$stogy_build/DestinationsSmoke" && "$stogy_build/DestinationsSmoke"
xcrun swiftc -swift-version 6 Stogy/Download.swift Stogy/DestinationFolder.swift \
  Stogy/DownloadMove.swift Tests/MoveSmoke.swift \
  -o "$stogy_build/MoveSmoke" && "$stogy_build/MoveSmoke"
xcrun swiftc -swift-version 6 Stogy/Download.swift Stogy/DownloadPicker.swift \
  Stogy/DestinationFolder.swift Stogy/DownloadMove.swift Stogy/FolderPicker.swift \
  Stogy/SearchPanel.swift Tests/PanelSmoke.swift \
  -o "$stogy_build/PanelSmoke" && "$stogy_build/PanelSmoke"
```

## Histórico do protótipo

O projeto está implementado até a **STG-05**, que trata colisões sem substituir o arquivo do destino. A substituição segura (**STG-06**) e o ensaio final da versão 0.1 (**STG-07**) ainda estão pendentes. O movimento comum ainda precisa validar se o arquivo e a pasta selecionados são os mesmos no momento da operação.

- [Plano de implementação](tasks/plan.md)
- [Checklist e verificações no Mac](tasks/todo.md)
