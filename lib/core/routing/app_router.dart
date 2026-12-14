import '../../features/analysis/presentation/expense_analysis_page.dart';
import '../../features/transactions/presentation/trash_page.dart';
import '../../features/notifications/presentation/alerts_page.dart';
import '../../features/planning/presentation/planning_page.dart';
import '../../features/reimbursements/presentation/reimbursements_page.dart';
import '../../features/debts/presentation/debts_page.dart';
import '../../features/assets/presentation/assets_page.dart';
import '../../features/investments/presentation/investments_page.dart';
import '../../features/accounts/presentation/account_statement_page.dart';
import '../../features/cards/presentation/cards_page.dart';
import '../../features/cards/presentation/debit_cards_page.dart';
import '../../features/cards/presentation/cashback_page.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../features/dashboard/presentation/pages/dashboard_page.dart';
import '../../features/accounts/presentation/accounts_page.dart';
import '../../features/categories/presentation/categories_page.dart';
import '../../features/transactions/presentation/transactions_page.dart';
import '../../features/transactions/domain/financial_transaction.dart';
import '../../features/transfers/presentation/transfers_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import 'somia_shell.dart';
import 'sync_navigation_guard.dart';

abstract final class AppRoutes {
  static const analysisPath = '/analysis';
  static const trashPath = '/trash';
  static const alertsPath = '/alerts';
  static const dashboard = 'dashboard';
  static const dashboardPath = '/';
  static const investments = 'investments';
  static const investmentsPath = '/investments';
  static const debtsPath = '/investments/debts';
  static const assetsPath = '/investments/assets';
  static const cards = 'cards';
  static const cardsPath = '/cards';
  static const debitCardsPath = '/debit-cards';
  static const cashbackPath = '/cashback';
  static const accounts = 'accounts';
  static const accountsPath = '/accounts';
  static const categories = 'categories';
  static const categoriesPath = '/categories';
  static const transactions = 'transactions';
  static const transactionsPath = '/transactions';
  static const income = 'income';
  static const incomePath = '/income';
  static const expenses = 'expenses';
  static const expensesPath = '/expenses';
  static const transfers = 'transfers';
  static const transfersPath = '/transfers';
  static const planningPath = '/planning';
  static const reimbursementsPath = '/people';
  static const settings = 'settings';
  static const settingsPath = '/settings';
}

GoRouter appRouter = createAppRouter();

GoRouter createAppRouter({String initialLocation = AppRoutes.dashboardPath}) {
  syncNavigation.reset();
  return GoRouter(
    observers: [syncNavigation.observer()],
    initialLocation: initialLocation,
    routes: [
      ShellRoute(
          observers: [syncNavigation.observer()],
          builder: (context, state, child) => SomiaSectionBackScope(
              location: state.uri.path,
              child: SomiaShell(location: state.uri.path, child: child)),
          routes: [
            GoRoute(
                path: AppRoutes.analysisPath,
                builder: (context, state) => const ExpenseAnalysisPage()),
            GoRoute(
                path: AppRoutes.trashPath,
                builder: (context, state) => const TrashPage()),
            GoRoute(
                path: AppRoutes.alertsPath,
                builder: (context, state) => const AlertsPage()),
            GoRoute(
                path: AppRoutes.planningPath,
                builder: (context, state) => const PlanningPage()),
            GoRoute(
                path: AppRoutes.reimbursementsPath,
                builder: (context, state) => const ReimbursementsPage()),
            GoRoute(
                path: AppRoutes.debtsPath,
                builder: (context, state) => SomiaSectionBackScope(
                    location: state.uri.path,
                    child:
                        DebtsPage(debtId: state.uri.queryParameters['debt']))),
            GoRoute(
                path: AppRoutes.assetsPath,
                builder: (context, state) => SomiaSectionBackScope(
                    location: state.uri.path, child: const AssetsPage())),
            GoRoute(
                path: AppRoutes.investmentsPath,
                name: AppRoutes.investments,
                builder: (context, state) => SomiaSectionBackScope(
                    location: state.uri.path, child: const InvestmentsPage())),
            GoRoute(
                path: AppRoutes.cashbackPath,
                builder: (context, state) => SomiaSectionBackScope(
                    location: state.uri.path,
                    child: CashbackPage(
                        key: ValueKey(state.uri.toString()),
                        kind: state.uri.queryParameters['kind'],
                        cardId: state.uri.queryParameters['card'],
                        receiptId: state.uri.queryParameters['receipt']))),
            GoRoute(
                path: AppRoutes.debitCardsPath,
                builder: (context, state) => SomiaSectionBackScope(
                    location: state.uri.path, child: const DebitCardsPage())),
            GoRoute(
                path: AppRoutes.cardsPath,
                name: AppRoutes.cards,
                builder: (context, state) => CardsPage(
                    key: ValueKey(state.uri.toString()),
                    initialStatement:
                        state.uri.queryParameters['view'] == 'statement',
                    cardId: state.uri.queryParameters['card'],
                    month: DateTime.tryParse(
                        state.uri.queryParameters['month'] ?? ''))),
            GoRoute(
              path: AppRoutes.transfersPath,
              name: AppRoutes.transfers,
              builder: (context, state) => SomiaSectionBackScope(
                  location: state.uri.path,
                  child: TransfersPage(
                      key: ValueKey(state.uri.queryParameters['create']),
                      startCreate: state.uri.queryParameters['create'] == '1')),
            ),
            GoRoute(
              path: AppRoutes.transactionsPath,
              name: AppRoutes.transactions,
              builder: (context, state) => SomiaSectionBackScope(
                  location: state.uri.path,
                  child: TransactionsPage(
                      key: ValueKey(state.uri.queryParameters['create']),
                      initialCreateType: state.uri.queryParameters['create'])),
            ),
            GoRoute(
              path: AppRoutes.incomePath,
              name: AppRoutes.income,
              builder: (context, state) => SomiaSectionBackScope(
                  location: state.uri.path,
                  child: TransactionsPage(
                      key: ValueKey(state.uri.toString()),
                      sectionType: TransactionType.income,
                      initialCreateType:
                          state.uri.queryParameters['create'] == '1'
                              ? 'income'
                              : null)),
            ),
            GoRoute(
              path: AppRoutes.expensesPath,
              name: AppRoutes.expenses,
              builder: (context, state) => SomiaSectionBackScope(
                  location: state.uri.path,
                  child: TransactionsPage(
                      key: ValueKey(state.uri.toString()),
                      sectionType: TransactionType.expense,
                      initialCreateType:
                          state.uri.queryParameters['create'] == '1'
                              ? 'expense'
                              : null)),
            ),
            GoRoute(
              path: AppRoutes.categoriesPath,
              name: AppRoutes.categories,
              builder: (context, state) => SomiaSectionBackScope(
                  location: state.uri.path, child: const CategoriesPage()),
            ),
            GoRoute(
              path: AppRoutes.accountsPath,
              name: AppRoutes.accounts,
              builder: (context, state) => SomiaSectionBackScope(
                  location: state.uri.path, child: const AccountsPage()),
              routes: [
                GoRoute(
                    path: ':accountId',
                    builder: (context, state) => AccountStatementPage(
                        key: ValueKey(state.pathParameters['accountId']),
                        accountId: state.pathParameters['accountId']!))
              ],
            ),
            GoRoute(
              path: AppRoutes.settingsPath,
              name: AppRoutes.settings,
              builder: (context, state) =>
                  SettingsPage(section: state.uri.queryParameters['section']),
            ),
            GoRoute(
              path: AppRoutes.dashboardPath,
              name: AppRoutes.dashboard,
              builder: (context, state) => SomiaSectionBackScope(
                  location: state.uri.path, child: const DashboardPage()),
            ),
          ]),
    ],
  );
}
