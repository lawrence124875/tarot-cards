import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'journal_entry.dart';
import 'journal_store.dart';

/// 塔羅日記存成 App 私有資料夾裡的一個 JSON 檔（只在手機上，不上傳）。
/// 先寫暫存檔再改名，避免寫到一半當掉而毀損。
class FileJournalStore extends JournalStore {
  FileJournalStore({Future<Directory> Function()? directory})
      : _directory = directory ?? getApplicationDocumentsDirectory;

  static const _schemaVersion = 1;

  final Future<Directory> Function() _directory;
  List<JournalEntry>? _cache;
  Future<List<JournalEntry>>? _loading;
  Future<void> _writing = Future.value();

  Future<File> _file() async {
    final dir = await _directory();
    return File('${dir.path}/journal.json');
  }

  /// 同時多次呼叫只讀一次檔。
  Future<List<JournalEntry>> _load() {
    if (_cache != null) return Future.value(_cache!);
    return _loading ??= _read().then((list) => _cache = list);
  }

  Future<List<JournalEntry>> _read() async {
    final list = <JournalEntry>[];
    File? f;
    try {
      f = await _file();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        for (final e in (data['entries'] as List? ?? const [])) {
          if (e is Map<String, dynamic>) {
            final entry = JournalEntry.tryFromJson(e);
            if (entry != null) list.add(entry);
          }
        }
      }
    } catch (_) {
      // 檔案毀損時不讓 App 壞掉，改從空清單開始；但原檔先改名保存，
      // 下一次存檔才不會把舊紀錄整個蓋掉（2026-12-29 修正：之前會直接覆寫）。
      list.clear();
      if (f != null) await _setAside(f);
    }
    return list;
  }

  Future<void> _setAside(File f) async {
    try {
      if (!await f.exists()) return;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await f.rename('${f.path}.corrupt-$stamp');
    } catch (_) {
      // 改名失敗也不擋使用
    }
  }

  /// 依序寫檔。上一次寫檔失敗不影響下一次（之前一次失敗會讓之後全部失敗）。
  Future<void> _persist() {
    final snapshot = [..._cache!];
    final next = _writing.catchError((_) {}).then((_) async {
      final f = await _file();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'schemaVersion': _schemaVersion,
          'entries': [for (final e in snapshot) e.toJson()],
        }),
        flush: true,
      );
      await tmp.rename(f.path);
    });
    _writing = next;
    return next;
  }

  @override
  Future<List<JournalEntry>> all() async =>
      [...await _load()]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<void> save(JournalEntry entry) async {
    final list = await _load();
    final i = list.indexWhere((e) => e.id == entry.id);
    if (i >= 0) {
      list[i] = entry;
    } else {
      list.add(entry);
    }
    notifyListeners();
    await _persist();
  }

  /// 一次寫檔（不逐筆 save）。
  @override
  Future<List<JournalEntry>> addMissing(List<JournalEntry> entries) async {
    final list = await _load();
    final have = {for (final e in list) e.id};
    final added = [for (final e in entries) if (have.add(e.id)) e];
    if (added.isEmpty) return added;
    list.addAll(added);
    notifyListeners();
    await _persist();
    return added;
  }

  @override
  Future<void> delete(String id) async {
    (await _load()).removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist();
  }

  /// 一次寫檔（不逐筆 delete）。
  @override
  Future<void> deleteMany(Iterable<String> ids) async {
    final set = ids.toSet();
    if (set.isEmpty) return;
    (await _load()).removeWhere((e) => set.contains(e.id));
    notifyListeners();
    await _persist();
  }
}
