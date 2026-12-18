# Changelog do Stogy

## Em desenvolvimento · v0.2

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
