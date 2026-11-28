import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SchoolAttendanceApp());
}

class SupabaseConfig {
  static const String proxyHost =
      'gbhss-supabase-proxy.attaurehmankalmati.workers.dev';
  static const String restBaseUrl = 'https://$proxyHost';
  static const String publishableKey =
      'sb_publishable_2K66xrAwkKTUj8CTOTYpA_k0-RIsSf';

  static const List<String> cloudflareIps = [
    '104.21.112.1',
    '172.67.214.1',
    '104.21.48.1',
    '172.67.182.1',
  ];

  static Map<String, String> get headers => {
        'apikey': publishableKey,
        'Authorization': 'Bearer $publishableKey',
        'Content-Type': 'application/json',
        'Prefer': 'resolution=merge-duplicates,return=representation',
      };
}


class SupabaseCloudService {
  static Future<http.Response> _sendRequest({
    required String method,
    required String pathAndQuery,
    String? body,
  }) async {
    final normalizedPath =
        pathAndQuery.startsWith('/') ? pathAndQuery : '/$pathAndQuery';
    final normalUri = Uri.parse('${SupabaseConfig.restBaseUrl}$normalizedPath');

    try {
      if (method == 'GET') {
        return await http.get(normalUri, headers: SupabaseConfig.headers);
      } else if (method == 'POST') {
        return await http.post(
          normalUri,
          headers: SupabaseConfig.headers,
          body: body,
        );
      } else if (method == 'DELETE') {
        return await http.delete(normalUri, headers: SupabaseConfig.headers);
      }
    } on SocketException {
      // DNS fail hone par Cloudflare IP + Host header se try karein
    }

    SocketException? lastSocketError;
    for (final ip in SupabaseConfig.cloudflareIps) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final ipUri = Uri.parse('https://$ip$normalizedPath');
        final request = await client.openUrl(method, ipUri);

        request.headers.set(HttpHeaders.hostHeader, SupabaseConfig.proxyHost);
        SupabaseConfig.headers.forEach((key, value) {
          request.headers.set(key, value);
        });

        if (body != null && method != 'GET') {
          request.write(body);
        }

        final response = await request.close();
        final respBody = await response.transform(utf8.decoder).join();
        final respHeaders = <String, String>{};
        response.headers.forEach((name, values) {
          respHeaders[name] = values.join(',');
        });

        return http.Response(
          respBody,
          response.statusCode,
          headers: respHeaders,
        );
      } on SocketException catch (e) {
        lastSocketError = e;
      } finally {
        client.close(force: true);
      }
    }

    throw lastSocketError ??
        SocketException(
          "Failed host lookup: '${SupabaseConfig.proxyHost}' via Cloudflare IPs",
        );
  }

  static Future<List>> fetchRows(
    String table, {
    String? querySuffix,
  }) async {
    final suffix = querySuffix == null ? '' : '?$querySuffix';
    final res = await _sendRequest(
      method: 'GET',
      pathAndQuery: '/$table$suffix',
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = jsonDecode(res.body);
      if (decoded is List) {
        final List> result = [];
        for (final item in decoded) {
          if (item is Map) {
            result.add(Map<String, dynamic>.from(item));
          }
        }
        return result;
      }
      return [];
    }
    throw Exception('Supabase GET ($table) failed [${res.statusCode}]: ${res.body}');
  }

  static Future<void> upsertRow(
    String table,
    Map<String, dynamic> data,
  ) async {
    final res = await _sendRequest(
      method: 'POST',
      pathAndQuery: '/$table',
      body: jsonEncode(data),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Supabase UPSERT ($table) failed [${res.statusCode}]: ${res.body}',
      );
    }
  }

  static Future<void> deleteByEq(
    String table,
    String column,
    String value,
  ) async {
    final encodedVal = Uri.encodeComponent(value);
    final res = await _sendRequest(
      method: 'DELETE',
      pathAndQuery: '/$table?$column=eq.$encodedVal',
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Supabase DELETE ($table) failed [${res.statusCode}]: ${res.body}',
      );
    }
  }

  static Future<void> deleteAllRows(String table) async {
    final res = await _sendRequest(
      method: 'DELETE',
      pathAndQuery: '/$table?id=not.is.null',
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Supabase CLEAR ($table) failed [${res.statusCode}]: ${res.body}',
      );
    }
  }
}

class SchoolAttendanceApp extends StatelessWidget {
  const SchoolAttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GBHSS Ahmed Khan Baloch - Live Attendance',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B532C)),
        useMaterial3: true,
      ),
      home: const PrincipalAuthGate(),
    );
  }
}

String _formatDateOnly(DateTime dt) {
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final y = dt.year.toString();
  return '$d/$m/$y';
}

String _formatDateTime(DateTime dt) {
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final y = dt.year.toString();
  final h12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
  final h = h12.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  return '$d/$m/$y • $h:$min$period';
}

String _monthName(int month) {
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return names[(month - 1).clamp(0, 11)];
}

Widget buildSchoolLogo({double size = 72}) {
  return ClipOval(
    child: Image.asset(
      'assets/images/school_logo_logo.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => CircleAvatar(
        radius: size / 2,
        backgroundColor: const Color(0xFF0B532C),
        child: Icon(
          Icons.school,
          color: Colors.amber.shade400,
          size: size * 0.52,
        ),
      ),
    ),
  );
}

enum AttendanceStatus { present, absent, leave }

class SchoolClassInfo {
  final String id;
  final String className;
  final String teacherName;

  SchoolClassInfo({
    required this.id,
    required this.className,
    required this.teacherName,
  });

  Map<String, dynamic> toDbJson() => {
        'id': id,
        'class_name': className,
        'teacher_name': teacherName,
      };

  factory SchoolClassInfo.fromDbJson(Map<String, dynamic> json) =>
      SchoolClassInfo(
        id: json['id']?.toString() ?? '',
        className: json['class_name']?.toString() ?? '',
        teacherName: json['teacher_name']?.toString() ?? '',
      );
}

class StudentRecord {
  final String id;
  final String name;
  final String fatherName;
  final String rollNo;
  final String className;
  final String parentContact;

  StudentRecord({
    required this.id,
    required this.name,
    required this.fatherName,
    required this.rollNo,
    required this.className,
    required this.parentContact,
  });

  Map<String, dynamic> toDbJson() => {
        'id': id,
        'name': name,
        'father_name': fatherName,
        'roll_no': rollNo,
        'class_name': className,
        'parent_contact': parentContact,
      };

  factory StudentRecord.fromDbJson(Map<String, dynamic> json) => StudentRecord(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        fatherName: json['father_name']?.toString() ?? '',
        rollNo: json['roll_no']?.toString() ?? '',
        className: json['class_name']?.toString() ?? '',
        parentContact: json['parent_contact']?.toString() ?? '',
      );
}

class AttendanceLogEntry {
  final String id;
  final String studentId;
  final String studentName;
  final String fatherName;
  final String rollNo;
  final String className;
  final AttendanceStatus status;
  final String dateKey;
  final DateTime recordedAt;

  AttendanceLogEntry({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.fatherName,
    required this.rollNo,
    required this.className,
    required this.status,
    required this.dateKey,
    required this.recordedAt,
  });

  Map<String, dynamic> toDbJson() => {
        'id': id,
        'student_id': studentId,
        'student_name': studentName,
        'father_name': fatherName,
        'roll_no': rollNo,
        'class_name': className,
        'status': status.name,
        'date_key': dateKey,
        'recorded_at': recordedAt.toIso8601String(),
      };

  factory AttendanceLogEntry.fromDbJson(Map<String, dynamic> json) {
    final statusStr = json['status']?.toString() ?? 'present';
    final parsedStatus = switch (statusStr) {
      'absent' => AttendanceStatus.absent,
      'leave' => AttendanceStatus.leave,
      _ => AttendanceStatus.present,
    };
    return AttendanceLogEntry(
      id: json['id']?.toString() ?? '',
      studentId: json['student_id']?.toString() ?? '',
      studentName: json['student_name']?.toString() ?? '',
      fatherName: json['father_name']?.toString() ?? '',
      rollNo: json['roll_no']?.toString() ?? '',
      className: json['class_name']?.toString() ?? '',
      status: parsedStatus,
      dateKey: json['date_key']?.toString() ?? '',
      recordedAt:
          DateTime.tryParse(json['recorded_at']?.toString() ?? '') ??
              DateTime.now(),
    );
  }
}
class PrincipalAuthGate extends StatefulWidget {
  const PrincipalAuthGate({super.key});

  @override
  State<PrincipalAuthGate> createState() => _PrincipalAuthGateState();
}

class _PrincipalAuthGateState extends State<PrincipalAuthGate> {
  static const String _principalRowId = 'main_principal';

  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isUnlocked = false;
  bool _obscurePassword = true;

  String? _savedPrincipalName;
  String? _savedUsername;
  String? _savedPassword;
  String? _errorMessage;

  final _nameController = TextEditingController();
  final _userController = TextEditingController();
  final _passController = TextEditingController();
  final _confirmPassController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadPrincipalFromCloud();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _userController.dispose();
    _passController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  Future<void> _loadPrincipalFromCloud() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final rows = await SupabaseCloudService.fetchRows(
        'principal_config',
        querySuffix: 'id=eq.$_principalRowId',
      );
      if (!mounted) return;
      if (rows.isNotEmpty) {
        final row = rows.first;
        setState(() {
          _savedPrincipalName = row['principal_name']?.toString();
          _savedUsername = row['username']?.toString();
          _savedPassword = row['password']?.toString();
          _isLoading = false;
        });
      } else {
        setState(() {
          _savedPrincipalName = null;
          _savedUsername = null;
          _savedPassword = null;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Cloud connection error. Check internet & Supabase tables: $e';
        _isLoading = false;
      });
    }
  }

  bool get _hasConfiguredPrincipal =>
      _savedUsername != null &&
      _savedUsername!.isNotEmpty &&
      _savedPassword != null &&
      _savedPassword!.isNotEmpty;

  Future<void> _registerPrincipal() async {
    final pName = _nameController.text.trim();
    final user = _userController.text.trim();
    final pass = _passController.text.trim();
    final confirm = _confirmPassController.text.trim();

    if (pName.isEmpty || user.isEmpty || pass.isEmpty) {
      setState(() => _errorMessage = 'Please fill all Principal details.');
      return;
    }
    if (pass.length < 4) {
      setState(
        () => _errorMessage = 'Password/PIN must be at least 4 characters.',
      );
      return;
    }
    if (pass != confirm) {
      setState(() => _errorMessage = 'Passwords do not match.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await SupabaseCloudService.upsertRow('principal_config', {
        'id': _principalRowId,
        'principal_name': pName,
        'username': user,
        'password': pass,
      });

      if (!mounted) return;
      setState(() {
        _savedPrincipalName = pName;
        _savedUsername = user;
        _savedPassword = pass;
        _isSubmitting = false;
        _isUnlocked = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Failed to save Principal account on cloud: $e';
        _isSubmitting = false;
      });
    }
  }

  void _verifyPrincipalLogin() {
    final user = _userController.text.trim();
    final pass = _passController.text.trim();

    if (user == _savedUsername && pass == _savedPassword) {
      setState(() {
        _errorMessage = null;
        _isUnlocked = true;
      });
    } else {
      setState(() {
        _errorMessage =
            'Access Denied: Only the Principal can log in and unlock the system.';
      });
    }
  }

  void _lockSession() {
    _userController.clear();
    _passController.clear();
    setState(() {
      _isUnlocked = false;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_isUnlocked) {
      return AttendanceHomeScreen(
        principalId: _principalRowId,
        principalName: _savedPrincipalName ?? 'Principal',
        principalUsername: _savedUsername ?? '',
        onLockSession: _lockSession,
        onCredentialsUpdated: (newName, newUser, newPass) {
          setState(() {
            _savedPrincipalName = newName;
            _savedUsername = newUser;
            _savedPassword = newPass;
          });
        },
      );
    }

    final isSetupMode = !_hasConfiguredPrincipal;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F4),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Card(
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFF0B532C), width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: Color(0xFFD4AF37),
                        shape: BoxShape.circle,
                      ),
                      child: buildSchoolLogo(size: 86),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'GBHSS Ahmed Khan Baloch',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B532C),
                      ),
                    ),
                    const Text(
                      'District Thatta • Sindh (Live Cloud)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.amber.shade400),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.cloud_done,
                            color: Color(0xFF0B532C),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isSetupMode
                                  ? 'Principal Initial Setup: Create Principal login credentials on Supabase. Teachers cannot log in directly.'
                                  : 'Principal Login Only: Only the Principal can log in to authorize teachers.',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (isSetupMode) ...[
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: 'Principal Full Name',
                          prefixIcon: const Icon(Icons.person),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => _nameController.clear(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _userController,
                      decoration: InputDecoration(
                        labelText: 'Principal Username / ID',
                        prefixIcon: const Icon(Icons.badge),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => _userController.clear(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passController,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Principal Password / PIN',
                        prefixIcon: const Icon(Icons.lock),
                        border: const OutlineInputBorder(),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () => _passController.clear(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (isSetupMode) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _confirmPassController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Confirm Password / PIN',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => _confirmPassController.clear(),
                          ),
                        ),
                      ),
                    ],
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0B532C),
                        ),
                        onPressed: _isSubmitting
                            ? null
                            : (isSetupMode
                                ? _registerPrincipal
                                : _verifyPrincipalLogin),
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.login),
                        label: Text(
                          _isSubmitting
                              ? 'Connecting to Cloud...'
                              : (isSetupMode
                                  ? 'Save Principal Account & Unlock'
                                  : 'Principal Login & Unlock for Teachers'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _loadPrincipalFromCloud,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Retry Cloud Connection'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
class AttendanceHomeScreen extends StatefulWidget {
  final String principalId;
  final String principalName;
  final String principalUsername;
  final VoidCallback onLockSession;
  final void Function(String name, String username, String password)
      onCredentialsUpdated;

  const AttendanceHomeScreen({
    super.key,
    required this.principalId,
    required this.principalName,
    required this.principalUsername,
    required this.onLockSession,
    required this.onCredentialsUpdated,
  });

  @override
  State<AttendanceHomeScreen> createState() => _AttendanceHomeScreenState();
}

class _AttendanceHomeScreenState extends State<AttendanceHomeScreen> {
  int _selectedIndex = 0;
  bool _isLoading = true;
  String? _syncError;

  final List<SchoolClassInfo> _classes = [];
  String? _selectedClass;
  DateTime _selectedDate = DateTime.now();

  int _selectedReportMonth = DateTime.now().month;
  int _selectedReportYear = DateTime.now().year;

  final List<StudentRecord> _students = [];
  final List<AttendanceLogEntry> _records = [];

  @override
  void initState() {
    super.initState();
    _loadAllFromCloud();
  }

  String _toDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  void _showErrorSnack(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.red.shade700,
        content: Text('Cloud Sync Error: $error'),
      ),
    );
  }

  Future<void> _loadAllFromCloud() async {
    setState(() {
      _isLoading = true;
      _syncError = null;
    });

    try {
      final classRows = await SupabaseCloudService.fetchRows(
        'school_classes',
        querySuffix: 'order=class_name.asc',
      );
      final studentRows = await SupabaseCloudService.fetchRows(
        'students',
        querySuffix: 'order=name.asc',
      );
      final recordRows = await SupabaseCloudService.fetchRows(
        'attendance_records',
        querySuffix: 'order=recorded_at.desc',
      );

      if (!mounted) return;
      setState(() {
        _classes
          ..clear()
          ..addAll(classRows.map(SchoolClassInfo.fromDbJson));

        _students
          ..clear()
          ..addAll(studentRows.map(StudentRecord.fromDbJson));

        _records
          ..clear()
          ..addAll(recordRows.map(AttendanceLogEntry.fromDbJson));

        final names = _classes.map((c) => c.className).toList();
        if (names.isEmpty) {
          _selectedClass = null;
        } else if (!names.contains(_selectedClass)) {
          _selectedClass = names.first;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _syncError = e.toString();
        _isLoading = false;
      });
    }
  }

  SchoolClassInfo? _getClassInfo(String? className) {
    if (className == null) return null;
    for (final c in _classes) {
      if (c.className == className) return c;
    }
    return null;
  }

  AttendanceLogEntry? _findRecord(String studentId, String dateKey) {
    for (final r in _records) {
      if (r.studentId == studentId && r.dateKey == dateKey) {
        return r;
      }
    }
    return null;
  }

  Future<void> _markStudentAttendance(
    StudentRecord student,
    AttendanceStatus status,
  ) async {
    final now = DateTime.now();
    final dateKey = _toDateKey(_selectedDate);
    final existing = _findRecord(student.id, dateKey);
    final entryId = existing?.id ?? now.microsecondsSinceEpoch.toString();

    final entry = AttendanceLogEntry(
      id: entryId,
      studentId: student.id,
      studentName: student.name,
      fatherName: student.fatherName,
      rollNo: student.rollNo,
      className: student.className,
      status: status,
      dateKey: dateKey,
      recordedAt: now,
    );

    try {
      await SupabaseCloudService.upsertRow(
        'attendance_records',
        entry.toDbJson(),
      );
      if (!mounted) return;
      setState(() {
        _records.removeWhere(
          (r) => r.studentId == student.id && r.dateKey == dateKey,
        );
        _records.insert(0, entry);
      });
    } catch (e) {
      _showErrorSnack(e);
    }
  }

  Future<void> _clearSingleStudentAttendance(StudentRecord student) async {
    final dateKey = _toDateKey(_selectedDate);
    final existing = _findRecord(student.id, dateKey);
    try {
      if (existing != null && existing.id.isNotEmpty) {
        await SupabaseCloudService.deleteByEq(
          'attendance_records',
          'id',
          existing.id,
        );
      }
      if (!mounted) return;
      setState(() {
        _records.removeWhere(
          (r) => r.studentId == student.id && r.dateKey == dateKey,
        );
      });
    } catch (e) {
      _showErrorSnack(e);
    }
  }

  Future<void> _clearEntireClassSheet() async {
    if (_selectedClass == null) return;
    final dateKey = _toDateKey(_selectedDate);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear Sheet Attendance?'),
        content: Text(
          'Erase all attendance marks for $_selectedClass on ${_formatDateOnly(_selectedDate)} from cloud?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Erase'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final toDelete = _records
          .where((r) => r.className == _selectedClass && r.dateKey == dateKey)
          .toList();
      try {
        for (final rec in toDelete) {
          await SupabaseCloudService.deleteByEq(
            'attendance_records',
            'id',
            rec.id,
          );
        }
        if (!mounted) return;
        setState(() {
          _records.removeWhere(
            (r) => r.className == _selectedClass && r.dateKey == dateKey,
          );
        });
      } catch (e) {
        _showErrorSnack(e);
      }
    }
  }

  void _showAddOrEditClassDialog({SchoolClassInfo? existingClass}) {
    final isEditing = existingClass != null;
    final classController =
        TextEditingController(text: existingClass?.className ?? '');
    final teacherController =
        TextEditingController(text: existingClass?.teacherName ?? '');

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          isEditing
              ? 'Edit Class & Class Teacher'
              : 'Add Class & Class Teacher',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: classController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Class Name (e.g. Class 9-A)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => classController.clear(),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: teacherController,
                decoration: InputDecoration(
                  labelText: 'Class Teacher Name (Manual Entry)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => teacherController.clear(),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final newClassName = classController.text.trim();
              final newTeacherName = teacherController.text.trim();
              if (newClassName.isEmpty) return;

              final finalTeacher = newTeacherName.isEmpty
                  ? 'Not Assigned'
                  : newTeacherName;

              try {
                if (isEditing) {
                  final oldClassName = existingClass.className;
                  final updatedClass = SchoolClassInfo(
                    id: existingClass.id,
                    className: newClassName,
                    teacherName: finalTeacher,
                  );
                  await SupabaseCloudService.upsertRow(
                    'school_classes',
                    updatedClass.toDbJson(),
                  );

                  if (oldClassName != newClassName) {
                    for (final s in _students) {
                      if (s.className == oldClassName) {
                        await SupabaseCloudService.upsertRow('students', {
                          ...s.toDbJson(),
                          'class_name': newClassName,
                        });
                      }
                    }
                    for (final r in _records) {
                      if (r.className == oldClassName) {
                        await SupabaseCloudService.upsertRow(
                          'attendance_records',
                          {
                            ...r.toDbJson(),
                            'class_name': newClassName,
                          },
                        );
                      }
                    }
                  }

                  if (!mounted) return;
                  setState(() {
                    final idx = _classes
                        .indexWhere((c) => c.id == existingClass.id);
                    if (idx != -1) _classes[idx] = updatedClass;
                    if (_selectedClass == oldClassName) {
                      _selectedClass = newClassName;
                    }
                    for (int i = 0; i < _students.length; i++) {
                      if (_students[i].className == oldClassName) {
                        _students[i] = StudentRecord(
                          id: _students[i].id,
                          name: _students[i].name,
                          fatherName: _students[i].fatherName,
                          rollNo: _students[i].rollNo,
                          className: newClassName,
                          parentContact: _students[i].parentContact,
                        );
                      }
                    }
                    for (int i = 0; i < _records.length; i++) {
                      if (_records[i].className == oldClassName) {
                        _records[i] = AttendanceLogEntry(
                          id: _records[i].id,
                          studentId: _records[i].studentId,
                          studentName: _records[i].studentName,
                          fatherName: _records[i].fatherName,
                          rollNo: _records[i].rollNo,
                          className: newClassName,
                          status: _records[i].status,
                          dateKey: _records[i].dateKey,
                          recordedAt: _records[i].recordedAt,
                        );
                      }
                    }
                  });
                } else {
                  final newClass = SchoolClassInfo(
                    id: DateTime.now().microsecondsSinceEpoch.toString(),
                    className: newClassName,
                    teacherName: finalTeacher,
                  );
                  await SupabaseCloudService.upsertRow(
                    'school_classes',
                    newClass.toDbJson(),
                  );
                  if (!mounted) return;
                  setState(() {
                    _classes.add(newClass);
                    _selectedClass = newClassName;
                  });
                }

                if (dialogContext.mounted) Navigator.pop(dialogContext);
              } catch (e) {
                _showErrorSnack(e);
              }
            },
            child: Text(isEditing ? 'Update' : 'Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteClass(SchoolClassInfo clsInfo) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Class?'),
        content: Text(
          'Delete "${clsInfo.className}" and its students from cloud database?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await SupabaseCloudService.deleteByEq(
          'attendance_records',
          'class_name',
          clsInfo.className,
        );
        await SupabaseCloudService.deleteByEq(
          'students',
          'class_name',
          clsInfo.className,
        );
        await SupabaseCloudService.deleteByEq(
          'school_classes',
          'id',
          clsInfo.id,
        );

        if (!mounted) return;
        setState(() {
          _classes.removeWhere((c) => c.id == clsInfo.id);
          _students.removeWhere((s) => s.className == clsInfo.className);
          _records.removeWhere((r) => r.className == clsInfo.className);
          if (_selectedClass == clsInfo.className) {
            _selectedClass =
                _classes.isNotEmpty ? _classes.first.className : null;
          }
        });
      } catch (e) {
        _showErrorSnack(e);
      }
    }
  }

  void _showAddOrEditStudentDialog({StudentRecord? existingStudent}) {
    if (_classes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add a Class & Class Teacher first.'),
        ),
      );
      return;
    }

    final isEditing = existingStudent != null;
    final nameController =
        TextEditingController(text: existingStudent?.name ?? '');
    final fatherController =
        TextEditingController(text: existingStudent?.fatherName ?? '');
    final rollController = TextEditingController(
      text: (existingStudent != null && existingStudent.rollNo != '-')
          ? existingStudent.rollNo
          : '',
    );
    final contactController =
        TextEditingController(text: existingStudent?.parentContact ?? '');

    final classNames = _classes.map((c) => c.className).toList();
    String targetClass =
        existingStudent?.className ?? (_selectedClass ?? classNames.first);
    if (!classNames.contains(targetClass)) {
      targetClass = classNames.first;
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text(isEditing ? 'Edit Student Details' : 'Add Student'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Student Name',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => nameController.clear(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: fatherController,
                  decoration: InputDecoration(
                    labelText: 'Father Name',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => fatherController.clear(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rollController,
                  decoration: InputDecoration(
                    labelText: 'Roll Number',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => rollController.clear(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contactController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Parent Contact Number',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => contactController.clear(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: targetClass,
                  decoration: const InputDecoration(
                    labelText: 'Class',
                    border: OutlineInputBorder(),
                  ),
                  items: classNames
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setModalState(() => targetClass = val);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final father = fatherController.text.trim();
                final roll = rollController.text.trim();
                final contact = contactController.text.trim();
                if (name.isEmpty) return;

                final finalFather = father.isEmpty ? '-' : father;
                final finalRoll = roll.isEmpty ? '-' : roll;
                final finalContact = contact.isEmpty ? 'Not Provided' : contact;

                try {
                  if (isEditing) {
                    final updated = StudentRecord(
                      id: existingStudent.id,
                      name: name,
                      fatherName: finalFather,
                      rollNo: finalRoll,
                      className: targetClass,
                      parentContact: finalContact,
                    );
                    await SupabaseCloudService.upsertRow(
                      'students',
                      updated.toDbJson(),
                    );

                    for (final r in _records) {
                      if (r.studentId == existingStudent.id) {
                        await SupabaseCloudService.upsertRow(
                          'attendance_records',
                          {
                            ...r.toDbJson(),
                            'student_name': name,
                            'father_name': finalFather,
                            'roll_no': finalRoll,
                            'class_name': targetClass,
                          },
                        );
                      }
                    }

                    if (!mounted) return;
                    setState(() {
                      _selectedClass = targetClass;
                      final idx = _students
                          .indexWhere((s) => s.id == existingStudent.id);
                      if (idx != -1) _students[idx] = updated;
                      for (int i = 0; i < _records.length; i++) {
                        if (_records[i].studentId == existingStudent.id) {
                          _records[i] = AttendanceLogEntry(
                            id: _records[i].id,
                            studentId: existingStudent.id,
                            studentName: name,
                            fatherName: finalFather,
                            rollNo: finalRoll,
                            className: targetClass,
                            status: _records[i].status,
                            dateKey: _records[i].dateKey,
                            recordedAt: _records[i].recordedAt,
                          );
                        }
                      }
                    });
                  } else {
                    final newStudent = StudentRecord(
                      id: DateTime.now().microsecondsSinceEpoch.toString(),
                      name: name,
                      fatherName: finalFather,
                      rollNo: finalRoll,
                      className: targetClass,
                      parentContact: finalContact,
                    );
                    await SupabaseCloudService.upsertRow(
                      'students',
                      newStudent.toDbJson(),
                    );
                    if (!mounted) return;
                    setState(() {
                      _selectedClass = targetClass;
                      _students.add(newStudent);
                    });
                  }

                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } catch (e) {
                  _showErrorSnack(e);
                }
              },
              child: Text(isEditing ? 'Update' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteStudent(StudentRecord student) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Student?'),
        content: Text(
          'Remove "${student.name}" and their attendance records from cloud?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await SupabaseCloudService.deleteByEq(
          'attendance_records',
          'student_id',
          student.id,
        );
        await SupabaseCloudService.deleteByEq('students', 'id', student.id);
        if (!mounted) return;
        setState(() {
          _students.removeWhere((s) => s.id == student.id);
          _records.removeWhere((r) => r.studentId == student.id);
        });
      } catch (e) {
        _showErrorSnack(e);
      }
    }
  }

  void _showPrincipalSettingsDialog() {
    final nameCtrl = TextEditingController(text: widget.principalName);
    final userCtrl = TextEditingController(text: widget.principalUsername);
    final passCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Principal Login Settings (Cloud)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Principal Name',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => nameCtrl.clear(),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: userCtrl,
                decoration: InputDecoration(
                  labelText: 'Principal Username',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => userCtrl.clear(),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'New Password / PIN',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => passCtrl.clear(),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final n = nameCtrl.text.trim();
              final u = userCtrl.text.trim();
              final p = passCtrl.text.trim();
              if (n.isNotEmpty && u.isNotEmpty && p.length >= 4) {
                try {
                  await SupabaseCloudService.upsertRow('principal_config', {
                    'id': widget.principalId,
                    'principal_name': n,
                    'username': u,
                    'password': p,
                  });
                  widget.onCredentialsUpdated(n, u, p);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Principal login credentials updated on cloud.',
                        ),
                      ),
                    );
                  }
                } catch (e) {
                  _showErrorSnack(e);
                }
              }
            },
            child: const Text('Update Login'),
          ),
        ],
      ),
    );
  }

  void _openIndividualStudentSheetAndReceipt(StudentRecord student) {
    final classInfo = _getClassInfo(student.className);
    final teacherName = classInfo?.teacherName ?? 'Not Assigned';

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StudentIndividualSheetScreen(
          student: student,
          teacherName: teacherName,
          principalName: widget.principalName,
          allRecords: _records,
          initialMonth: _selectedReportMonth,
          initialYear: _selectedReportYear,
        ),
      ),
    );
  }

  void _showEditLogDialog(AttendanceLogEntry rec) {
    AttendanceStatus selectedStatus = rec.status;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text('Edit Attendance: ${rec.studentName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Class: ${rec.className} • Roll: ${rec.rollNo}'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Present'),
                    selected: selectedStatus == AttendanceStatus.present,
                    selectedColor: Colors.green.shade100,
                    onSelected: (_) => setModalState(
                      () => selectedStatus = AttendanceStatus.present,
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Absent'),
                    selected: selectedStatus == AttendanceStatus.absent,
                    selectedColor: Colors.red.shade100,
                    onSelected: (_) => setModalState(
                      () => selectedStatus = AttendanceStatus.absent,
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Leave'),
                    selected: selectedStatus == AttendanceStatus.leave,
                    selectedColor: Colors.orange.shade100,
                    onSelected: (_) => setModalState(
                      () => selectedStatus = AttendanceStatus.leave,
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final now = DateTime.now();
                final updated = AttendanceLogEntry(
                  id: rec.id,
                  studentId: rec.studentId,
                  studentName: rec.studentName,
                  fatherName: rec.fatherName,
                  rollNo: rec.rollNo,
                  className: rec.className,
                  status: selectedStatus,
                  dateKey: rec.dateKey,
                  recordedAt: now,
                );
                try {
                  await SupabaseCloudService.upsertRow(
                    'attendance_records',
                    updated.toDbJson(),
                  );
                  if (!mounted) return;
                  setState(() {
                    final idx = _records.indexWhere((r) => r.id == rec.id);
                    if (idx != -1) _records[idx] = updated;
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } catch (e) {
                  _showErrorSnack(e);
                }
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteSingleLog(AttendanceLogEntry rec) async {
    try {
      await SupabaseCloudService.deleteByEq('attendance_records', 'id', rec.id);
      if (!mounted) return;
      setState(() {
        _records.removeWhere((r) => r.id == rec.id);
      });
    } catch (e) {
      _showErrorSnack(e);
    }
  }

  Future<void> _clearAllLogs() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear All Logs?'),
        content: const Text(
          'Erase all saved attendance history records from cloud database?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Erase All'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await SupabaseCloudService.deleteAllRows('attendance_records');
        if (!mounted) return;
        setState(() => _records.clear());
      } catch (e) {
        _showErrorSnack(e);
      }
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }
    Widget _buildSchoolHeaderBanner() {
    final currentClassInfo = _getClassInfo(_selectedClass);

    return Card(
      elevation: 2,
      color: const Color(0xFF0B532C),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFD4AF37), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Color(0xFFD4AF37),
                    shape: BoxShape.circle,
                  ),
                  child: buildSchoolLogo(size: 72),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'GBHSS Ahmed Khan Baloch',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'District Thatta • Sindh (Cloud Connected)',
                        style: TextStyle(
                          color: Color(0xFFFDE047),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Principal: ${widget.principalName}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (currentClassInfo != null) ...[
              const Divider(color: Colors.white24, height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Class: ${currentClassInfo.className}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    'Class Teacher: ${currentClassInfo.teacherName}',
                    style: const TextStyle(
                      color: Color(0xFFFDE047),
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildClassSelectorDropdown() {
    final classNames = _classes.map((c) => c.className).toList();
    if (classNames.isEmpty) {
      return const Text(
        'No classes yet. Tap + Add Class to create a class and assign a Class Teacher.',
      );
    }
    return DropdownButtonFormField<String>(
      value: classNames.contains(_selectedClass)
          ? _selectedClass
          : classNames.first,
      decoration: const InputDecoration(
        labelText: 'Select Class',
        border: OutlineInputBorder(),
      ),
      items: classNames
          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
          .toList(),
      onChanged: (val) => setState(() => _selectedClass = val),
    );
  }

  Widget _buildAttendanceSheetTab() {
    final dateKey = _toDateKey(_selectedDate);
    final classStudents = _selectedClass == null
        ? <StudentRecord>[]
        : _students.where((s) => s.className == _selectedClass).toList();

    int presentCount = 0;
    int absentCount = 0;
    int leaveCount = 0;

    for (final s in classStudents) {
      final rec = _findRecord(s.id, dateKey);
      if (rec?.status == AttendanceStatus.present) presentCount++;
      if (rec?.status == AttendanceStatus.absent) absentCount++;
      if (rec?.status == AttendanceStatus.leave) leaveCount++;
    }

    final hasAnyMarked = (presentCount + absentCount + leaveCount) > 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSchoolHeaderBanner(),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.calendar_today, color: Colors.blue),
                        const SizedBox(width: 8),
                        Text('Date: ${_formatDateOnly(_selectedDate)}'),
                      ],
                    ),
                    TextButton(
                      onPressed: _pickDate,
                      child: const Text('Change Date'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildClassSelectorDropdown(),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Text(
                      'Present: $presentCount',
                      style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Absent: $absentCount',
                      style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Leave: $leaveCount',
                      style: const TextStyle(
                        color: Colors.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (hasAnyMarked) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _clearEntireClassSheet,
                      icon: const Icon(
                        Icons.backspace_outlined,
                        color: Colors.red,
                        size: 18,
                      ),
                      label: const Text(
                        'Clear Sheet',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (classStudents.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No students in this class yet. Add students to mark attendance.',
              ),
            ),
          )
        else
          ...classStudents.map((student) {
            final currentRec = _findRecord(student.id, dateKey);
            final status = currentRec?.status;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${student.name} (Roll: ${student.rollNo})',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Father: ${student.fatherName} • Contact: ${student.parentContact}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.receipt_long,
                            size: 21,
                            color: Color(0xFF0B532C),
                          ),
                          tooltip: 'Individual Sheet & Receipt',
                          onPressed: () =>
                              _openIndividualStudentSheetAndReceipt(student),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.edit,
                            size: 20,
                            color: Colors.blueGrey,
                          ),
                          tooltip: 'Edit Student',
                          onPressed: () => _showAddOrEditStudentDialog(
                            existingStudent: student,
                          ),
                        ),
                        if (currentRec != null)
                          IconButton(
                            icon: const Icon(
                              Icons.backspace_outlined,
                              size: 20,
                              color: Colors.red,
                            ),
                            tooltip: 'Erase Mark',
                            onPressed: () =>
                                _clearSingleStudentAttendance(student),
                          ),
                      ],
                    ),
                    if (currentRec != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Marked: ${_formatDateTime(currentRec.recordedAt)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Present'),
                          selected: status == AttendanceStatus.present,
                          selectedColor: Colors.green.shade100,
                          onSelected: (_) => _markStudentAttendance(
                            student,
                            AttendanceStatus.present,
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('Absent'),
                          selected: status == AttendanceStatus.absent,
                          selectedColor: Colors.red.shade100,
                          onSelected: (_) => _markStudentAttendance(
                            student,
                            AttendanceStatus.absent,
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('Leave'),
                          selected: status == AttendanceStatus.leave,
                          selectedColor: Colors.orange.shade100,
                          onSelected: (_) => _markStudentAttendance(
                            student,
                            AttendanceStatus.leave,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildStudentsTab() {
    final classInfo = _getClassInfo(_selectedClass);
    final classStudents = _selectedClass == null
        ? <StudentRecord>[]
        : _students.where((s) => s.className == _selectedClass).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Class-Wise Student Directory',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                _buildClassSelectorDropdown(),
                if (classInfo != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Class Teacher: ${classInfo.teacherName}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0B532C),
                        ),
                      ),
                      Text('Total: ${classStudents.length}'),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (classStudents.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No students added in this class yet. Tap + Add Student.',
              ),
            ),
          )
        else
          ...classStudents.map(
            (student) => Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE8F5E9),
                  child: Icon(Icons.person, color: Color(0xFF0B532C)),
                ),
                title: Text(
                  '${student.name} (Roll: ${student.rollNo})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Father: ${student.fatherName}\nParent Contact: ${student.parentContact}',
                ),
                isThreeLine: true,
                onTap: () => _openIndividualStudentSheetAndReceipt(student),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.receipt_long,
                        color: Color(0xFF0B532C),
                      ),
                      tooltip: 'Sheet & Receipt',
                      onPressed: () =>
                          _openIndividualStudentSheetAndReceipt(student),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit, color: Colors.blue),
                      tooltip: 'Edit Student',
                      onPressed: () => _showAddOrEditStudentDialog(
                        existingStudent: student,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Delete Student',
                      onPressed: () => _deleteStudent(student),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
    Widget _buildMonthlyResultTab() {
    final classInfo = _getClassInfo(_selectedClass);
    final classStudents = _selectedClass == null
        ? <StudentRecord>[]
        : _students.where((s) => s.className == _selectedClass).toList();

    final monthPrefix =
        '${_selectedReportYear.toString().padLeft(4, '0')}-${_selectedReportMonth.toString().padLeft(2, '0')}-';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Monthly Class Attendance Result',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                _buildClassSelectorDropdown(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _selectedReportMonth,
                        decoration: const InputDecoration(
                          labelText: 'Month',
                          border: OutlineInputBorder(),
                        ),
                        items: List.generate(
                          12,
                          (i) => DropdownMenuItem(
                            value: i + 1,
                            child: Text(_monthName(i + 1)),
                          ),
                        ),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedReportMonth = val);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _selectedReportYear,
                        decoration: const InputDecoration(
                          labelText: 'Year',
                          border: OutlineInputBorder(),
                        ),
                        items: List.generate(8, (i) => 2024 + i)
                            .map(
                              (yr) => DropdownMenuItem(
                                value: yr,
                                child: Text('$yr'),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedReportYear = val);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                if (classInfo != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Class Teacher: ${classInfo.teacherName}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0B532C),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (classStudents.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No students in this class for monthly result.'),
            ),
          )
        else
          ...classStudents.map((student) {
            final monthRecs = _records
                .where(
                  (r) =>
                      r.studentId == student.id &&
                      r.dateKey.startsWith(monthPrefix),
                )
                .toList();

            final pCount = monthRecs
                .where((r) => r.status == AttendanceStatus.present)
                .length;
            final aCount = monthRecs
                .where((r) => r.status == AttendanceStatus.absent)
                .length;
            final lCount = monthRecs
                .where((r) => r.status == AttendanceStatus.leave)
                .length;
            final totalDays = monthRecs.length;
            final percentage =
                totalDays > 0 ? (pCount / totalDays) * 100.0 : 0.0;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${student.name} (Roll: ${student.rollNo})',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: percentage >= 75
                                ? Colors.green.shade100
                                : Colors.orange.shade100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${percentage.toStringAsFixed(1)}%',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: percentage >= 75
                                  ? Colors.green.shade900
                                  : Colors.orange.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Father: ${student.fatherName} • Parent: ${student.parentContact}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Total Days: $totalDays'),
                        Text(
                          'Present: $pCount',
                          style: const TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Absent: $aCount',
                          style: const TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Leave: $lCount',
                          style: const TextStyle(
                            color: Colors.orange,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _openIndividualStudentSheetAndReceipt(student),
                        icon: const Icon(Icons.receipt_long, size: 18),
                        label: const Text('View Sheet & Receipt'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildClassesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_classes.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No classes added yet. Tap + Add Class to add a class and its Class Teacher.',
              ),
            ),
          )
        else
          ..._classes.map(
            (clsInfo) => Card(
              child: ListTile(
                leading: const Icon(Icons.class_, color: Colors.teal),
                title: Text(
                  clsInfo.className,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Class Teacher: ${clsInfo.teacherName}\nStudents: ${_students.where((s) => s.className == clsInfo.className).length}',
                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, color: Colors.blue),
                      tooltip: 'Edit Class & Teacher',
                      onPressed: () =>
                          _showAddOrEditClassDialog(existingClass: clsInfo),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Delete Class',
                      onPressed: () => _deleteClass(clsInfo),
                    ),
                  ],
                ),
                onTap: () {
                  setState(() {
                    _selectedClass = clsInfo.className;
                    _selectedIndex = 1;
                  });
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_records.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _clearAllLogs,
                icon: const Icon(Icons.delete_sweep, color: Colors.red),
                label: const Text(
                  'Clear All Logs',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ),
          ),
        if (_records.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No attendance history recorded yet.'),
            ),
          )
        else
          ..._records.map((rec) {
            final (label, color) = switch (rec.status) {
              AttendanceStatus.present => ('Present', Colors.green),
              AttendanceStatus.absent => ('Absent', Colors.red),
              AttendanceStatus.leave => ('Leave', Colors.orange),
            };
            return Card(
              child: ListTile(
                leading: Icon(Icons.schedule, color: color),
                title: Text('${rec.studentName} — $label'),
                subtitle: Text(
                  '${rec.className} • Roll: ${rec.rollNo} • Father: ${rec.fatherName}\n${_formatDateTime(rec.recordedAt)}',
                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, color: Colors.blue),
                      tooltip: 'Edit Log',
                      onPressed: () => _showEditLogDialog(rec),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Erase Log',
                      onPressed: () => _deleteSingleLog(rec),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Syncing with Supabase Cloud...'),
            ],
          ),
        ),
      );
    }

    if (_syncError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('GBHSS Ahmed Khan Baloch')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 48, color: Colors.red),
                const SizedBox(height: 12),
                Text(
                  'Could not load cloud data:\n$_syncError',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _loadAllFromCloud,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry Sync'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final pages = [
      _buildAttendanceSheetTab(),
      _buildStudentsTab(),
      _buildMonthlyResultTab(),
      _buildClassesTab(),
      _buildHistoryTab(),
    ];

    final titles = [
      'GBHSS Ahmed Khan Baloch',
      'Class Student Lists',
      'Monthly Class Result',
      'Classes & Teachers',
      'Attendance Date & Time Log',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_selectedIndex]),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync, color: Color(0xFF0B532C)),
            tooltip: 'Sync Cloud Data',
            onPressed: _loadAllFromCloud,
          ),
          IconButton(
            icon: const Icon(Icons.lock, color: Color(0xFF0B532C)),
            tooltip: 'Lock Session (Principal Only)',
            onPressed: widget.onLockSession,
          ),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: Color(0xFF0B532C)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  buildSchoolLogo(size: 54),
                  const SizedBox(height: 8),
                  const Text(
                    'GBHSS Ahmed Khan Baloch',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Principal: ${widget.principalName}',
                    style: const TextStyle(
                      color: Color(0xFFFDE047),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.fact_check, color: Colors.blue),
              title: const Text('Daily Attendance Sheet'),
              selected: _selectedIndex == 0,
              onTap: () {
                setState(() => _selectedIndex = 0);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.people, color: Colors.green),
              title: const Text('Students (Class-Wise)'),
              selected: _selectedIndex == 1,
              onTap: () {
                setState(() => _selectedIndex = 1);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.assessment, color: Colors.purple),
              title: const Text('Monthly Class Result'),
              selected: _selectedIndex == 2,
              onTap: () {
                setState(() => _selectedIndex = 2);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.class_, color: Colors.teal),
              title: const Text('Classes & Teachers'),
              selected: _selectedIndex == 3,
              onTap: () {
                setState(() => _selectedIndex = 3);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.schedule, color: Colors.amber),
              title: const Text('Attendance Log'),
              selected: _selectedIndex == 4,
              onTap: () {
                setState(() => _selectedIndex = 4);
                Navigator.pop(context);
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.sync, color: Colors.blue),
              title: const Text('Refresh / Sync Cloud'),
              onTap: () {
                Navigator.pop(context);
                _loadAllFromCloud();
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.admin_panel_settings,
                color: Color(0xFF0B532C),
              ),
              title: const Text('Principal Login Settings'),
              onTap: () {
                Navigator.pop(context);
                _showPrincipalSettingsDialog();
              },
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline, color: Colors.red),
              title: const Text('Lock App (Principal Only)'),
              onTap: () {
                Navigator.pop(context);
                widget.onLockSession();
              },
            ),
          ],
        ),
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex > 3 ? 0 : _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.fact_check, color: Colors.blue),
            label: 'Sheet',
          ),
          NavigationDestination(
            icon: Icon(Icons.people, color: Colors.green),
            label: 'Students',
          ),
          NavigationDestination(
            icon: Icon(Icons.assessment, color: Colors.purple),
            label: 'Result',
          ),
          NavigationDestination(
            icon: Icon(Icons.class_, color: Colors.teal),
            label: 'Classes',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (_selectedIndex == 3) {
            _showAddOrEditClassDialog();
          } else {
            _showAddOrEditStudentDialog();
          }
        },
        icon: const Icon(Icons.add),
        label: Text(_selectedIndex == 3 ? 'Add Class' : 'Add Student'),
      ),
    );
  }
}

class StudentIndividualSheetScreen extends StatefulWidget {
  final StudentRecord student;
  final String teacherName;
  final String principalName;
  final List<AttendanceLogEntry> allRecords;
  final int initialMonth;
  final int initialYear;

  const StudentIndividualSheetScreen({
    super.key,
    required this.student,
    required this.teacherName,
    required this.principalName,
    required this.allRecords,
    required this.initialMonth,
    required this.initialYear,
    });

  @override
  State<StudentIndividualSheetScreen> createState() =>
      _StudentIndividualSheetScreenState();
}

class _StudentIndividualSheetScreenState
    extends State<StudentIndividualSheetScreen> {
  late int _month;
  late int _year;

  @override
  void initState() {
    super.initState();
    _month = widget.initialMonth;
    _year = widget.initialYear;
  }

  @override
  Widget build(BuildContext context) {
    final monthPrefix =
        '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}-';

    final studentRecords = widget.allRecords
        .where(
          (r) =>
              r.studentId == widget.student.id &&
              r.dateKey.startsWith(monthPrefix),
        )
        .toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));

    final pCount = studentRecords
        .where((r) => r.status == AttendanceStatus.present)
        .length;
    final aCount = studentRecords
        .where((r) => r.status == AttendanceStatus.absent)
        .length;
    final lCount = studentRecords
        .where((r) => r.status == AttendanceStatus.leave)
        .length;
    final total = studentRecords.length;
    final pct = total > 0 ? (pCount / total) * 100.0 : 0.0;

    final receiptNo =
        'AKB-$_year${_month.toString().padLeft(2, '0')}-${widget.student.rollNo}';
    final issuedAt = _formatDateTime(DateTime.now());

    final receiptSummaryText = '''
========================================
   GBHSS AHMED KHAN BALOCH
   District Thatta • Sindh
   OFFICIAL ATTENDANCE RECEIPT / INVOICE
========================================
Receipt No : $receiptNo
Issued At  : $issuedAt
Month/Year : ${_monthName(_month)} $_year
----------------------------------------
Student Name   : ${widget.student.name}
Father Name    : ${widget.student.fatherName}
Roll Number    : ${widget.student.rollNo}
Class          : ${widget.student.className}
Class Teacher  : ${widget.teacherName}
Parent Contact : ${widget.student.parentContact}
----------------------------------------
Working Days   : $total
Present Days   : $pCount
Absent Days    : $aCount
Leave Days     : $lCount
Attendance %   : ${pct.toStringAsFixed(1)}%
----------------------------------------
Authorized By  : Principal ${widget.principalName}
========================================
''';

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.student.name} • Sheet & Receipt'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: _month,
                  decoration: const InputDecoration(
                    labelText: 'Month',
                    border: OutlineInputBorder(),
                  ),
                  items: List.generate(
                    12,
                    (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text(_monthName(i + 1)),
                    ),
                  ),
                  onChanged: (val) {
                    if (val != null) setState(() => _month = val);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: _year,
                  decoration: const InputDecoration(
                    labelText: 'Year',
                    border: OutlineInputBorder(),
                  ),
                  items: List.generate(8, (i) => 2024 + i)
                      .map(
                        (yr) => DropdownMenuItem(value: yr, child: Text('$yr')),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _year = val);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Card(
            elevation: 3,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xFF0B532C), width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      buildSchoolLogo(size: 56),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'GBHSS Ahmed Khan Baloch',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0B532C),
                              ),
                            ),
                            Text(
                              'District Thatta • Sindh',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'ATTENDANCE RECEIPT / INVOICE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.deepOrange,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  _receiptRow('Receipt No:', receiptNo),
                  _receiptRow('Issued Date & Time:', issuedAt),
                  _receiptRow('Report Period:', '${_monthName(_month)} $_year'),
                  const Divider(height: 18),
                  _receiptRow('Student Name:', widget.student.name),
                  _receiptRow('Father Name:', widget.student.fatherName),
                  _receiptRow('Roll Number:', widget.student.rollNo),
                  _receiptRow('Class:', widget.student.className),
                  _receiptRow('Class Teacher:', widget.teacherName),
                  _receiptRow('Parent Contact:', widget.student.parentContact),
                  const Divider(height: 18),
                  _receiptRow('Total Marked Days:', '$total'),
                  _receiptRow('Present:', '$pCount', valueColor: Colors.green),
                  _receiptRow('Absent:', '$aCount', valueColor: Colors.red),
                  _receiptRow('Leave:', '$lCount', valueColor: Colors.orange),
                  _receiptRow(
                    'Attendance Percentage:',
                    '${pct.toStringAsFixed(1)}%',
                    valueColor: const Color(0xFF0B532C),
                  ),
                  const Divider(height: 18),
                  _receiptRow(
                    'Verified By:',
                    'Principal ${widget.principalName}',
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0B532C),
                      ),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: receiptSummaryText),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Attendance Receipt copied! Ready to send to parent.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy Official Receipt / Invoice'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Individual Date-by-Date Attendance Sheet',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (studentRecords.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No attendance records for this month.'),
              ),
            )
          else
            ...studentRecords.map((rec) {
              final (label, color) = switch (rec.status) {
                AttendanceStatus.present => ('Present', Colors.green),
                AttendanceStatus.absent => ('Absent', Colors.red),
                AttendanceStatus.leave => ('Leave', Colors.orange),
              };
              return Card(
                child: ListTile(
                  leading: Icon(Icons.event_available, color: color),
                  title: Text('Date: ${rec.dateKey}'),
                  subtitle: Text('Saved: ${_formatDateTime(rec.recordedAt)}'),
                  trailing: Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _receiptRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 145,
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: valueColor ?? Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
    
