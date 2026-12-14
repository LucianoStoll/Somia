import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_planner.dart';

/// Acesso às notificações do sistema; nos testes, uma versão em memória.
abstract class NotificationGateway {
  /// [onOpen] recebe o payload quando o usuário toca num aviso, inclusive
  /// quando o toque abriu o app; [action] é o botão tocado, se houver.
  Future<void> initialize(
      void Function(String? payload, String? action) onOpen);

  /// `null` quando o sistema não informa (Windows).
  Future<bool?> permissionGranted();
  Future<bool> requestPermission();

  /// Troca todos os avisos agendados por [reminders].
  Future<void> replace(List<PlannedReminder> reminders);
  Future<void> showNow(String title, String body);

  /// Exibe na hora um alerta de orçamento, que abre o Planejamento.
  Future<void> showAlert(int id, String title, String body);
}

/// Id do botão "Marcar como pago" nas notificações.
const settleActionId = 'settle';

/// O payload leva o alvo da ação junto: `summary|transaction:<id>`.
String encodeReminderPayload(PlannedReminder reminder) =>
    reminder.settle == null
        ? reminder.payload
        : '${reminder.payload}|${reminder.settle}';

/// Separa o payload gravado em (destino, alvo da ação).
(String?, String?) decodeReminderPayload(String? payload) {
  if (payload == null) return (null, null);
  final split = payload.indexOf('|');
  return split < 0
      ? (payload, null)
      : (payload.substring(0, split), payload.substring(split + 1));
}

class LocalNotificationGateway implements NotificationGateway {
  LocalNotificationGateway([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();
  final FlutterLocalNotificationsPlugin _plugin;

  static const _testId = 1;
  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'somia_due',
      'Vencimentos',
      channelDescription: 'Lembretes de contas, receitas e faturas',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      styleInformation: BigTextStyleInformation(''),
    ),
    windows: WindowsNotificationDetails(),
  );
  static const _budgetDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'somia_budget',
      'Orçamentos',
      channelDescription: 'Alertas de 80% e de limite dos orçamentos',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      styleInformation: BigTextStyleInformation(''),
    ),
    windows: WindowsNotificationDetails(),
  );

  /// Com ação, o botão abre o app, que efetiva e oferece "Desfazer".
  static NotificationDetails _detailsFor(PlannedReminder reminder) =>
      reminder.settleLabel == null
          ? _details
          : NotificationDetails(
              android: AndroidNotificationDetails(
                'somia_due',
                'Vencimentos',
                channelDescription: 'Lembretes de contas, receitas e faturas',
                importance: Importance.defaultImportance,
                priority: Priority.defaultPriority,
                styleInformation: const BigTextStyleInformation(''),
                actions: [
                  AndroidNotificationAction(
                    settleActionId,
                    reminder.settleLabel!,
                    showsUserInterface: true,
                  ),
                ],
              ),
              windows: const WindowsNotificationDetails(),
            );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> initialize(
      void Function(String? payload, String? action) onOpen) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_somia'),
        windows: WindowsInitializationSettings(
          appName: 'Somia',
          appUserModelId: 'Somia.Finapp',
          guid: '6f1c2a8e-4b7d-4e39-9a51-2d8c7f3e0b64',
          groupName: 'somia',
        ),
      ),
      onDidReceiveNotificationResponse: (response) =>
          onOpen(response.payload, response.actionId),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      final response = launch!.notificationResponse;
      onOpen(response?.payload, response?.actionId);
    }
  }

  @override
  Future<bool?> permissionGranted() async =>
      Platform.isAndroid ? await _android?.areNotificationsEnabled() : null;

  @override
  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> replace(List<PlannedReminder> reminders) async {
    // Cancela só os agendados: avisos já exibidos continuam na bandeja.
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (pending.id != _testId) await _plugin.cancel(id: pending.id);
    }
    final now = DateTime.now();
    for (final reminder in reminders) {
      if (!reminder.at.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: reminder.id,
        scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
        notificationDetails: _detailsFor(reminder),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: reminder.title,
        body: reminder.body,
        payload: encodeReminderPayload(reminder),
      );
    }
  }

  @override
  Future<void> showNow(String title, String body) => _plugin.show(
      id: _testId,
      title: title,
      body: body,
      notificationDetails: _details,
      payload: 'summary');

  @override
  Future<void> showAlert(int id, String title, String body) => _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _budgetDetails,
      payload: 'planning');
}

/// Versão em memória para testes e plataformas sem notificações.
class MemoryNotificationGateway implements NotificationGateway {
  MemoryNotificationGateway({this.granted = true, this.grantOnRequest = true});
  bool? granted;
  bool grantOnRequest;
  List<PlannedReminder> scheduled = const [];
  final shown = <(String, String)>[];
  final alerts = <(int, String, String)>[];
  int requests = 0;
  void Function(String? payload, String? action)? onOpen;

  @override
  Future<void> initialize(
          void Function(String? payload, String? action) onOpen) async =>
      this.onOpen = onOpen;
  @override
  Future<bool?> permissionGranted() async => granted;
  @override
  Future<bool> requestPermission() async {
    requests++;
    granted = grantOnRequest;
    return grantOnRequest;
  }

  @override
  Future<void> replace(List<PlannedReminder> reminders) async =>
      scheduled = List.of(reminders);
  @override
  Future<void> showNow(String title, String body) async =>
      shown.add((title, body));
  @override
  Future<void> showAlert(int id, String title, String body) async =>
      alerts.add((id, title, body));
}
