import 'dart:convert';
import 'dart:io';

import '../domain/reminder_settings.dart';

abstract class ReminderSettingsStore {
  Future<ReminderSettings> load();
  Future<void> save(ReminderSettings settings);
}

/// Arquivo JSON na pasta de suporte do app, fora da base e do backup.
class FileReminderSettingsStore implements ReminderSettingsStore {
  FileReminderSettingsStore(this.file);
  final File file;

  @override
  Future<ReminderSettings> load() async {
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is Map<String, dynamic>) return ReminderSettings.fromJson(data);
    } on FileSystemException {
      // Sem arquivo: primeira vez neste aparelho.
    } on FormatException {
      // Arquivo corrompido: volta ao padrão, com os lembretes desligados.
    }
    return const ReminderSettings();
  }

  @override
  Future<void> save(ReminderSettings settings) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(settings.toJson()), flush: true);
    await temporary.rename(file.path);
  }
}

class MemoryReminderSettingsStore implements ReminderSettingsStore {
  MemoryReminderSettingsStore([this.value = const ReminderSettings()]);
  ReminderSettings value;
  @override
  Future<ReminderSettings> load() async => value;
  @override
  Future<void> save(ReminderSettings settings) async => value = settings;
}

/// Alertas de orçamento já exibidos, para não repetir no mesmo mês.
abstract class SentAlertsStore {
  Future<Set<String>> load();
  Future<void> save(Set<String> keys);
}

class FileSentAlertsStore implements SentAlertsStore {
  FileSentAlertsStore(this.file);
  final File file;

  @override
  Future<Set<String>> load() async {
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is List) return data.whereType<String>().toSet();
    } on FileSystemException {
      // Nenhum alerta exibido ainda.
    } on FormatException {
      // Arquivo corrompido: no pior caso, um alerta se repete.
    }
    return {};
  }

  @override
  Future<void> save(Set<String> keys) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(keys.toList()..sort()),
        flush: true);
    await temporary.rename(file.path);
  }
}

class MemorySentAlertsStore implements SentAlertsStore {
  MemorySentAlertsStore([Set<String>? keys]) : keys = keys ?? {};
  Set<String> keys;
  @override
  Future<Set<String>> load() async => Set.of(keys);
  @override
  Future<void> save(Set<String> keys) async => this.keys = Set.of(keys);
}
