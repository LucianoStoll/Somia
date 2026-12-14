import '../../features/balances/domain/monthly_cash_flow.dart';
import '../../features/balances/data/sqlite_monthly_cash_flow_repository.dart';
import '../preferences/interface_preferences.dart';
import '../theme/theme_controller.dart';
import '../../features/analysis/data/expense_analysis_repository.dart';
import '../../features/attachments/data/attachments_repository.dart';
import '../../features/transactions/data/movement_management_repository.dart';
import '../../features/planning/data/planning_repository.dart';
import '../../features/reimbursements/data/reimbursements_repository.dart';
import '../../features/debts/domain/debt.dart';
import '../../features/debts/data/sqlite_debts_repository.dart';
import '../../features/assets/domain/asset.dart';
import '../../features/assets/data/sqlite_assets_repository.dart';
import '../../features/investments/domain/investment.dart';
import '../../features/investments/data/sqlite_investments_repository.dart';
import 'dart:io';
import '../../features/csv_import/domain/csv_import.dart';
import '../../features/csv_import/data/sqlite_csv_import_repository.dart';
import '../sync/auto_sync_controller.dart';
import '../routing/sync_navigation_guard.dart';
import '../sync/sync_manager.dart';
import '../sync/sync_store.dart';
import '../sync/drive_sync_api.dart';
import '../drive/drive_backup.dart';
import '../drive/windows_drive_auth.dart';
import '../drive/drive_backup_manager.dart';
import '../../features/accounts/data/account_statement_repository.dart';
import '../../features/transactions/data/category_history_repository.dart';
import '../../features/cards/data/cards_repository.dart';
import '../../features/cards/data/debit_cards_repository.dart';
import '../../features/cards/data/cashback_repository.dart';
import 'package:get_it/get_it.dart';
import '../../features/notifications/data/notification_gateway.dart';
import '../../features/notifications/data/reminder_controller.dart';
import '../../features/notifications/data/reminder_settings_store.dart';
import 'package:path_provider/path_provider.dart';

import '../config/app_environment.dart';
import '../database/app_database.dart';
import '../database/backup_manager.dart';
import '../database/local_backup_store.dart';
import '../../features/accounts/data/sqlite_accounts_repository.dart';
import '../../features/accounts/domain/accounts_repository.dart';
import '../../features/categories/data/sqlite_categories_repository.dart';
import '../../features/categories/domain/categories_repository.dart';
import '../../features/transactions/data/sqlite_transactions_repository.dart';
import '../../features/transactions/domain/transactions_repository.dart';
import '../../features/transfers/data/sqlite_transfers_repository.dart';
import '../../features/transfers/domain/transfers_repository.dart';
import '../../features/balances/data/sqlite_balances_repository.dart';
import '../../features/balances/domain/balances_repository.dart';
import '../../features/dashboard/data/sqlite_dashboard_repository.dart';
import '../../features/dashboard/domain/dashboard_repository.dart';

final getIt = GetIt.instance;

Future<void> configureDependencies(AppEnvironment environment) async {
  if (getIt.isRegistered<AppEnvironment>()) {
    await getIt.reset();
  }

  getIt.registerSingleton<AppEnvironment>(environment);
  final support = await getApplicationSupportDirectory();
  final preferences =
      InterfacePreferences(File('${support.path}/somia-interface.json'));
  await preferences.load();
  getIt.registerSingleton<InterfacePreferences>(preferences);
  getIt.registerSingleton<ThemeController>(ThemeController(preferences));
  final database = AppDatabase.open();
  try {
    // Força a abertura e a criação/migration antes de exibir a interface.
    await database.customSelect('PRAGMA user_version').getSingle();
  } catch (_) {
    await database.close();
    rethrow;
  }
  getIt.registerSingleton<AppDatabase>(database, dispose: (db) => db.close());
  getIt.registerSingleton<BackupManager>(
      BackupManager(
          database, LocalBackupStore(await getApplicationSupportDirectory())),
      dispose: (manager) => manager.dispose());
  if (Platform.isAndroid || Platform.isWindows) {
    getIt.registerSingleton<DriveBackupManager>(
        DriveBackupManager(
            getIt<BackupManager>(),
            DriveBackupApi(
                Platform.isWindows
                    ? WindowsDriveAuth(
                        WindowsDesktopVault(
                            await getApplicationSupportDirectory()),
                        IoDriveTransport())
                    : AndroidDriveAuth(),
                IoDriveTransport())),
        dispose: (manager) => manager.dispose());
    final local = getIt<BackupManager>();
    final drive = getIt<DriveBackupManager>();
    getIt.registerSingleton<SyncManager>(
        SyncManager(local, drive, SyncStore(database, local.store),
            DriveSyncApi(drive.api),
            primaryAllowed: Platform.isAndroid),
        dispose: (manager) => manager.dispose());
  }
  if (getIt.isRegistered<SyncManager>()) {
    getIt.registerSingleton<AutoSyncController>(
        AutoSyncController(getIt<SyncManager>(),
            FileAutoSyncPreference(getIt<BackupManager>().store.directory),
            safeToApply: () => syncNavigation.safe),
        dispose: (controller) => controller.dispose());
  }
  if (Platform.isAndroid || Platform.isWindows) {
    // Preferências fora da base: não sincronizam nem entram no backup.
    getIt.registerSingleton<ReminderController>(
        ReminderController(
            store: FileReminderSettingsStore(
                File('${support.path}/somia-notifications.json')),
            gateway: LocalNotificationGateway(),
            loadDue: dueItemsFromDatabase(database),
            loadBudgets: budgetUsageFromDatabase(database),
            sentAlerts: FileSentAlertsStore(
                File('${support.path}/somia-notification-alerts.json')),
            settler: DatabaseReminderSettler(database,
                transactions: () => getIt<TransactionsRepository>(),
                transfers: () => getIt<TransfersRepository>())),
        dispose: (controller) => controller.dispose());
  }
  getIt.registerLazySingleton<AccountStatementRepository>(
      () => AccountStatementRepository(getIt<AppDatabase>()));
  getIt.registerLazySingleton<AccountsRepository>(
    () => SqliteAccountsRepository(getIt<AppDatabase>()),
  );

  getIt.registerLazySingleton<CategoriesRepository>(
    () => SqliteCategoriesRepository(getIt<AppDatabase>()),
  );

  getIt.registerLazySingleton<CategoryHistoryRepository>(
    () => CategoryHistoryRepository(getIt<AppDatabase>()),
  );

  getIt.registerLazySingleton<TransactionsRepository>(
    () => SqliteTransactionsRepository(getIt<AppDatabase>()),
  );

  getIt.registerLazySingleton<TransfersRepository>(
    () => SqliteTransfersRepository(getIt<AppDatabase>()),
  );

  getIt.registerLazySingleton<BalancesRepository>(
    () => SqliteBalancesRepository(getIt<AppDatabase>()),
  );

  getIt.registerLazySingleton<MonthlyCashFlowRepository>(
    () => SqliteMonthlyCashFlowRepository(getIt<AppDatabase>()),
  );
  getIt.registerLazySingleton<DashboardRepository>(
    () => SqliteDashboardRepository(getIt<AppDatabase>()),
  );

  getIt.registerLazySingleton<ExpenseAnalysisRepository>(
      () => ExpenseAnalysisRepository(getIt<AppDatabase>()));

  getIt.registerLazySingleton<CashbackRepository>(
      () => CashbackRepository(getIt<AppDatabase>()));
  getIt.registerLazySingleton<DebitCardsRepository>(
      () => DebitCardsRepository(getIt<AppDatabase>()));

  getIt.registerLazySingleton<CardsRepository>(
      () => CardsRepository(getIt<AppDatabase>()));

  getIt.registerLazySingleton<CsvImportRepository>(() =>
      SqliteCsvImportRepository(database, maintenance: getIt<BackupManager>()));

  getIt.registerLazySingleton<DebtsRepository>(
      () => SqliteDebtsRepository(database));
  getIt.registerLazySingleton<AssetsRepository>(
      () => SqliteAssetsRepository(database));
  getIt.registerLazySingleton<InvestmentsRepository>(
      () => SqliteInvestmentsRepository(database));

  getIt.registerLazySingleton<ReimbursementsRepository>(
      () => ReimbursementsRepository(database));

  getIt.registerLazySingleton<PlanningRepository>(
      () => PlanningRepository(database));

  getIt.registerLazySingleton<MovementManagementRepository>(
      () => MovementManagementRepository(database));

  getIt.registerLazySingleton<AttachmentsRepository>(
      () => AttachmentsRepository(database));

  // As dependências de cada feature serão registradas aqui por módulo.
}
