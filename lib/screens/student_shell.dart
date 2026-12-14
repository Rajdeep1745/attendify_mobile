import 'semester_history_tab.dart';
import '../services/profile_service.dart';
import 'package:flutter/material.dart';
import '../widgets/profile_info_button.dart';
import '../widgets/app_loading_view.dart';
import '../services/auth_service.dart';

import '../models/subject_model.dart';
import '../services/subject_service.dart';

import 'student_home_tab.dart';
import 'student_attendance_tab.dart';
import 'student_reports_tab.dart';
import 'profile_tab.dart';

class StudentShell extends StatefulWidget {
  const StudentShell({super.key});

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell>
    with WidgetsBindingObserver {
  int currentIndex = 0;

  List<SubjectModel> subjects = [];

  bool isLoading = true;
  bool isPassed = false;

  final List<String> titles = ["Home", "Attendance", "Reports", "Profile"];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    loadSubjects();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _resume();
  }

  Future<void> _resume() async {
    final user = await AuthService.validateSession();
    if (!mounted) return;
    if (user == null) {
      Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
    } else {
      await loadSubjects();
    }
  }

  Future<void> loadSubjects() async {
    final loadingTimer = MinimumLoadingTimer();
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final profile = await ProfileService.getProfile();
      final data = await SubjectService.getSubjects();
      await loadingTimer.wait();

      if (!mounted) return;

      setState(() {
        subjects = data;
        isPassed = profile["status"] == "passed";
        isLoading = false;
      });
    } catch (e) {
      await loadingTimer.wait();
      if (!mounted) return;

      setState(() {
        subjects = [];
        isLoading = false;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Unable to load your subjects.")));
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Logout"),
          content: const Text("Are you sure you want to logout?"),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Logout"),
            ),
          ],
        );
      },
    );

    if (shouldLogout != true) return;

    await AuthService.clearSession();

    if (!context.mounted) return;

    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xffF6F7FB),

      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,

        title: Text(
          titles[currentIndex],
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),

        actions: [
          if (currentIndex == 3) const ProfileInfoButton(),
          if (currentIndex == 3)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                icon: const Icon(Icons.logout_rounded, color: Colors.black87),
                onPressed: () => _confirmLogout(context),
              ),
            ),
        ],
      ),

      body: isLoading
          ? const AppLoadingView(message: 'Loading your subjects…')
          : IndexedStack(
              index: currentIndex,
              children: [
                isPassed
                    ? const SemesterHistoryTab()
                    : StudentHomeTab(subjects: subjects),

                isPassed
                    ? const Center(
                        child: Text(
                          "Passed: view your semester totals in Reports.",
                        ),
                      )
                    : StudentAttendanceTab(subjects: subjects),

                isPassed
                    ? const SemesterHistoryTab()
                    : StudentReportsTab(subjects: subjects),

                const ProfileTab(),
              ],
            ),

      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,

        selectedItemColor: Colors.deepPurple,
        unselectedItemColor: Colors.grey,
        backgroundColor: Colors.white,

        type: BottomNavigationBarType.fixed,

        onTap: (index) {
          setState(() {
            currentIndex = index;
          });
        },

        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: "Home",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.analytics_rounded),
            label: "Attendance",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.assessment_rounded),
            label: "Reports",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_rounded),
            label: "Profile",
          ),
        ],
      ),
    );
  }
}
