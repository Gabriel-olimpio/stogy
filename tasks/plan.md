# Stogy 0.1 · Plano de implementação

## Objetivo

Organizar um download a partir de qualquer app no macOS. Abra o Stogy por um atalho global, escolha um arquivo, encontre a pasta pelo nome, confira o caminho e pressione Enter para mover. O primeiro lançamento é para uso no seu Mac. A seleção múltipla e a busca em linguagem natural ficam para depois da validação desse fluxo.

## Fluxo da primeira versão

1. Abra o Stogy. O ícone fica na barra de menus, fora do Dock. O menu dá acesso a abrir o painel, configurar pastas-base e encerrar o app. Fechar o painel mantém o atalho ativo enquanto o Stogy estiver aberto.
2. Pressione o atalho de outro app. O campo de busca recebe foco. A lista mostra os arquivos diretamente em Downloads, do mais recente para o mais antigo. Digite parte do nome ou use as setas para escolher. Enter avança e Esc volta ou fecha o painel inicial.
3. Digite o nome de uma pasta-base cadastrada ou de uma subpasta dela. O painel mostra nome e caminho. Enter solicita o movimento para o destino selecionado. Se ainda não houver pastas-base, o painel dá acesso à configuração.
4. Quando o movimento termina, o painel fecha e uma confirmação breve mostra onde o arquivo foi parar. Se houver erro, o painel continua aberto e preserva a seleção para você poder tentar de novo ou trocar de destino.

## Conflitos de nome

Mostre nome, caminho, tamanho e data de modificação dos dois arquivos. O conflito é de nome. A interface pode mostrar os dados disponíveis mesmo quando algum metadado estiver ausente.

| Ação | Resultado |
| --- | --- |
| **Escolher outra pasta**, opção inicial | Mantém o download selecionado e volta à busca de destinos. |
| **Excluir download** | Após confirmação com nome e caminho, envia o arquivo recém-baixado ao Lixo e preserva o arquivo do destino. |
| **Substituir no destino** | Após confirmação com nome e caminho, coloca o download no destino e envia a versão anterior ao Lixo. |

Revalide origem e destino antes de efetivar a ação. Se o arquivo mudou desde que o conflito foi exibido, atualize o aviso e peça uma nova decisão. Se origem e destino apontarem para o mesmo item, informe que o arquivo já está naquela pasta. Um diretório encontrado com o mesmo nome bloqueia a operação e oferece outro destino. Execute uma operação de arquivo por vez, inclusive se Enter for pressionado repetidamente.

## Decisões técnicas propostas

- **Projeto nativo.** Use um app macOS em Swift no Xcode. Use SwiftUI para as telas. Use AppKit onde for necessário para mostrar e focar o painel a partir de outro app. Comece com `MenuBarExtra` e `LSUIElement`. No primeiro teste, confira se o foco chega ao campo de busca e retorna ao app anterior ao fechar o painel. Registre o deployment target adotado quando criar o projeto. [MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra) · [NSPanel](https://developer.apple.com/documentation/appkit/nspanel)
- **Atalho global.** Experimente `⌃⌥Espaço` no primeiro teste e confirme que a combinação está livre no Mac. `KeyboardShortcuts`, via Swift Package Manager, é a opção proposta para registrar o atalho. Mantenha o comando de abrir pelo menu como alternativa se houver conflito com a combinação. [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)
- **Acesso aos arquivos.** Parta do modelo de acesso restrito a Downloads e às pastas autorizadas pelo seletor do macOS. Com App Sandbox, valide o entitlement de leitura e escrita em Downloads e o uso de security-scoped bookmarks para recuperar o acesso às pastas-base após reiniciar. Se uma pasta perder acesso ou for removida, mostre como recadastrá-la. Teste também o acesso ao Lixo com o app executando no próprio Mac. [Acesso a arquivos no App Sandbox](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox) · [Mover ao Lixo](https://developer.apple.com/documentation/foundation/filemanager/trashitem(at:resultingitemurl:))
- **Listagem e busca locais.** Use a data de entrada em Downloads quando disponível e a de modificação como fallback documentado. Busque por parte do nome, sem exigir caixa ou acento exatos. Atualize a lista ao abrir o painel e depois de uma operação. Faça acesso ao disco fora da thread de interface e ignore atalhos simbólicos ao percorrer destinos, para evitar sair das bases autorizadas. Preferências locais bastam para guardar as pastas-base. [Data de inclusão em uma pasta](https://developer.apple.com/documentation/foundation/urlresourcekey/addedtodirectorydatekey)
- **Operações de arquivo.** Isole listagem, busca e movimentação da interface para testar com pastas temporárias. Use as operações do Foundation e mantenha o movimento comum sem sobrescrita. Para a substituição, valide `replaceItemAt` com backup retido e de nome único, mantendo o download recuperável até concluir a troca. Só confirme que a substituição terminou depois que a versão anterior estiver no Lixo. Se a movimentação ao Lixo falhar após a troca, preserve a versão anterior e informe onde ela ficou. Um retry precisa reconhecer o resultado parcial e evitar substituir outra vez. [Substituição com backup](https://developer.apple.com/documentation/foundation/filemanager/replaceitemat(_:withitemat:backupitemname:options:))

## Sequência de implementação

| Etapa | Entrega | Tarefas |
| --- | --- | --- |
| 1. Atalho e Downloads | O Stogy abre sobre outro app e permite achar um arquivo pelo teclado. | STG-01 e STG-02 |
| 2. Movimento completo | Uma pasta cadastrada pode ser encontrada pelo caminho e receber o arquivo. | STG-03 e STG-04 |
| 3. Conflitos e validação | As três ações de conflito funcionam. O fluxo é verificado no Mac com arquivos de teste e downloads reais. | STG-05 a STG-07 |

Os critérios de aceite, dependências e testes de cada tarefa estão no [checklist de implementação](todo.md).

## Codex e Dev Team no Nuphos

O repositório ainda está sem commits e sem remoto. Faça a STG-01 em uma sessão Codex no Mac e use o primeiro commit que compilar como base para o Dev Team. Cada bot que editar deve abrir a mesma revisão em sua própria branch e checkout ou worktree. Se o bot rodar em outra máquina, disponibilize uma cópia autorizada do repositório e confirme a revisão antes de atribuir a tarefa. A validação do atalho, das permissões e do Lixo fica numa sessão com macOS, Xcode e acesso à interface. O Nuphos oferece runtimes locais e remotos. [Runtimes do Nuphos](https://github.com/nuphos/nuphos) · [Agentes locais e self-hosted](https://nuphos.ai/changelog/self-hosted-and-local-agents)

| Papel proposto | Trabalho |
| --- | --- |
| **Codex no Mac** | Implemente STG-01 e valide o painel. Depois, integre uma tarefa por vez e mantenha a propriedade da operação de arquivos nas STG-04 a STG-06. |
| **Bot de implementação** | Pode assumir STG-02 ou STG-03 após a primeira base do Xcode. Passe os critérios da tarefa e combine quem conecta a tela antes de editar os mesmos arquivos. |
| **Bot revisor ou de testes** | Revise diferenças e prepare cenários para conflitos e falhas enquanto a implementação avança. Antecipe, em uma sessão macOS, uma prova de acesso ao Lixo com arquivos descartáveis e o mesmo modelo de permissões do app. Peça evidência de que os dois arquivos continuam recuperáveis após falha e de que um Enter repetido não dispara duas ações. |

### Prompt para começar no Codex

```text
Leia tasks/plan.md e tasks/todo.md. Trabalhe apenas na STG-01 do Stogy.
Crie o projeto macOS nativo no Xcode e explique brevemente o papel de
SwiftUI e AppKit nessa tarefa. Implemente o ícone na barra de menus,
sem ícone no Dock, e um painel com campo de busca focado ao disparar
o atalho global de outro app. Esc deve fechar o painel.
Compile o projeto e verifique o comportamento que conseguir observar.
Registre o comando usado, o que passou e o que ainda pede teste manual.
Encerre a tarefa após os critérios de aceite da STG-01.
```
