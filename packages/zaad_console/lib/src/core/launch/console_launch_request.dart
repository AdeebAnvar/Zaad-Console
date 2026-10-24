import 'package:path/path.dart' as p;

/// What a host (the POS) asked the console to open, parsed from command-line
/// arguments or a `zaadconsole://open?...` URL.
///
/// Parsing never touches the filesystem; see `ConsoleLaunchValidator` for the
/// existence/readability checks. There is deliberately no way to request edit
/// mode here: it is reachable only through the in-console unlock flow.
class ConsoleLaunchRequest {
  const ConsoleLaunchRequest({
    this.dbPath,
    this.deviceId,
    this.logsDir,
    this.backupsDir,
    this.tenantId,
    this.errors = const [],
    this.warnings = const [],
  });

  static const urlScheme = 'zaadconsole';
  static const urlHost = 'open';
  static const readOnlyMode = 'readonly';

  static const _db = 'db';
  static const _deviceId = 'device-id';
  static const _logs = 'logs';
  static const _backups = 'backups';
  static const _tenant = 'tenant';
  static const _mode = 'mode';
  static const _knownFlags = {_db, _deviceId, _logs, _backups, _tenant, _mode};

  /// Device and tenant ids end up in signed unlock payloads (`a|b|c`), so they
  /// are limited to a delimiter-free charset.
  static final _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:\-]{0,127}$');

  final String? dbPath;
  final String? deviceId;
  final String? logsDir;
  final String? backupsDir;
  final String? tenantId;

  /// Problems that stop the database from being opened automatically.
  final List<String> errors;

  /// Problems that were worked around (e.g. an unknown flag was ignored).
  final List<String> warnings;

  /// No launch arguments were given: show the picker without complaint.
  bool get isEmpty =>
      dbPath == null &&
      deviceId == null &&
      logsDir == null &&
      backupsDir == null &&
      tenantId == null &&
      errors.isEmpty;

  bool get canOpen => dbPath != null && errors.isEmpty;

  /// Parses `--db`, `--device-id`, `--logs`, `--backups`, `--tenant` and
  /// `--mode readonly`. Both `--flag value` and `--flag=value` are accepted. A `zaadconsole://` URL argument is parsed with [parseUri].
  factory ConsoleLaunchRequest.parse(List<String> args) {
    final url = args.where(_looksLikeUrl).firstOrNull;
    if (url != null) {
      final fromUrl = ConsoleLaunchRequest.parseUri(Uri.tryParse(url) ?? Uri());
      final ignored = args.length - 1;
      return ignored == 0
          ? fromUrl
          : fromUrl.withProblems(warnings: ['Ignored $ignored argument(s) given alongside the URL.']);
    }

    final values = <String, String>{};
    final errors = <String>[];
    final warnings = <String>[];

    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      if (!arg.startsWith('--')) {
        // Cocoa adds `-NSDocumentRevisionsDebugMode YES` when run from Xcode.
        if (arg.startsWith('-')) {
          if (i + 1 < args.length && !args[i + 1].startsWith('-')) i++;
          continue;
        }
        warnings.add('Ignored unexpected argument "$arg".');
        continue;
      }

      final eq = arg.indexOf('=');
      final name = (eq == -1 ? arg.substring(2) : arg.substring(2, eq)).toLowerCase();
      String? value;
      if (eq != -1) {
        value = arg.substring(eq + 1);
      } else if (i + 1 < args.length && !args[i + 1].startsWith('--')) {
        value = args[++i];
      }

      if (!_knownFlags.contains(name)) {
        warnings.add('Ignored unknown argument --$name.');
        continue;
      }
      if (value == null || value.trim().isEmpty) {
        errors.add('--$name needs a value.');
        continue;
      }
      if (values.containsKey(name)) {
        errors.add('--$name was given more than once.');
        continue;
      }
      values[name] = value.trim();
    }

    final mode = values.remove(_mode);
    if (mode != null && mode.toLowerCase() != readOnlyMode) {
      errors.add(
        mode.toLowerCase() == 'edit'
            ? 'Edit mode can\'t be requested at launch. Unlock it inside the console.'
            : 'Unknown --mode "$mode". Only "$readOnlyMode" is supported.',
      );
    }

    String? path(String flag) {
      final value = values[flag];
      if (value == null) return null;
      if (!p.isAbsolute(value)) {
        errors.add('--$flag must be an absolute path: $value');
        return null;
      }
      return p.normalize(value);
    }

    String? id(String flag) {
      final value = values[flag];
      if (value == null) return null;
      if (!_idPattern.hasMatch(value)) {
        errors.add('--$flag "$value" may only contain letters, digits, ".", "_", ":" and "-" '
            '(max 128 characters).');
        return null;
      }
      return value;
    }

    final request = ConsoleLaunchRequest(
      dbPath: path(_db),
      deviceId: id(_deviceId),
      logsDir: path(_logs),
      backupsDir: path(_backups),
      tenantId: id(_tenant),
    );

    final hasAnyFlag = values.isNotEmpty || mode != null;
    if (hasAnyFlag && !values.containsKey(_db)) {
      errors.add('--db is required when launch arguments are given.');
    }

    return request.withProblems(errors: errors, warnings: warnings);
  }

  /// Parses `zaadconsole://open?db=...&device-id=...&logs=...&backups=...
  /// &tenant=...&mode=readonly` (the macOS URL scheme).
  factory ConsoleLaunchRequest.parseUri(Uri uri) {
    if (uri.scheme.toLowerCase() != urlScheme || uri.host.toLowerCase() != urlHost) {
      return ConsoleLaunchRequest(
        errors: ['Not a Zaad Console link (expected $urlScheme://$urlHost?db=...): $uri'],
      );
    }
    return ConsoleLaunchRequest.parse([
      for (final MapEntry(:key, value: values) in uri.queryParametersAll.entries)
        for (final value in values) '--$key=$value',
    ]);
  }

  /// Arguments for starting the console process with this request.
  List<String> toArguments() => [
        if (dbPath != null) ...['--$_db', dbPath!],
        if (deviceId != null) ...['--$_deviceId', deviceId!],
        if (logsDir != null) ...['--$_logs', logsDir!],
        if (backupsDir != null) ...['--$_backups', backupsDir!],
        if (tenantId != null) ...['--$_tenant', tenantId!],
        '--$_mode',
        readOnlyMode,
      ];

  /// The same request as a `zaadconsole://open?...` link.
  Uri toUri() => Uri(
        scheme: urlScheme,
        host: urlHost,
        queryParameters: {
          _db: ?dbPath,
          _deviceId: ?deviceId,
          _logs: ?logsDir,
          _backups: ?backupsDir,
          _tenant: ?tenantId,
          _mode: readOnlyMode,
        },
      );

  ConsoleLaunchRequest withProblems({
    List<String> errors = const [],
    List<String> warnings = const [],
    bool dropLogsDir = false,
    bool dropBackupsDir = false,
  }) =>
      ConsoleLaunchRequest(
        dbPath: dbPath,
        deviceId: deviceId,
        logsDir: dropLogsDir ? null : logsDir,
        backupsDir: dropBackupsDir ? null : backupsDir,
        tenantId: tenantId,
        errors: [...this.errors, ...errors],
        warnings: [...this.warnings, ...warnings],
      );

  static bool _looksLikeUrl(String arg) => arg.toLowerCase().startsWith('$urlScheme:');
}
