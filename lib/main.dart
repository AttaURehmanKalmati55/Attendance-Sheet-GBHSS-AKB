import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SchoolAttendanceApp());
}

class SchoolAttendanceApp extends StatelessWidget {
  const SchoolAttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GBHSS Ahmed Khan Baloch - Attendance',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B532C)),
        useMaterial3: true,
      ),
      home: const AttendanceHomeScreen(),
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
  return '$d/$m/$y • $h:$min $period';
}

enum AttendanceStatus { present, absent, leave }

class StudentRecord {
  final String id;
  final String name;
  final String rollNo;
  final String className;

  StudentRecord({
    required this.id,
    required this.name,
    required this.rollNo,
    required this.className,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'rollNo': rollNo,
        'className': className,
      };

  factory StudentRecord.fromJson(Map<String, dynamic> json) => StudentRecord(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        rollNo: json['rollNo']?.toString() ?? '',
        className: json['className']?.toString() ?? '',
      );
}

class AttendanceLogEntry {
  final String id;
  final String studentId;
  final String studentName;
  final String rollNo;
  final String className;
  final AttendanceStatus status;
  final String dateKey;
  final DateTime recordedAt;

  AttendanceLogEntry({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.rollNo,
    required this.className,
    required this.status,
    required this.dateKey,
    required this.recordedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'studentId': studentId,
        'studentName': studentName,
        'rollNo': rollNo,
        'className': className,
        'status': status.name,
        'dateKey': dateKey,
        'recordedAt': recordedAt.toIso8601String(),
      };

  factory AttendanceLogEntry.fromJson(Map<String, dynamic> json) {
    final statusStr = json['status']?.toString() ?? 'present';
    final parsedStatus = switch (statusStr) {
      'absent' => AttendanceStatus.absent,
      'leave' => AttendanceStatus.leave,
      _ => AttendanceStatus.present,
    };
    return AttendanceLogEntry(
      id: json['id']?.toString() ?? '',
      studentId: json['studentId']?.toString() ?? '',
      studentName: json['studentName']?.toString() ?? '',
      rollNo: json['rollNo']?.toString() ?? '',
      className: json['className']?.toString() ?? '',
      status: parsedStatus,
      dateKey: json['dateKey']?.toString() ?? '',
      recordedAt:
          DateTime.tryParse(json['recordedAt']?.toString() ?? '') ??
              DateTime.now(),
    );
  }
}

class AttendanceHomeScreen extends StatefulWidget {
  const AttendanceHomeScreen({super.key});

  @override
  State<AttendanceHomeScreen> createState() => _AttendanceHomeScreenState();
}

class _AttendanceHomeScreenState extends State<AttendanceHomeScreen>
    with WidgetsBindingObserver {
  static const String _classesKey = 'school_attendance_classes';
  static const String _studentsKey = 'school_attendance_students';
  static const String _recordsKey = 'school_attendance_records';

  int _selectedIndex = 0;
  bool _isLoading = true;

  final List<String> _classes = [];
  String? _selectedClass;
  DateTime _selectedDate = DateTime.now();

  final List<StudentRecord> _students = [];
  final List<AttendanceLogEntry> _records = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _saveData();
    }
  }

  String _toDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();

    final classesRaw = prefs.getString(_classesKey);
    if (classesRaw != null && classesRaw.isNotEmpty) {
      final decoded = jsonDecode(classesRaw) as List<dynamic>;
      _classes
        ..clear()
        ..addAll(decoded.map((e) => e.toString()));
    }

    final studentsRaw = prefs.getString(_studentsKey);
    if (studentsRaw != null && studentsRaw.isNotEmpty) {
      final decoded = jsonDecode(studentsRaw) as List<dynamic>;
      _students
        ..clear()
        ..addAll(
          decoded.map(
            (e) => StudentRecord.fromJson(e as Map<String, dynamic>),
          ),
        );
    }

    final recordsRaw = prefs.getString(_recordsKey);
    if (recordsRaw != null && recordsRaw.isNotEmpty) {
      final decoded = jsonDecode(recordsRaw) as List<dynamic>;
      _records
        ..clear()
        ..addAll(
          decoded.map(
            (e) => AttendanceLogEntry.fromJson(e as Map<String, dynamic>),
          ),
        );
    }

    if (!mounted) return;
    setState(() {
      if (_classes.isNotEmpty && !_classes.contains(_selectedClass)) {
        _selectedClass = _classes.first;
      }
      _isLoading = false;
    });
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_classesKey, jsonEncode(_classes));
    await prefs.setString(
      _studentsKey,
      jsonEncode(_students.map((s) => s.toJson()).toList()),
    );
    await prefs.setString(
      _recordsKey,
      jsonEncode(_records.map((r) => r.toJson()).toList()),
    );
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

    setState(() {
      _records.removeWhere(
        (r) => r.studentId == student.id && r.dateKey == dateKey,
      );
      _records.insert(
        0,
        AttendanceLogEntry(
          id: now.microsecondsSinceEpoch.toString(),
          studentId: student.id,
          studentName: student.name,
          rollNo: student.rollNo,
          className: student.className,
          status: status,
          dateKey: dateKey,
          recordedAt: now,
        ),
      );
    });

    await _saveData();
  }

  Future<void> _clearSingleStudentAttendance(StudentRecord student) async {
    final dateKey = _toDateKey(_selectedDate);
    setState(() {
      _records.removeWhere(
        (r) => r.studentId == student.id && r.dateKey == dateKey,
      );
    });
    await _saveData();
  }

  Future<void> _clearEntireClassSheet() async {
    if (_selectedClass == null) return;
    final dateKey = _toDateKey(_selectedDate);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear Sheet Attendance?'),
        content: Text(
          'Erase all attendance marks for $_selectedClass on ${_formatDateOnly(_selectedDate)}?',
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
      setState(() {
        _records.removeWhere(
          (r) => r.className == _selectedClass && r.dateKey == dateKey,
        );
      });
      await _saveData();
    }
  }

  void _showAddOrEditClassDialog({String? existingClass}) {
    final controller = TextEditingController(text: existingClass ?? '');
    final isEditing = existingClass != null;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isEditing ? 'Edit Class Name' : 'Add Class / Section'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Class Name (e.g. Class 9-A)',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: const Icon(Icons.clear),
              tooltip: 'Erase text',
              onPressed: () => controller.clear(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final newName = controller.text.trim();
              if (newName.isEmpty) return;

              setState(() {
                if (isEditing) {
                  final idx = _classes.indexOf(existingClass);
                  if (idx != -1) {
                    _classes[idx] = newName;
                  }
                  if (_selectedClass == existingClass) {
                    _selectedClass = newName;
                  }
                  for (int i = 0; i < _students.length; i++) {
                    if (_students[i].className == existingClass) {
                      _students[i] = StudentRecord(
                        id: _students[i].id,
                        name: _students[i].name,
                        rollNo: _students[i].rollNo,
                        className: newName,
                      );
                    }
                  }
                  for (int i = 0; i < _records.length; i++) {
                    if (_records[i].className == existingClass) {
                      _records[i] = AttendanceLogEntry(
                        id: _records[i].id,
                        studentId: _records[i].studentId,
                        studentName: _records[i].studentName,
                        rollNo: _records[i].rollNo,
                        className: newName,
                        status: _records[i].status,
                        dateKey: _records[i].dateKey,
                        recordedAt: _records[i].recordedAt,
                      );
                    }
                  }
                } else {
                  if (!_classes.contains(newName)) {
                    _classes.add(newName);
                  }
                  _selectedClass = newName;
                }
              });

              await _saveData();
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: Text(isEditing ? 'Update' : 'Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteClass(String className) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Class?'),
        content: Text(
          'Delete "$className" and all its students from the list?',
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
      setState(() {
        _classes.remove(className);
        _students.removeWhere((s) => s.className == className);
        _records.removeWhere((r) => r.className == className);
        if (_selectedClass == className) {
          _selectedClass = _classes.isNotEmpty ? _classes.first : null;
        }
      });
      await _saveData();
    }
  }

  void _showAddOrEditStudentDialog({StudentRecord? existingStudent}) {
    if (_classes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add a class first.')),
      );
      return;
    }

    final isEditing = existingStudent != null;
    final nameController =
        TextEditingController(text: existingStudent?.name ?? '');
    final rollController = TextEditingController(
      text: (existingStudent != null && existingStudent.rollNo != '-')
          ? existingStudent.rollNo
          : '',
    );
    String targetClass = existingStudent?.className ??
        (_selectedClass ?? _classes.first);
    if (!_classes.contains(targetClass)) {
      targetClass = _classes.first;
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text(isEditing ? 'Edit Student' : 'Add Student'),
          content: Column(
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
                    tooltip: 'Erase name',
                    onPressed: () => nameController.clear(),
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
                    tooltip: 'Erase roll number',
                    onPressed: () => rollController.clear(),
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
                items: _classes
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
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final roll = rollController.text.trim();
                if (name.isEmpty) return;

                final finalRoll = roll.isEmpty ? '-' : roll;

                setState(() {
                  _selectedClass = targetClass;
                  if (isEditing) {
                    final idx = _students
                        .indexWhere((s) => s.id == existingStudent.id);
                    if (idx != -1) {
                      _students[idx] = StudentRecord(
                        id: existingStudent.id,
                        name: name,
                        rollNo: finalRoll,
                        className: targetClass,
                      );
                    }
                    for (int i = 0; i < _records.length; i++) {
                      if (_records[i].studentId == existingStudent.id) {
                        _records[i] = AttendanceLogEntry(
                          id: _records[i].id,
                          studentId: existingStudent.id,
                          studentName: name,
                          rollNo: finalRoll,
                          className: targetClass,
                          status: _records[i].status,
                          dateKey: _records[i].dateKey,
                          recordedAt: _records[i].recordedAt,
                        );
                      }
                    }
                  } else {
                    _students.add(
                      StudentRecord(
                        id: DateTime.now().microsecondsSinceEpoch.toString(),
                        name: name,
                        rollNo: finalRoll,
                        className: targetClass,
                      ),
                    );
                  }
                });

                await _saveData();
                if (dialogContext.mounted) Navigator.pop(dialogContext);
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
        content: Text('Remove "${student.name}" and their attendance records?'),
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
      setState(() {
        _students.removeWhere((s) => s.id == student.id);
        _records.removeWhere((r) => r.studentId == student.id);
      });
      await _saveData();
    }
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
                setState(() {
                  final idx = _records.indexWhere((r) => r.id == rec.id);
                  if (idx != -1) {
                    _records[idx] = AttendanceLogEntry(
                      id: rec.id,
                      studentId: rec.studentId,
                      studentName: rec.studentName,
                      rollNo: rec.rollNo,
                      className: rec.className,
                      status: selectedStatus,
                      dateKey: rec.dateKey,
                      recordedAt: now,
                    );
                  }
                });
                await _saveData();
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteSingleLog(AttendanceLogEntry rec) async {
    setState(() {
      _records.removeWhere((r) => r.id == rec.id);
    });
    await _saveData();
  }

  Future<void> _clearAllLogs() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear All Logs?'),
        content: const Text('Erase all saved attendance history records?'),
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
      setState(() => _records.clear());
      await _saveData();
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

  Widget _buildSchoolLogo({double size = 74}) {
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

  Widget _buildSchoolHeaderBanner() {
    return Card(
      elevation: 2,
      color: const Color(0xFF0B532C),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFD4AF37), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Color(0xFFD4AF37),
                shape: BoxShape.circle,
              ),
              child: _buildSchoolLogo(size: 74),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'GBHSS Ahmed Khan Baloch',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'District Thatta • Sindh',
                    style: TextStyle(
                      color: Color(0xFFFDE047),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Knowledge • Discipline • Success',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
                        Text('Sheet Date: ${_formatDateOnly(_selectedDate)}'),
                      ],
                    ),
                    TextButton(
                      onPressed: _pickDate,
                      child: const Text('Change Date'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_classes.isNotEmpty)
                  DropdownButtonFormField<String>(
                    value: _selectedClass,
                    decoration: const InputDecoration(
                      labelText: 'Select Class',
                      border: OutlineInputBorder(),
                    ),
                    items: _classes
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (val) => setState(() => _selectedClass = val),
                  )
                else
                  const Text(
                    'No classes yet. Tap + to add a class or student.',
                  ),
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
                          child: Text(
                            '${student.name} (Roll: ${student.rollNo})',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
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
                      Text(
                        'Marked: ${_formatDateTime(currentRec.recordedAt)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_students.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No students added yet. Tap + to add a student.'),
            ),
          )
        else
          ..._students.map(
            (student) => Card(
              child: ListTile(
                leading: const Icon(Icons.person, color: Colors.blue),
                title: Text(student.name),
                subtitle: Text(
                  'Class: ${student.className} • Roll: ${student.rollNo}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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

  Widget _buildClassesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_classes.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No classes added yet. Tap + to add a class.'),
            ),
          )
        else
          ..._classes.map(
            (cls) => Card(
              child: ListTile(
                leading: const Icon(Icons.class_, color: Colors.teal),
                title: Text(cls),
                subtitle: Text(
                  'Students: ${_students.where((s) => s.className == cls).length}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, color: Colors.blue),
                      tooltip: 'Rename Class',
                      onPressed: () =>
                          _showAddOrEditClassDialog(existingClass: cls),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Delete Class',
                      onPressed: () => _deleteClass(cls),
                    ),
                  ],
                ),
                onTap: () {
                  setState(() {
                    _selectedClass = cls;
                    _selectedIndex = 0;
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
                  '${rec.className} (Roll: ${rec.rollNo})\n${_formatDateTime(rec.recordedAt)}',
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
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final pages = [
      _buildAttendanceSheetTab(),
      _buildStudentsTab(),
      _buildClassesTab(),
      _buildHistoryTab(),
    ];

    final titles = [
      'GBHSS Ahmed Khan Baloch',
      'Students List',
      'Classes',
      'Attendance Date & Time Log',
    ];

    return Scaffold(
      appBar: AppBar(title: Text(titles[_selectedIndex])),
      drawer: Drawer(
        child: ListView(
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: Color(0xFF0B532C)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _buildSchoolLogo(size: 56),
                  const SizedBox(height: 8),
                  const Text(
                    'GBHSS Ahmed Khan Baloch',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    'District Thatta • Sindh',
                    style: TextStyle(color: Color(0xFFFDE047), fontSize: 12),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.fact_check, color: Colors.blue),
              title: const Text('Attendance Sheet'),
              selected: _selectedIndex == 0,
              onTap: () {
                setState(() => _selectedIndex = 0);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.people, color: Colors.green),
              title: const Text('Students'),
              selected: _selectedIndex == 1,
              onTap: () {
                setState(() => _selectedIndex = 1);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.class_, color: Colors.teal),
              title: const Text('Classes'),
              selected: _selectedIndex == 2,
              onTap: () {
                setState(() => _selectedIndex = 2);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.schedule, color: Colors.amber),
              title: const Text('Attendance Log'),
              selected: _selectedIndex == 3,
              onTap: () {
                setState(() => _selectedIndex = 3);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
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
            icon: Icon(Icons.class_, color: Colors.teal),
            label: 'Classes',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule, color: Colors.amber),
            label: 'Log',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (_selectedIndex == 2) {
            _showAddOrEditClassDialog();
          } else {
            _showAddOrEditStudentDialog();
          }
        },
        icon: const Icon(Icons.add),
        label: Text(_selectedIndex == 2 ? 'Add Class' : 'Add Student'),
      ),
    );
  }
}
