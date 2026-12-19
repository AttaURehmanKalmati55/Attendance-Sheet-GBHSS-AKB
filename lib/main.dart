import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'principal_auth_service.dart';
import 'principal_login_widget.dart';


typedef JsonRow = Map<String, dynamic>;
typedef JsonRowList = List<JsonRow>;

const String kSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://roztifgkpqqinmzabvvc.supabase.co',
);

const String kSupabaseAnonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: '',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: kSupabaseUrl,
    anonKey: kSupabaseAnonKey,
  );
  runApp(const SchoolAttendanceApp());
};

class SupabaseConfig {
  static const String proxyHost =
      'gbhss-supabase-proxy.attaurehmankalmati.workers.dev';
  static const String restBaseUrl = 'https://$proxyHost';
  static const String publishableKey =
      'sb_publishable_wD9w17efg6pT5lGPhAv9MA_637L_AaP';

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
      // Fallback to Cloudflare IPs with Host header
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

        if (body != null && method != 'GET' && method != 'HEAD') {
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

  static Future<JsonRowList> fetchRows(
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
        return decoded
            .whereType()
            .map((item) => JsonRow.from(item))
            .toList();
      }
      return <JsonRow>[];
    }
    throw Exception(
      'Supabase GET ($table) failed [${res.statusCode}]: ${res.body}',
    );
  }

  static Future<void> upsertRow(String table, JsonRow data) async {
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
  return '$d/$m/$y $h:$min $period';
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

Widget buildSchoolLogo([double size = 72]) {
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

  JsonRow toDbJson() => {
        'id': id,
        'class_name': className,
        'teacher_name': teacherName,
      };

  factory SchoolClassInfo.fromDbJson(JsonRow json) => SchoolClassInfo(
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

  JsonRow toDbJson() => {
        'id': id,
        'name': name,
        'father_name': fatherName,
        'roll_no': rollNo,
        'class_name': className,
        'parent_contact': parentContact,
      };

  factory StudentRecord.fromDbJson(JsonRow json) => StudentRecord(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        fatherName: json['father_name']?.toString() ?? '',
        rollNo: json['roll_no']?.toString() ?? '',
        className: json['class_name']?.toString() ?? '',
        parentContact: json['parent_contact']?.toString() ?? '',
      );
}

class AttendanceEntry {
  final String id;
  final String studentId;
  final String studentName;
  final String rollNo;
  final String className;
  final String dateKey;
  final AttendanceStatus status;
  final String markedBy;
  final String updatedAt;

  AttendanceEntry({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.rollNo,
    required this.className,
    required this.dateKey,
    required this.status,
    required this.markedBy,
    required this.updatedAt,
  });

  JsonRow toDbJson() => {
        'id': id,
        'student_id': studentId,
        'student_name': studentName,
        'roll_no': rollNo,
        'class_name': className,
        'date_key': dateKey,
        'status': status.name,
        'marked_by': markedBy,
        'updated_at': updatedAt,
      };

  factory AttendanceEntry.fromDbJson(JsonRow json) {
    final rawStatus = (json['status']?.toString() ?? 'present').toLowerCase();
    AttendanceStatus parsed = AttendanceStatus.present;
    if (rawStatus == 'absent') parsed = AttendanceStatus.absent;
    if (rawStatus == 'leave') parsed = AttendanceStatus.leave;

    return AttendanceEntry(
      id: json['id']?.toString() ?? '',
      studentId: json['student_id']?.toString() ?? '',
      studentName: json['student_name']?.toString() ?? '',
      rollNo: json['roll_no']?.toString() ?? '',
      className: json['class_name']?.toString() ?? '',
      dateKey: json['date_key']?.toString() ?? '',
      status: parsed,
      markedBy: json['marked_by']?.toString() ?? '',
      updatedAt: json['updated_at']?.toString() ?? '',
    );
  }
}

class SchoolAttendanceApp extends StatefulWidget {
  const SchoolAttendanceApp({super.key});

  @override
  State<SchoolAttendanceApp> createState() => _SchoolAttendanceAppState();
}

class _SchoolAttendanceAppState extends State<SchoolAttendanceApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _authService = PrincipalAuthService();
  StreamSubscription<AuthState>? _authSub;
  bool _recoveryDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.passwordRecovery) {
        _openResetPasswordDialog();
      }
    });
  }

  Future<void> _openResetPasswordDialog() async {
    final navContext = _navigatorKey.currentContext;
    if (_recoveryDialogOpen || navContext == null) return;

    _recoveryDialogOpen = true;
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorText;
    bool saving = false;

    try {
      await showDialog<void>(
        context: navContext,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: const Text('Set New Password'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Password',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm Password',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(errorText!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        final p1 = passCtrl.text;
                        final p2 = confirmCtrl.text;
                        if (p1.length < 8) {
                          setModalState(() => errorText = 'Kam az kam 8 characters likhein.');
                          return;
                        }
                        if (p1 != p2) {
                          setModalState(() => errorText = 'Dono passwords match nahi kar rahe.');
                          return;
                        }
                        setModalState(() {
                          saving = true;
                          errorText = null;
                        });
                        try {
                          await _authService.updatePasswordAfterRecovery(p1);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          final msgCtx = _navigatorKey.currentContext;
                          if (msgCtx != null) {
                            ScaffoldMessenger.of(msgCtx).showSnackBar(
                              const SnackBar(content: Text('Password update ho gaya. Ab login karein.')),
                            );
                          }
                        } on AuthException catch (e) {
                          setModalState(() {
                            saving = false;
                            errorText = e.message;
                          });
                        } catch (e) {
                          setModalState(() {
                            saving = false;
                            errorText = 'Update failed: $e';
                          });
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Update Password'),
              ),
            ],
          ),
        ),
      );
    } finally {
      passCtrl.dispose();
      confirmCtrl.dispose();
      _recoveryDialogOpen = false;
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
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


class PrincipalAuthGate extends StatefulWidget {
  const PrincipalAuthGate({super.key});

  @override
  State<PrincipalAuthGate> createState() => _PrincipalAuthGateState();
}

class _PrincipalAuthGateState extends State<PrincipalAuthGate> {
  bool _isChecking = true;
  bool _hasPrincipal = false;
  String? _errorMessage;
  JsonRow? _principalConfig;

  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _loginUserController = TextEditingController();
  final _loginPassController = TextEditingController();
  bool _obscureSetupPass = true;
  bool _obscureLoginPass = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadPrincipalConfig();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _loginUserController.dispose();
    _loginPassController.dispose();
    super.dispose();
  }

  Future<void> _loadPrincipalConfig() async {
    setState(() {
      _isChecking = true;
      _errorMessage = null;
    });
    try {
      final rows = await SupabaseCloudService.fetchRows(
        'principal_config',
        querySuffix: 'id=eq.main_principal&limit=1',
      );
      if (!mounted) return;
      if (rows.isNotEmpty) {
        setState(() {
          _principalConfig = rows.first;
          _hasPrincipal = true;
          _isChecking = false;
        });
      } else {
        setState(() {
          _principalConfig = null;
          _hasPrincipal = false;
          _isChecking = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Cloud connection error. Check internet & Supabase tables: $e';
        _isChecking = false;
      });
    }
  }

  Future<void> _createPrincipalAccount() async {
    final fullName = _nameController.text.trim();
    final username = _usernameController.text.trim();
    final pass = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (fullName.isEmpty || username.isEmpty || pass.isEmpty) {
      _showSnack('Please fill Principal Full Name, Username/ID, and Password.');
      return;
    }
    if (pass.length < 4) {
      _showSnack('Password / PIN must be at least 4 characters.');
      return;
    }
    if (pass != confirm) {
      _showSnack('Password and Confirm Password do not match.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final payload = <String, dynamic>{
        'id': 'main_principal',
        'full_name': fullName,
        'username': username,
        'password': pass,
        'updated_at': _formatDateTime(DateTime.now()),
      };
      await SupabaseCloudService.upsertRow('principal_config', payload);
      if (!mounted) return;
      setState(() {
        _principalConfig = payload;
        _hasPrincipal = true;
        _isSubmitting = false;
      });
      _openDashboard(
        principalName: fullName,
        principalUsername: username,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Failed to save Principal account on cloud: $e';
      });
    }
  }

  void _loginPrincipal() {
    final config = _principalConfig;
    if (config == null) {
      _loadPrincipalConfig();
      return;
    }
    final inputUser = _loginUserController.text.trim().toLowerCase();
    final inputPass = _loginPassController.text;
    final savedUser =
        (config['username']?.toString() ?? '').trim().toLowerCase();
    final savedPass = config['password']?.toString() ?? '';
    final savedName = config['full_name']?.toString() ?? 'Principal';

    if (inputUser.isEmpty || inputPass.isEmpty) {
      _showSnack('Enter Principal Username/ID and Password/PIN.');
      return;
    }
    if (inputUser == savedUser && inputPass == savedPass) {
      _openDashboard(
        principalName: savedName,
        principalUsername: config['username']?.toString() ?? inputUser,
      );
    } else {
      _showSnack('Invalid Principal credentials.');
    }
  }

  void _openDashboard({
    required String principalName,
    required String principalUsername,
  }) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => AttendanceDashboardScreen(
          principalName: principalName,
          principalUsername: principalUsername,
        ),
      ),
    );
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F8F5),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: Colors.green.shade800, width: 1.4),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      buildSchoolLogo(76),
                      const SizedBox(height: 12),
                      const Text(
                        'GBHSS Ahmed Khan Baloch',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0B532C),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'District Thatta • Sindh (Live Cloud)',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Colors.black54),
                      ),
                      const SizedBox(height: 18),
                      if (_isChecking)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Column(
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 12),
                              Text('Connecting to Supabase Cloud...'),
                            ],
                          ),
                        )
                      else if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: Colors.red.shade900,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _loadPrincipalConfig,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry Cloud Connection'),
                          ),
                        ),
                      ] else if (!_hasPrincipal) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.amber.shade400),
                          ),
                          child: const Text(
                            'Principal Initial Setup: Create Principal login credentials on Supabase. Teachers cannot log in directly.',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Principal Full Name',
                            prefixIcon: Icon(Icons.person),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _usernameController,
                          decoration: const InputDecoration(
                            labelText: 'Principal Username / ID',
                            prefixIcon: Icon(Icons.badge),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _passwordController,
       obscureText: _obscureSetupPass,
                          decoration: InputDecoration(
                            labelText: 'Principal Password / PIN',
                            prefixIcon: const Icon(Icons.lock),
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureSetupPass
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                              onPressed: () => setState(
                                () => _obscureSetupPass = !_obscureSetupPass,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confirmPasswordController,
                          obscureText: _obscureSetupPass,
                          decoration: const InputDecoration(
                            labelText: 'Confirm Password / PIN',
                            prefixIcon: Icon(Icons.lock_outline),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: FilledButton.icon(
                            onPressed:
                                _isSubmitting ? null : _createPrincipalAccount,
                            icon: _isSubmitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.cloud_done),
                            label: const Text('Save Principal Account & Unlock'),
                          ),
                        ),
                      ] else ...[
                        TextField(
                          controller: _loginUserController,
                          decoration: const InputDecoration(
                            labelText: 'Principal Username / ID',
                            prefixIcon: Icon(Icons.badge),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _loginPassController,
                          obscureText: _obscureLoginPass,
                          onSubmitted: (_) => _loginPrincipal(),
                          decoration: InputDecoration(
                            labelText: 'Principal Password / PIN',
                            prefixIcon: const Icon(Icons.lock),
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureLoginPass
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                              onPressed: () => setState(
                                () => _obscureLoginPass = !_obscureLoginPass,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: FilledButton.icon(
                            onPressed: _loginPrincipal,
                            icon: const Icon(Icons.login),
                            label: const Text('Login as Principal'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AttendanceDashboardScreen extends StatefulWidget {
  final String principalName;
  final String principalUsername;

  const AttendanceDashboardScreen({
    super.key,
    required this.principalName,
    required this.principalUsername,
  });

  @override
  State<AttendanceDashboardScreen> createState() =>
      _AttendanceDashboardScreenState();
}

class _AttendanceDashboardScreenState extends State<AttendanceDashboardScreen> {
  int _selectedNavIndex = 0;
  bool _isLoadingData = true;
  String? _syncError;

  final List<SchoolClassInfo> _classes = [];
  final List<StudentRecord> _students = [];
  final Map<String, AttendanceEntry> _attendanceMap = {};

  String? _selectedClassFilter;
  DateTime _selectedDate = DateTime.now();
  String _searchQuery = '';

  int _reportMonth = DateTime.now().month;
  int _reportYear = DateTime.now().year;
  String? _reportClassFilter;

  @override
  void initState() {
    super.initState();
    _loadAllCloudData();
  }

  String _attendanceKey(String studentId, String dateKey) =>
      '${studentId}_$dateKey';

  Future<void> _loadAllCloudData() async {
    setState(() {
      _isLoadingData = true;
      _syncError = null;
    });

    try {
      final classRows = await SupabaseCloudService.fetchRows(
        'school_classes',
        querySuffix: 'order=class_name.asc',
      );
      final studentRows = await SupabaseCloudService.fetchRows(
        'students',
        querySuffix: 'order=roll_no.asc',
      );
      final recordRows = await SupabaseCloudService.fetchRows(
        'attendance_records',
        querySuffix: 'order=updated_at.desc',
      );

      if (!mounted) return;

      final loadedClasses =
          classRows.map((r) => SchoolClassInfo.fromDbJson(r)).toList();
      final loadedStudents =
          studentRows.map((r) => StudentRecord.fromDbJson(r)).toList();
      final loadedRecords = <String, AttendanceEntry>{};

      for (final r in recordRows) {
        final entry = AttendanceEntry.fromDbJson(r);
        if (entry.studentId.isNotEmpty && entry.dateKey.isNotEmpty) {
          final key = entry.id.isNotEmpty
              ? entry.id
              : _attendanceKey(entry.studentId, entry.dateKey);
          loadedRecords[key] = entry;
        }
      }

      setState(() {
        _classes
          ..clear()
          ..addAll(loadedClasses);
        _students
          ..clear()
          ..addAll(loadedStudents);
        _attendanceMap
          ..clear()
          ..addAll(loadedRecords);

        if (_selectedClassFilter != null &&
            !_classes.any((c) => c.className == _selectedClassFilter)) {
          _selectedClassFilter = null;
        }
        if (_reportClassFilter != null &&
            !_classes.any((c) => c.className == _reportClassFilter)) {
          _reportClassFilter = null;
        }
        _isLoadingData = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _syncError = 'Failed to sync from Supabase: $e';
        _isLoadingData = false;
      });
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openAddClassDialog({SchoolClassInfo? editing}) async {
    final classCtrl = TextEditingController(text: editing?.className ?? '');
    final teacherCtrl = TextEditingController(text: editing?.teacherName ?? '');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(editing == null ? 'Add Class' : 'Edit Class'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: classCtrl,
              decoration: const InputDecoration(
                labelText: 'Class / Section Name (e.g. 9th-A)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: teacherCtrl,
              decoration: const InputDecoration(
                labelText: 'Class Teacher Name',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save to Cloud'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final className = classCtrl.text.trim();
    final teacherName = teacherCtrl.text.trim();
    if (className.isEmpty || teacherName.isEmpty) {
      _showSnack('Please enter both Class Name and Teacher Name.');
      return;
    }

    final item = SchoolClassInfo(
      id: editing?.id ??
          'cls_${DateTime.now().millisecondsSinceEpoch}_${className.replaceAll(RegExp(r'\s+'), '_')}',
      className: className,
      teacherName: teacherName,
    );

    try {
      await SupabaseCloudService.upsertRow('school_classes', item.toDbJson());
      await _loadAllCloudData();
      _showSnack('Class saved on cloud.');
    } catch (e) {
      _showSnack('Error saving class: $e');
    }
  }
  Future<void> _deleteClass(SchoolClassInfo cls) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Class?'),
        content: Text(
          'Delete "${cls.className}" from cloud? Students in this class will remain unless deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await SupabaseCloudService.deleteByEq('school_classes', 'id', cls.id);
      await _loadAllCloudData();
      _showSnack('Class deleted.');
    } catch (e) {
      _showSnack('Failed to delete class: $e');
    }
  }

  Future<void> _openAddStudentDialog({StudentRecord? editing}) async {
    if (_classes.isEmpty && editing == null) {
      _showSnack('Please add at least one Class first.');
      return;
    }

    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final fatherCtrl = TextEditingController(text: editing?.fatherName ?? '');
    final rollCtrl = TextEditingController(text: editing?.rollNo ?? '');
    final phoneCtrl = TextEditingController(text: editing?.parentContact ?? '');
    String chosenClass = editing?.className ??
        (_selectedClassFilter ?? _classes.first.className);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(editing == null ? 'Add Student' : 'Edit Student'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Student Full Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: fatherCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Father Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rollCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Roll No / GR No',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _classes.any((c) => c.className == chosenClass)
                      ? chosenClass
                      : (_classes.isNotEmpty ? _classes.first.className : null),
                  decoration: const InputDecoration(
                    labelText: 'Class',
                    border: OutlineInputBorder(),
                  ),
                  items: _classes
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.className,
                          child: Text(c.className),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setLocal(() => chosenClass = val);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Parent Contact (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save to Cloud'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    final name = nameCtrl.text.trim();
    final father = fatherCtrl.text.trim();
    final roll = rollCtrl.text.trim();
    final contact = phoneCtrl.text.trim();

    if (name.isEmpty || roll.isEmpty || chosenClass.isEmpty) {
      _showSnack('Student Name, Roll No, and Class are required.');
      return;
    }

    final student = StudentRecord(
      id: editing?.id ??
          'stu_${DateTime.now().millisecondsSinceEpoch}_${roll.replaceAll(RegExp(r'\W+'), '_')}',
      name: name,
      fatherName: father,
      rollNo: roll,
      className: chosenClass,
      parentContact: contact,
    );

    try {
      await SupabaseCloudService.upsertRow('students', student.toDbJson());
      await _loadAllCloudData();
      _showSnack('Student saved on cloud.');
    } catch (e) {
      _showSnack('Error saving student: $e');
    }
  }

  Future<void> _deleteStudent(StudentRecord stu) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Student?'),
        content: Text('Remove "${stu.name}" (${stu.rollNo}) from cloud?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await SupabaseCloudService.deleteByEq('students', 'id', stu.id);
      await _loadAllCloudData();
      _showSnack('Student removed.');
    } catch (e) {
      _showSnack('Failed to delete student: $e');
    }
  }

  Future<void> _markAttendance(
    StudentRecord student,
    AttendanceStatus status,
  ) async {
    final dateKey = _formatDateOnly(_selectedDate);
    final id = _attendanceKey(student.id, dateKey);
    final entry = AttendanceEntry(
      id: id,
      studentId: student.id,
      studentName: student.name,
      rollNo: student.rollNo,
      className: student.className,
      dateKey: dateKey,
      status: status,
      markedBy: '${widget.principalName} (${widget.principalUsername})',
      updatedAt: _formatDateTime(DateTime.now()),
    );

    setState(() {
      _attendanceMap[id] = entry;
    });

    try {
      await SupabaseCloudService.upsertRow('attendance_records', entry.toDbJson());
    } catch (e) {
      _showSnack('Cloud sync error while marking attendance: $e');
      await _loadAllCloudData();
    }
  }

  Future<void> _markAllVisiblePresent(List<StudentRecord> visibleStudents) async {
    if (visibleStudents.isEmpty) return;
    final dateKey = _formatDateOnly(_selectedDate);
    final nowStr = _formatDateTime(DateTime.now());
    final actor = '${widget.principalName} (${widget.principalUsername})';

    try {
      for (final s in visibleStudents) {
        final id = _attendanceKey(s.id, dateKey);
        final entry = AttendanceEntry(
          id: id,
          studentId: s.id,
          studentName: s.name,
          rollNo: s.rollNo,
          className: s.className,
          dateKey: dateKey,
          status: AttendanceStatus.present,
          markedBy: actor,
          updatedAt: nowStr,
        );
        _attendanceMap[id] = entry;
        await SupabaseCloudService.upsertRow(
          'attendance_records',
          entry.toDbJson(),
        );
      }
      if (mounted) setState(() {});
      _showSnack('Marked ${visibleStudents.length} students Present on cloud.');
    } catch (e) {
      _showSnack('Error marking all present: $e');
      await _loadAllCloudData();
    }
  }

  List<StudentRecord> _filteredStudents() {
    return _students.where((s) {
      final matchesClass =
          _selectedClassFilter == null || s.className == _selectedClassFilter;
      final q = _searchQuery.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          s.name.toLowerCase().contains(q) ||
          s.fatherName.toLowerCase().contains(q) ||
          s.rollNo.toLowerCase().contains(q) ||
          s.className.toLowerCase().contains(q);
      return matchesClass && matchesQuery;
    }).toList();
  }

  AttendanceStatus? _statusForStudentOnSelectedDate(String studentId) {
    final dateKey = _formatDateOnly(_selectedDate);
    final entry = _attendanceMap[_attendanceKey(studentId, dateKey)];
    return entry?.status;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2035, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _clearAllCloudData() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Cloud Records?'),
        content: const Text(
          'This will delete all classes, students, and attendance rows from Supabase (Principal account stays). Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await SupabaseCloudService.deleteAllRows('attendance_records');
      await SupabaseCloudService.deleteAllRows('students');
      await SupabaseCloudService.deleteAllRows('school_classes');
      await _loadAllCloudData();
      _showSnack('All cloud school records cleared.');
    } catch (e) {
      _showSnack('Error clearing cloud data: $e');
    }
  }

  Future<void> _logoutPrincipal() async {
  await PrincipalAuthService().signOut();
  if (!mounted) return;
  Navigator.of(context).pushReplacement(
    MaterialPageRoute(builder: (_) => const PrincipalAuthGate()),
  );
}

  void _openStudentReceiptSheet(
    StudentRecord student,
    List<AttendanceEntry> studentRecords,
  ) {
    int p = 0;
    int a = 0;
    int l = 0;
    for (final rec in studentRecords) {
      if (rec.status == AttendanceStatus.present) p++;
      if (rec.status == AttendanceStatus.absent) a++;
      if (rec.status == AttendanceStatus.leave) l++;
    }
    final total = p + a + l;
    final pct = total == 0 ? '0.0' : ((p / total) * 100).toStringAsFixed(1);

    final receiptSummaryText = [
      'GBHSS Ahmed Khan Baloch (District Thatta, Sindh)',
      'Official Attendance Receipt / Slip',
      '----------------------------------------',
      'Period: ${_monthName(_reportMonth)} $_reportYear',
      'Student Name: ${student.name}',
      'Father Name: ${student.fatherName.isEmpty ? '-' : student.fatherName}',
      'Roll No: ${student.rollNo} | Class: ${student.className}',
      'Present: $p | Absent: $a | Leave: $l | Total: $total',
      'Attendance %: $pct%',
      'Generated: ${_formatDateTime(DateTime.now())}',
    ].join('\n');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (ctx, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            Card(
              color: const Color(0xFFF6FBF8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFF0B532C), width: 1.2),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        buildSchoolLogo(46),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'GBHSS Ahmed Khan Baloch',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: Color(0xFF0B532C),
                                ),
                              ),
                              Text(
                                '${_monthName(_reportMonth)} $_reportYear Attendance Receipt',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    _receiptRow('Student:', student.name),
                    _receiptRow(
                      'Father Name:',
                      student.fatherName.isEmpty ? '-' : student.fatherName,
                    ),
                    _receiptRow(
                      'Roll / Class:',
                      '${student.rollNo} • ${student.className}',
                    ),
                    _receiptRow(
                      'Summary:',
                      'P: $p  |  A: $a  |  L: $l  ($pct%)',
                      valueColor: const Color(0xFF0B532C),
                    ),
                  ],
                ),
              ),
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
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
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
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    leading: Icon(Icons.event_available, color: color),
                    title: Text('Date: ${rec.dateKey}'),
                    subtitle: Text('Saved: ${rec.updatedAt}'),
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
            width: 105,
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

  @override
  Widget build(BuildContext context) {
    final titles = [
      'Live Attendance',
      'Students & Classes',
      'Monthly Report',
      'Cloud & Principal',
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF3F8F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B532C),
        foregroundColor: Colors.white,
        title: Row(
          children: [
            buildSchoolLogo(34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titles[_selectedNavIndex],
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Principal: ${widget.principalName}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Colors.amberAccent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sync from Cloud',
            onPressed: _isLoadingData ? null : _loadAllCloudData,
            icon: const Icon(Icons.sync),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: _logoutPrincipal,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: _isLoadingData
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Syncing live school data from Supabase...'),
                ],
              ),
            )
          : _syncError != null
              ? _buildSyncErrorView()
              : _buildCurrentTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedNavIndex,
        onDestinationSelected: (idx) => setState(() => _selectedNavIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.fact_check_outlined),
            selectedIcon: Icon(Icons.fact_check),
            label: 'Attendance',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Roster',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Report',
          ),
          NavigationDestination(
            icon: Icon(Icons.cloud_outlined),
            selectedIcon: Icon(Icons.cloud),
            label: 'Cloud',
          ),
        ],
      ),
      floatingActionButton: _selectedNavIndex == 1
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'add_class_fab',
                  onPressed: () => _openAddClassDialog(),
                  tooltip: 'Add Class',
                  child: const Icon(Icons.class_),
                ),
                const SizedBox(height: 10),
                FloatingActionButton(
                  heroTag: 'add_student_fab',
                  onPressed: () => _openAddStudentDialog(),
                  tooltip: 'Add Student',
                  child: const Icon(Icons.person_add),
                ),
              ],
            )
          : null,
    );
  }

  Widget _buildSyncErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off, size: 46, color: Colors.red.shade700),
                const SizedBox(height: 10),
                Text(
                  _syncError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.red.shade900),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _loadAllCloudData,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry Cloud Sync'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentTab() {
    switch (_selectedNavIndex) {
      case 0:
        return _buildAttendanceTab();
      case 1:
        return _buildRosterTab();
      case 2:
        return _buildReportTab();
      default:
        return _buildCloudTab();
    }
  }

  Widget _buildAttendanceTab() {
    final students = _filteredStudents();
    int presentCount = 0;
    int absentCount = 0;
    int leaveCount = 0;

    for (final s in students) {
      final st = _statusForStudentOnSelectedDate(s.id);
      if (st == AttendanceStatus.present) presentCount++;
      if (st == AttendanceStatus.absent) absentCount++;
      if (st == AttendanceStatus.leave) leaveCount++;
    }

    return Column(
      children: [
        Card(
          margin: const EdgeInsets.all(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_today, size: 18),
                        label: Text('Date: ${_formatDateOnly(_selectedDate)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        value: _selectedClassFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Class',
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All Classes'),
                          ),
                          ..._classes.map(
                            (c) => DropdownMenuItem<String?>(
                              value: c.className,
                              child: Text(c.className),
                            ),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => _selectedClassFilter = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: const InputDecoration(
                    hintText: 'Search student by name, roll no, or father...',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _statChip('Total: ${students.length}', Colors.blueGrey),
                    _statChip('Present: $presentCount', Colors.green),
                    _statChip('Absent: $absentCount', Colors.red),
                    _statChip('Leave: $leaveCount', Colors.orange),
                  ],
                ),
                if (students.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _markAllVisiblePresent(students),
                      icon: const Icon(Icons.done_all),
                      label: const Text('Mark All Shown Present'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: students.isEmpty
              ? const Center(
                  child: Text(
                    'No students found. Add classes & students in Roster tab.',
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  itemCount: students.length,
                  itemBuilder: (ctx, i) {
                    final s = students[i];
                    final status = _statusForStudentOnSelectedDate(s.id);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: const Color(0xFF0B532C),
                                  foregroundColor: Colors.white,
                                  child: Text(
                                    s.rollNo.isNotEmpty ? s.rollNo : '#',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      Text(
                                        'Class: ${s.className}${s.fatherName.isNotEmpty ? ' • F/N: ${s.fatherName}' : ''}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _statusButton(
                                    label: 'Present',
                                    selected: status == AttendanceStatus.present,
                                    activeColor: Colors.green.shade700,
                                    onTap: () => _markAttendance(
                                      s,
                                      AttendanceStatus.present,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _statusButton(
                                    label: 'Absent',
                                    selected: status == AttendanceStatus.absent,
                                    activeColor: Colors.red.shade700,
                                    onTap: () => _markAttendance(
                                      s,
                                      AttendanceStatus.absent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _statusButton(
                                    label: 'Leave',
                                    selected: status == AttendanceStatus.leave,
                                    activeColor: Colors.orange.shade800,
                                    onTap: () => _markAttendance(
                                      s,
                                      AttendanceStatus.leave,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _statChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _statusButton({
    required String label,
    required bool selected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return selected
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: activeColor,
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
            child: Text(label, style: const TextStyle(fontSize: 12.5)),
          )
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
            child: Text(label, style: const TextStyle(fontSize: 12.5)),
          );
  }

  Widget _buildRosterTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Classes (${_classes.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            TextButton.icon(
              onPressed: () => _openAddClassDialog(),
              icon: const Icon(Icons.add),
              label: const Text('Add Class'),
            ),
          ],
        ),
        if (_classes.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('No classes added yet.'),
            ),
          )
        else
          ..._classes.map(
            (c) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                leading: const Icon(Icons.class_, color: Color(0xFF0B532C)),
                title: Text(
                  c.className,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('Teacher: ${c.teacherName}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _openAddClassDialog(editing: c),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => _deleteClass(c),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Students (${_students.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            TextButton.icon(
              onPressed: () => _openAddStudentDialog(),
              icon: const Icon(Icons.person_add),
              label: const Text('Add Student'),
            ),
          ],
        ),
        if (_students.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('No students added yet.'),
            ),
          )
        else
          ..._students.map(
            (s) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                leading: CircleAvatar(
                  child: Text(s.rollNo.isNotEmpty ? s.rollNo : 'S'),
                ),
                title: Text(
                  s.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Roll: ${s.rollNo} • Class: ${s.className}${s.parentContact.isNotEmpty ? ' • ${s.parentContact}' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _openAddStudentDialog(editing: s),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => _deleteStudent(s),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _buildReportTab() {
    final matchingStudents = _students.where((s) {
      return _reportClassFilter == null || s.className == _reportClassFilter;
    }).toList();

    final monthEntries = _attendanceMap.values.where((e) {
      final parts = e.dateKey.split('/');
      if (parts.length != 3) return false;
      final m = int.tryParse(parts[1]);
      final y = int.tryParse(parts[2]);
      return m == _reportMonth && y == _reportYear;
    }).toList();

    String summaryText =
        '${_monthName(_reportMonth)} $_reportYear (${_reportClassFilter ?? 'All Classes'})\n';
    summaryText += '----------------------------------------\n';

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _reportMonth,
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
                        onChanged: (v) {
                          if (v != null) setState(() => _reportMonth = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _reportYear,
                        decoration: const InputDecoration(
                          labelText: 'Year',
                          border: OutlineInputBorder(),
                        ),
                        items: [2024, 2025, 2026, 2027, 2028]
                            .map(
                              (y) => DropdownMenuItem(
                                value: y,
                                child: Text('$y'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _reportYear = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  value: _reportClassFilter,
                  decoration: const InputDecoration(
                    labelText: 'Class Filter',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Classes'),
                    ),
                    ..._classes.map(
                      (c) => DropdownMenuItem<String?>(
                        value: c.className,
                        child: Text(c.className),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _reportClassFilter = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...matchingStudents.map((s) {
          final stuEntries =
              monthEntries.where((e) => e.studentId == s.id).toList();
          final p = stuEntries
              .where((e) => e.status == AttendanceStatus.present)
              .length;
          final a =
              stuEntries.where((e) => e.status == AttendanceStatus.absent).length;
          final l =
              stuEntries.where((e) => e.status == AttendanceStatus.leave).length;
          final total = p + a + l;
          final pct =
              total == 0 ? '0.0' : ((p / total) * 100).toStringAsFixed(1);

          summaryText +=
              '${s.rollNo} | ${s.name} (${s.className}) -> P:$p A:$a L:$l ($pct%)\n';

          return Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              onTap: () => _openStudentReceiptSheet(s, stuEntries),
              title: Text(
                '${s.name} (${s.rollNo})',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'Class: ${s.className} • P: $p | A: $a | L: $l • Tap for Receipt',
              ),
              trailing: Text(
                '$pct%',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: Color(0xFF0B532C),
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: summaryText));
            _showSnack('Monthly report copied to clipboard.');
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copy Monthly Report Summary'),
        ),
      ],
    );
  }
  Widget _buildCloudTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Live Cloud & Principal Info',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const Divider(),
                Text('Principal Name: ${widget.principalName}'),
                Text('Principal Username: ${widget.principalUsername}'),
                const SizedBox(height: 6),
                const Text(
                  'Proxy Endpoint: ${SupabaseConfig.restBaseUrl}',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                Text(
  'Auth Email: ${Supabase.instance.client.auth.currentUser?.email ?? 'Not signed in'}',
  style: const TextStyle(fontSize: 12, color: Colors.black54),
),
                
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _loadAllCloudData,
                    icon: const Icon(Icons.sync),
                    label: const Text('Sync Now from Cloud'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Danger Zone',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade800,
                      side: BorderSide(color: Colors.red.shade300),
                    ),
                    onPressed: _clearAllCloudData,
                    icon: const Icon(Icons.delete_forever),
                    label: const Text('Clear All School Cloud Records'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
