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
