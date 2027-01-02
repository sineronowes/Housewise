import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'files.dart';
import 'util.dart';

typedef DbRow = Map<String, Object?>;

/// Local SQLite storage. Everything stays on the device.
class Db {
  static Database? _db;

  static Future<Database> get db async {
    final existing = _db;
    if (existing != null) return existing;
    final path = p.join(await getDatabasesPath(), 'housewise.db');
    final opened = await openDatabase(
      path,
      version: 7,
      onCreate: (d, v) async {
        await d.execute('CREATE TABLE transactions('
            'id INTEGER PRIMARY KEY AUTOINCREMENT,'
            'type TEXT NOT NULL,'
            'amount REAL NOT NULL,'
            'category TEXT NOT NULL,'
            'note TEXT,'
            'date TEXT NOT NULL)');
        await d.execute('CREATE TABLE budgets('
            'category TEXT PRIMARY KEY,'
            'amount REAL NOT NULL)');
        await d.execute('CREATE TABLE bills('
            'id INTEGER PRIMARY KEY AUTOINCREMENT,'
            'type TEXT NOT NULL,'
            'month TEXT NOT NULL,'
            'units REAL,'
            'amount REAL NOT NULL,'
            'due TEXT,'
            'paid INTEGER NOT NULL DEFAULT 0,'
            'note TEXT)');
        await _createV2(d);
        await _createV3(d);
        await _addNoteMedia(d);
        await _createV5(d);
        await _addTaskRemind(d);
        await _createV7(d);
      },
      onUpgrade: (d, oldV, newV) async {
        if (oldV < 2) await _createV2(d);
        if (oldV < 3) await _createV3(d);
        if (oldV < 4) await _addNoteMedia(d);
        if (oldV < 5) await _createV5(d);
        if (oldV < 6) await _addTaskRemind(d);
        if (oldV < 7) await _createV7(d);
      },
    );
    _db = opened;
    return opened;
  }

  static Future<void> _createV5(Database d) async {
    await d.execute('CREATE TABLE IF NOT EXISTS tasks('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'title TEXT NOT NULL,'
        'details TEXT,'
        'start TEXT NOT NULL,'
        'every INTEGER NOT NULL DEFAULT 0,'
        'unit TEXT NOT NULL DEFAULT \'month\','
        'cat TEXT)');
    await d.execute('CREATE TABLE IF NOT EXISTS task_done('
        'task_id INTEGER NOT NULL,'
        'date TEXT NOT NULL,'
        'PRIMARY KEY(task_id, date))');
    try {
      await d.execute('ALTER TABLE receipts ADD COLUMN remind TEXT');
    } catch (_) {}
  }

  static Future<void> _createV7(Database d) async {
    await d.execute('CREATE TABLE IF NOT EXISTS period_log('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'start TEXT NOT NULL)');
  }

  /// Period start dates, oldest first.
  static Future<List<DbRow>> periods() async {
    final d = await db;
    return d.query('period_log', orderBy: 'start ASC');
  }

  static Future<void> addPeriod(String iso) async {
    final d = await db;
    final have = await d.query('period_log', where: 'start = ?', whereArgs: [iso]);
    if (have.isEmpty) await d.insert('period_log', {'start': iso});
  }

  static Future<void> deletePeriod(int id) async {
    final d = await db;
    await d.delete('period_log', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> _addTaskRemind(Database d) async {
    try {
      await d.execute("ALTER TABLE tasks ADD COLUMN remind TEXT DEFAULT 'same'");
    } catch (_) {}
  }

  static Future<void> _addNoteMedia(Database d) async {
    for (final col in ['image', 'drawing', 'audio']) {
      try {
        await d.execute('ALTER TABLE notes ADD COLUMN $col TEXT');
      } catch (_) {}
    }
  }

  static Future<void> _createV2(Database d) async {
    await d.execute('CREATE TABLE IF NOT EXISTS meters('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'name TEXT NOT NULL,'
        'type TEXT NOT NULL,'
        'meter_no TEXT,'
        'unit TEXT)');
    await d.execute('CREATE TABLE IF NOT EXISTS meter_readings('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'meter_id INTEGER NOT NULL,'
        'value REAL NOT NULL,'
        'date TEXT NOT NULL,'
        'photo TEXT,'
        'source TEXT,'
        'note TEXT)');
    await d.execute('CREATE TABLE IF NOT EXISTS notes('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'title TEXT,'
        'body TEXT,'
        'is_list INTEGER NOT NULL DEFAULT 0,'
        'color INTEGER NOT NULL DEFAULT 0,'
        'pinned INTEGER NOT NULL DEFAULT 0,'
        'updated TEXT NOT NULL)');
  }

  static Future<void> _createV3(Database d) async {
    await d.execute('CREATE TABLE IF NOT EXISTS receipts('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'title TEXT NOT NULL,'
        'store TEXT,'
        'amount REAL,'
        'date TEXT NOT NULL,'
        'category TEXT,'
        'note TEXT,'
        'photo TEXT)');
    await d.execute('CREATE TABLE IF NOT EXISTS warranties('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'item TEXT NOT NULL,'
        'brand TEXT,'
        'store TEXT,'
        'serial TEXT,'
        'purchase TEXT NOT NULL,'
        'months INTEGER NOT NULL,'
        'expiry TEXT NOT NULL,'
        'note TEXT,'
        'photo TEXT)');
  }

  // ---- income & expenses ----

  /// Transactions dated on or after [fromIso] (yyyy-MM-dd).
  static Future<List<DbRow>> txSince(String fromIso) async {
    final d = await db;
    return d.query('transactions',
        where: 'date >= ?', whereArgs: [fromIso], orderBy: 'date ASC');
  }

  static Future<List<DbRow>> txOfMonth(String key) async {
    final d = await db;
    return d.query(
      'transactions',
      where: 'date LIKE ?',
      whereArgs: ['$key-%'],
      orderBy: 'date DESC, id DESC',
    );
  }

  static Future<void> saveTx(DbRow row) async {
    final d = await db;
    final data = Map<String, Object?>.from(row);
    final id = data.remove('id');
    if (id == null) {
      await d.insert('transactions', data);
    } else {
      await d.update('transactions', data, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<void> deleteTx(int id) async {
    final d = await db;
    await d.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  static Future<double> expenseSum(String category, String key) async {
    final d = await db;
    final r = await d.rawQuery(
      "SELECT SUM(amount) AS s FROM transactions "
      "WHERE type = 'expense' AND category = ? AND date LIKE ?",
      [category, '$key-%'],
    );
    if (r.isEmpty) return 0;
    return (r.first['s'] as num?)?.toDouble() ?? 0;
  }

  // ---- budgets ----

  static Future<Map<String, double>> budgets() async {
    final d = await db;
    final rows = await d.query('budgets');
    return {
      for (final r in rows)
        r['category'] as String: (r['amount'] as num).toDouble(),
    };
  }

  static Future<void> setBudget(String category, double amount) async {
    final d = await db;
    if (amount <= 0) {
      await d.delete('budgets', where: 'category = ?', whereArgs: [category]);
    } else {
      await d.insert(
        'budgets',
        {'category': category, 'amount': amount},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  // ---- utility bills ----

  static Future<List<DbRow>> bills([String? type]) async {
    final d = await db;
    return d.query(
      'bills',
      where: type == null ? null : 'type = ?',
      whereArgs: type == null ? null : [type],
      orderBy: 'month DESC, id DESC',
    );
  }

  static Future<void> saveBill(DbRow row) async {
    final d = await db;
    final data = Map<String, Object?>.from(row);
    final id = data.remove('id');
    if (id == null) {
      await d.insert('bills', data);
    } else {
      await d.update('bills', data, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<void> deleteBill(int id) async {
    final d = await db;
    await d.delete('bills', where: 'id = ?', whereArgs: [id]);
  }

  /// Unpaid bills that are overdue or due within [days] days.
  static Future<int> dueSoonCount({int days = 7}) async {
    final d = await db;
    final limit = isoDate(DateTime.now().add(Duration(days: days)));
    final r = await d.rawQuery(
      'SELECT COUNT(*) AS c FROM bills '
      'WHERE paid = 0 AND due IS NOT NULL AND due <= ?',
      [limit],
    );
    return (r.first['c'] as num?)?.toInt() ?? 0;
  }

  // ---- meters and readings ----

  static Future<List<DbRow>> meters() async {
    final d = await db;
    return d.query('meters', orderBy: 'id');
  }

  static Future<DbRow?> meter(int id) async {
    final d = await db;
    final r = await d.query('meters', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : r.first;
  }

  /// Returns the id of the saved meter.
  static Future<int> saveMeter(DbRow row) async {
    final d = await db;
    final data = Map<String, Object?>.from(row);
    final id = data.remove('id');
    if (id == null) return d.insert('meters', data);
    await d.update('meters', data, where: 'id = ?', whereArgs: [id]);
    return (id as num).toInt();
  }

  static Future<void> deleteMeter(int id) async {
    final d = await db;
    final photos = await d.query('meter_readings',
        columns: ['photo'], where: 'meter_id = ?', whereArgs: [id]);
    for (final r in photos) {
      await deletePhotoFile(r['photo'] as String?);
    }
    await d.delete('meter_readings', where: 'meter_id = ?', whereArgs: [id]);
    await d.delete('meters', where: 'id = ?', whereArgs: [id]);
  }

  /// Newest first. Pass [meterId] to get one meter only.
  static Future<List<DbRow>> readings([int? meterId]) async {
    final d = await db;
    return d.query(
      'meter_readings',
      where: meterId == null ? null : 'meter_id = ?',
      whereArgs: meterId == null ? null : [meterId],
      orderBy: 'date DESC, id DESC',
    );
  }

  static Future<void> saveReading(DbRow row) async {
    final d = await db;
    final data = Map<String, Object?>.from(row);
    final id = data.remove('id');
    if (id == null) {
      await d.insert('meter_readings', data);
    } else {
      await d.update('meter_readings', data, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<void> deleteReading(int id) async {
    final d = await db;
    final r = await d.query('meter_readings',
        columns: ['photo'], where: 'id = ?', whereArgs: [id]);
    if (r.isNotEmpty) await deletePhotoFile(r.first['photo'] as String?);
    await d.delete('meter_readings', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deletePhotoFile(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = p.isAbsolute(path) ? File(path) : photoFile(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  // ---- organizer ----

  static Future<List<DbRow>> tasks() async {
    final d = await db;
    return d.query('tasks', orderBy: 'title COLLATE NOCASE ASC');
  }

  static Future<int> saveTask(DbRow row) async {
    final d = await db;
    final data = Map<String, Object?>.from(row);
    final id = data.remove('id');
    if (id == null) return d.insert('tasks', data);
    await d.update('tasks', data, where: 'id = ?', whereArgs: [id]);
    return (id as num).toInt();
  }

  static Future<void> deleteTask(int id) async {
    final d = await db;
    await d.delete('tasks', where: 'id = ?', whereArgs: [id]);
    await d.delete('task_done', where: 'task_id = ?', whereArgs: [id]);
  }

  /// Finished occurrences as "taskId|yyyy-mm-dd".
  static Future<Set<String>> taskDoneSet() async {
    final d = await db;
    final rows = await d.query('task_done');
    return {for (final r in rows) '${r['task_id']}|${r['date']}'};
  }

  static Future<void> setTaskDone(int id, String iso, bool done) async {
    final d = await db;
    if (done) {
      await d.insert('task_done', {'task_id': id, 'date': iso},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await d.delete('task_done',
          where: 'task_id = ? AND date = ?', whereArgs: [id, iso]);
    }
  }

  // ---- notebook ----

  static Future<List<DbRow>> notes() async {
    final d = await db;
    return d.query('notes', orderBy: 'pinned DESC, updated DESC, id DESC');
  }

  static Future<void> saveNote(DbRow row) async {
    final d = await db;
    final data = Map<String, Object?>.from(row);
    final id = data.remove('id');
    if (id == null) {
      await d.insert('notes', data);
    } else {
      await d.update('notes', data, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<void> deleteNote(int id) async {
    final d = await db;
    final r = await d.query('notes', where: 'id = ?', whereArgs: [id], limit: 1);
    if (r.isNotEmpty) {
      for (final c in ['image', 'drawing', 'audio']) {
        final rel = r.first[c] as String?;
        if (rel == null || rel.isEmpty) continue;
        try {
          final f = File(p.join(docsPath, rel));
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
    await d.delete('notes', where: 'id = ?', whereArgs: [id]);
  }

  // ---- receipt vault ----

  static Future<List<DbRow>> receipts() async {
    final d = await db;
    return d.query('receipts', orderBy: 'date DESC, id DESC');
  }

  static Future<void> saveReceipt(DbRow row) async {
    final d = await db;
    final data = Map<String, Object?>.from(row);
    final id = data.remove('id');
    if (id == null) {
      await d.insert('receipts', data);
    } else {
      await d.update('receipts', data, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<void> deleteReceipt(int id) async {
    final d = await db;
    final r = await d.query('receipts',
        columns: ['photo'], where: 'id = ?', whereArgs: [id]);
    if (r.isNotEmpty) await deletePhoto(r.first['photo'] as String?);
    await d.delete('receipts', where: 'id = ?', whereArgs: [id]);
  }

  // ---- warranty vault ----

  static Future<List<DbRow>> warranties() async {
    final d = await db;
    return d.query('warranties', orderBy: 'expiry ASC, id DESC');
  }

  static Future<void> saveWarranty(DbRow row) async {
    final d = await db;
    final data = Map<String, Object?>.from(row);
    final id = data.remove('id');
    if (id == null) {
      await d.insert('warranties', data);
    } else {
      await d.update('warranties', data, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<void> deleteWarranty(int id) async {
    final d = await db;
    final r = await d.query('warranties',
        columns: ['photo'], where: 'id = ?', whereArgs: [id]);
    if (r.isNotEmpty) await deletePhoto(r.first['photo'] as String?);
    await d.delete('warranties', where: 'id = ?', whereArgs: [id]);
  }

  /// Warranties that end within [days] days (not yet expired).
  static Future<int> warrantiesEndingSoon({int days = 30}) async {
    final d = await db;
    final today = isoDate(DateTime.now());
    final limit = isoDate(DateTime.now().add(Duration(days: days)));
    final r = await d.rawQuery(
      'SELECT COUNT(*) AS c FROM warranties WHERE expiry >= ? AND expiry <= ?',
      [today, limit],
    );
    return (r.first['c'] as num?)?.toInt() ?? 0;
  }

  // ---- backup helpers ----

  static const List<String> backupTables = [
    'transactions',
    'budgets',
    'period_log',
    'bills',
    'meters',
    'meter_readings',
    'notes',
    'receipts',
    'warranties',
    'tasks',
    'task_done',
  ];

  static Future<Map<String, List<DbRow>>> dumpAll() async {
    final d = await db;
    final out = <String, List<DbRow>>{};
    for (final t in backupTables) {
      out[t] = await d.query(t);
    }
    return out;
  }

  /// Replaces everything in the database with [data] (rows keep their ids).
  static Future<void> restoreAll(Map<String, List<DbRow>> data) async {
    final d = await db;
    await d.transaction((txn) async {
      for (final t in backupTables) {
        await txn.delete(t);
      }
      for (final t in backupTables) {
        for (final row in data[t] ?? const <DbRow>[]) {
          await txn.insert(t, row);
        }
      }
    });
  }

  static Future<void> deleteAll() async {
    final d = await db;
    await d.delete('transactions');
    await d.delete('budgets');
    await d.delete('bills');
    await d.delete('meter_readings');
    await d.delete('meters');
    await d.delete('notes');
    await d.delete('receipts');
    await d.delete('warranties');
    await d.delete('tasks');
    await d.delete('task_done');
    await d.delete('period_log');
    for (final f in ['receipts', 'warranties', 'notes']) {
      try {
        final dir = Directory(p.join(docsPath, f));
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {}
    }
    try {
      final dir = Directory(p.join(
          (await getApplicationDocumentsDirectory()).path, 'meter_photos'));
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
