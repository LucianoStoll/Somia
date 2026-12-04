/// Composição do saldo consolidado de uma única moeda no corte mensal.
class BalanceDetails {
  const BalanceDetails(
      {required this.openingMinor,
      this.incomeMinor = 0,
      this.expenseMinor = 0,
      this.transferInMinor = 0,
      this.transferOutMinor = 0,
      this.cardPaymentsMinor = 0,
      this.pendingIncomeMinor = 0,
      this.pendingExpenseMinor = 0,
      this.pendingTransferInMinor = 0,
      this.pendingTransferOutMinor = 0,
      this.pendingInvoicesMinor = 0,
      int? monthPendingIncomeMinor,
      int? monthPendingExpenseMinor,
      int? monthPendingInvoicesMinor})
      : monthPendingIncomeMinor = monthPendingIncomeMinor ?? pendingIncomeMinor,
        monthPendingExpenseMinor =
            monthPendingExpenseMinor ?? pendingExpenseMinor,
        monthPendingInvoicesMinor =
            monthPendingInvoicesMinor ?? pendingInvoicesMinor;
  final int openingMinor,
      incomeMinor,
      expenseMinor,
      transferInMinor,
      transferOutMinor,
      cardPaymentsMinor;
  final int pendingIncomeMinor,
      pendingExpenseMinor,
      pendingTransferInMinor,
      pendingTransferOutMinor,
      pendingInvoicesMinor;

  /// O que ainda falta receber ou pagar com vencimento no próprio mês.
  /// Em meses futuros não inclui pendências dos meses anteriores, que já
  /// entram no saldo previsto; no mês atual e nos passados inclui atrasos.
  final int monthPendingIncomeMinor,
      monthPendingExpenseMinor,
      monthPendingInvoicesMinor;
  int get currentMinor =>
      openingMinor +
      incomeMinor -
      expenseMinor +
      transferInMinor -
      transferOutMinor -
      cardPaymentsMinor;
  int get projectedMinor =>
      currentMinor +
      pendingIncomeMinor -
      pendingExpenseMinor +
      pendingTransferInMinor -
      pendingTransferOutMinor -
      pendingInvoicesMinor;
}
