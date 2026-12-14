# Notificações e lembretes

Planejamento aprovado em 14/12/2026. Os lembretes são locais: o próprio aparelho
agenda os avisos, sem servidor e sem enviar dados para fora. Funciona offline.

## Decisões

- **Formato:** um resumo diário, por exemplo "Hoje vencem 3 contas · R$ 1.240,00".
  Tocar abre a lista do dia, onde dá para efetivar. Vencidos e faturas de cartão
  saem em avisos separados.
- **O que avisa:**
  - despesas a pagar, incluindo recorrentes, parcelas e parcelas de dívidas;
  - faturas de cartão, pelo valor em aberto;
  - receitas a receber;
  - orçamentos que passam de 80% ou do limite.
- **Quando:** padrão de 1 dia antes e no dia, às 8h. Antecedência e horário
  podem ser mudados.
- **Valores:** aparecem na notificação por padrão. A opção "Ocultar valores nas
  notificações" troca o texto por "3 contas vencem hoje".

## Funcionamento

1. **Reagendamento:** ao abrir o app, após salvar uma alteração e após cada
   sincronização aplicada, o app recalcula a janela dos próximos 30 dias.
   Ele cancela os avisos agendados e cria os novos. Uma conta efetivada em
   outro aparelho deixa de ser lembrada assim que a sincronização chega.
2. **Fonte dos dados:**
   - lançamentos pendentes (`transaction_events` sem `effective_at`), por
     `due_at`;
   - faturas com saldo em aberto, por `card_invoices.due_at`;
   - transferências agendadas.

   Valem as mesmas regras de "Ainda este mês" no Resumo. Contas fora do saldo
   ficam de fora.
3. **Vencidos:** o que passou do vencimento sem efetivar gera um aviso diário
   "Você tem N contas vencidas", por até 7 dias.
4. **Orçamentos:** a verificação roda depois de salvar uma despesa. Cada limite
   (80% ou ultrapassado) é avisado uma vez por categoria e por mês.
5. **Preferências:** ficam fora do banco, como as da sincronização automática,
   porque cada aparelho decide os próprios avisos. Por isso não são
   sincronizadas nem entram no backup.
6. **Central no app:** um sino no Resumo lista os avisos dos próximos dias e os
   vencidos, e cada item abre o lançamento.

## Plataformas

- **Biblioteca:** `flutter_local_notifications`, a mesma no Android e no Windows.
- **Android 13+:** a permissão `POST_NOTIFICATIONS` é pedida só quando o usuário
  liga os lembretes.
- **Horário:** o app não usa alarme exato. O aviso pode atrasar alguns minutos,
  o que basta para vencimentos e evita a permissão restrita.
- **Reinício:** o receiver de boot reagenda os avisos quando o celular reinicia.
- **Windows:** os avisos são agendados no próprio Windows. Só é garantido que
  apareçam com o app aberto ou minimizado. Com o app fechado não foi testado.

## Tela: Configurações › Notificações

- Chave geral "Lembretes" (pede a permissão ao ligar).
- Tipos: Despesas a pagar, Faturas de cartão, Receitas a receber,
  Transferências agendadas, Lembrar contas vencidas e Orçamentos.
- Antecedência: no dia, 1 dia antes (padrão) ou 3 dias antes.
- Horário: padrão 8h.
- Ocultar valores nas notificações.
- "Enviar aviso de teste" e a situação da permissão do sistema.

## Fases

1. Biblioteca, permissão, preferências, a tela acima e o resumo diário de
   despesas, receitas e faturas. **Implementada.**
2. Avisos de vencidos, transferências agendadas e a central (sino) no Resumo.
   **Implementada.**
3. Alertas de orçamento e a ação "Marcar como pago" direto na notificação.
   **Implementada.**

## Implementação

- **Código:** `lib/features/notifications/`.
  - `domain/reminder_planner.dart` monta os avisos (função pura, testada).
  - `data/reminder_controller.dart` reagenda quando a base muda, ao voltar ao
    app e após uma restauração.
  - `data/notification_gateway.dart` faz a ponte com `flutter_local_notifications`.
- **Fonte dos dados:** `loadUpcomingDues`, a mesma consulta do "Ainda este mês"
  do Resumo.
- **Preferências:** `somia-notifications.json`, na pasta de suporte do app.
- **Ids dos avisos:** `AAAAMMDD × 10 + posição`. O resumo usa a posição 0, as
  faturas de 1 a 8 e o aviso de vencidas a 9.
- **Vencidas:** despesas e faturas não pagas geram, às 8h, "Você tem N contas
  vencidas" por até 7 dias após o vencimento. Receitas e transferências
  atrasadas não entram nesse aviso. Como tudo é reagendado quando a base muda,
  efetivar a conta cancela os próximos avisos.
- **Transferências:** pendentes ou com efetivação de hoje em diante, entre
  contas não excluídas. Entram no resumo diário com o valor, sem sinal. A
  descrição padrão "Transferência" vira "Transferência Origem → Destino".
- **Toque no aviso:** o resumo e o de vencidas abrem a central de avisos; a
  fatura abre o cartão.
- **Central de avisos** (`presentation/alerts_page.dart`, rota `/alerts`):
  aberta pelo sino do Resumo. Mostra o que vence hoje, as vencidas, o que vence
  amanhã e um atalho para os próximos 7 dias. "Efetivar" e "Receber" usam a
  mesma escolha de data do Resumo; "Pagar" abre a fatura no cartão. O número no
  sino conta o que vence hoje ou venceu, e só aparece no mês atual.
- **Android:** compileSdk 37, desugaring, receivers de agendamento e de boot, e
  o ícone `ic_stat_somia`.
- **Alertas de orçamento** (`domain/budget_alerts.dart`): usam o gasto
  previsto do mês, a mesma conta do Planejamento. Saem na hora, no canal
  "Orçamentos", ao chegar a 80% e ao passar do limite, uma vez por nível,
  categoria e mês. Se o orçamento passa direto do limite, sai só esse aviso.
  Com mais de três alertas de uma vez (por exemplo, ao ligar a opção), sai um
  aviso único "N orçamentos pedem atenção". Os alertas já exibidos ficam em
  `somia-notification-alerts.json`, que guarda só o mês atual. A verificação
  roda junto com o reagendamento, depois de cada alteração na base. Tocar no
  alerta abre o Planejamento. A central mostra os orçamentos a partir de 80%.
- **Marcar como pago:** no Android, o resumo do dia com uma só conta e o aviso
  de uma só conta vencida ganham o botão "Marcar como pago" ("recebido" para
  receitas, "feita" para transferências). O botão abre o app, efetiva com a
  data de hoje e mostra uma mensagem com "Desfazer". Antes de efetivar, o app
  confere se o item ainda está pendente e sem pagamentos vinculados. Faturas
  não têm o botão, porque o pagamento precisa da conta e do valor.
