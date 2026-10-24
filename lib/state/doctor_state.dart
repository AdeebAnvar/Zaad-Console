import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../db/diagnostic_queries.dart';
import '../db/pos_db.dart';
import '../services/folder_resolver.dart';

enum AppSection { open, health, diagnostics, orderSearch, tables, sqlShell, logs, compare }

class DoctorState extends ChangeNotifier {
  PosDb? _primaryDb;
  PosDb? _compareDbA;
  PosDb? _compareDbB;
  bool _compareAUsesPrimary = false;

  String? _openError;
  String? _compareError;
  String? _resolvedFolderRoot;
  ZaadFolderPaths? _folderPaths;

  HealthSummary? _health;
  List<DiagnosticCheck> _checks = [];
  bool _loadingHealth = false;
  bool _loadingDiagnostics = false;

  CompareResult? _compareResult;
  bool _loadingCompare = false;

  AppSection _section = AppSection.open;

  PosDb? get primaryDb => _primaryDb;
  PosDb? get compareDb => _compareDbB;
  PosDb? get compareDbA => _compareAUsesPrimary ? _primaryDb : _compareDbA;
  PosDb? get compareDbB => _compareDbB;
  String? get compareDbAPath => compareDbA?.filePath;
  String? get compareDbBPath => _compareDbB?.filePath;
  bool get canCompare => compareDbA != null && _compareDbB != null;
  String? get openError => _openError;
  String? get compareError => _compareError;
  String? get resolvedFolderRoot => _resolvedFolderRoot;
  ZaadFolderPaths? get folderPaths => _folderPaths;
  HealthSummary? get health => _health;
  List<DiagnosticCheck> get checks => _checks;
  bool get loadingHealth => _loadingHealth;
  bool get loadingDiagnostics => _loadingDiagnostics;
  CompareResult? get compareResult => _compareResult;
  bool get loadingCompare => _loadingCompare;
  AppSection get section => _section;
  bool get hasDatabase => _primaryDb != null;

  void setSection(AppSection section) {
    _section = section;
    notifyListeners();
    if (section == AppSection.health && _health == null && _primaryDb != null) {
      refreshHealth();
    }
    if (section == AppSection.diagnostics && _checks.isEmpty && _primaryDb != null) {
      refreshDiagnostics();
    }
    if (section == AppSection.compare) {
      _ensureCompareSideAFromPrimary();
    }
  }

  void _ensureCompareSideAFromPrimary() {
    if (_primaryDb != null && _compareDbA == null && !_compareAUsesPrimary) {
      _compareAUsesPrimary = true;
      notifyListeners();
      if (_compareDbB != null) {
        runCompare();
      }
    }
  }

  Future<void> openPath(String path) async {
    _openError = null;
    _closePrimary();

    final resolved = FolderResolver.resolve(path);
    if (resolved == null) {
      _openError = 'Could not find pos.sqlite at:\n$path\n\n'
          'Pick a pos.sqlite file or a ZaadPOS folder containing local/pos.sqlite.';
      notifyListeners();
      return;
    }

    final result = PosDb.open(
      dbPath: resolved.dbPath,
      zaadFolderPath: resolved.root,
    );

    if (!result.ok) {
      _openError = result.error;
      notifyListeners();
      return;
    }

    _primaryDb = result.db;
    _folderPaths = resolved;
    _resolvedFolderRoot = resolved.root;
    _health = null;
    _checks = [];
    _section = AppSection.health;
    notifyListeners();
    await refreshHealth();
    await refreshDiagnostics();
  }

  Future<void> openCompareSideA(String path) => _openCompareSide(isA: true, path: path);

  Future<void> openCompareSideB(String path) => _openCompareSide(isA: false, path: path);

  /// @deprecated Use [openCompareSideB]
  Future<void> openComparePath(String path) => openCompareSideB(path);

  Future<void> _openCompareSide({required bool isA, required String path}) async {
    _compareError = null;

    final resolved = FolderResolver.resolve(path);
    if (resolved == null) {
      _compareError = 'Could not find pos.sqlite at:\n$path';
      notifyListeners();
      return;
    }

    final dbPath = p.normalize(resolved.dbPath);

    if (isA && _compareDbB?.filePath == dbPath) {
      _compareError = 'Database A and B must be different files.';
      notifyListeners();
      return;
    }
    if (!isA && compareDbA?.filePath == dbPath) {
      _compareError = 'Database A and B must be different files.';
      notifyListeners();
      return;
    }

    final result = PosDb.open(dbPath: dbPath, zaadFolderPath: resolved.root);
    if (!result.ok) {
      _compareError = result.error;
      notifyListeners();
      return;
    }

    if (isA) {
      if (_primaryDb?.filePath == dbPath) {
        _compareDbA?.close();
        _compareDbA = null;
        _compareAUsesPrimary = true;
        result.db!.close();
      } else {
        _compareAUsesPrimary = false;
        _compareDbA?.close();
        _compareDbA = result.db;
      }
    } else {
      _compareDbB?.close();
      _compareDbB = result.db;
    }

    _compareResult = null;
    notifyListeners();

    if (canCompare) {
      await runCompare();
    }
  }

  void clearCompareSideA() {
    if (_compareAUsesPrimary) {
      _compareAUsesPrimary = false;
    } else {
      _compareDbA?.close();
      _compareDbA = null;
    }
    _compareResult = null;
    notifyListeners();
  }

  void clearCompareSideB() {
    _compareDbB?.close();
    _compareDbB = null;
    _compareResult = null;
    notifyListeners();
  }

  Future<void> swapCompareSides() async {
    if (_compareDbA == null || _compareDbB == null || _compareAUsesPrimary) return;
    final a = _compareDbA!;
    _compareDbA = _compareDbB;
    _compareDbB = a;
    notifyListeners();
    await runCompare();
  }

  Future<void> refreshHealth() async {
    final db = _primaryDb;
    if (db == null) return;
    _loadingHealth = true;
    notifyListeners();
    try {
      _health = await db.loadHealthSummary();
    } finally {
      _loadingHealth = false;
      notifyListeners();
    }
  }

  Future<void> refreshDiagnostics() async {
    final db = _primaryDb;
    if (db == null) return;
    _loadingDiagnostics = true;
    notifyListeners();
    try {
      _checks = await db.loadDiagnosticChecks();
    } finally {
      _loadingDiagnostics = false;
      notifyListeners();
    }
  }

  Future<void> runCompare() async {
    final a = compareDbA;
    final b = _compareDbB;
    if (a == null || b == null) {
      _compareResult = null;
      notifyListeners();
      return;
    }

    if (a.filePath == b.filePath) {
      _compareError = 'Select two different database files.';
      _compareResult = null;
      notifyListeners();
      return;
    }

    _loadingCompare = true;
    _compareError = null;
    notifyListeners();
    try {
      _compareResult = await a.compareWith(b);
    } catch (e) {
      _compareError = e.toString();
      _compareResult = null;
    } finally {
      _loadingCompare = false;
      notifyListeners();
    }
  }

  void closeAll() {
    _closePrimary();
    _closeCompare();
    _section = AppSection.open;
    notifyListeners();
  }

  void _closePrimary() {
    _primaryDb?.close();
    _primaryDb = null;
    _folderPaths = null;
    _resolvedFolderRoot = null;
    _health = null;
    _checks = [];
    if (_compareAUsesPrimary) {
      _compareAUsesPrimary = false;
      _compareResult = null;
    }
  }

  void _closeCompare() {
    _compareDbA?.close();
    _compareDbA = null;
    _compareDbB?.close();
    _compareDbB = null;
    _compareAUsesPrimary = false;
    _compareResult = null;
    _compareError = null;
  }

  @override
  void dispose() {
    closeAll();
    super.dispose();
  }
}
