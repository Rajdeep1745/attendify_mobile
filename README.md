# Attendify — Flutter app

Attendify is the student and teacher Android client for the [shared Express/PostgreSQL backend](../attendance-app-cu/README.md). Administrators create accounts through the website; signup in the app is closed. The app reads programme, semester, subject, enrollment, attendance, and profile data from the backend.

For copyable setup, run, debug APK, and release APK commands, see [COMMANDS.md](docs/COMMANDS.md). [handover.md](docs/handover.md) records architecture details and deferred work.

## What the app does

- Teachers have Home, Attendance, Subjects, and Profile tabs. They can open assigned subjects, view enrolled students, record daily attendance, upload a profile photo, and update their institution and thresholds.
- Students have Home, Attendance, Reports, and Profile tabs. They can view attendance history and reports, upload a profile photo, and update their institution.
- Administrators issue accounts. New users sign in with the administrator-provided initial password and may change it through Profile.
- Attendance is manual and saved to the shared backend. Each edit is also stored as a local draft, scoped to the API, teacher, subject, cycle and selected class date. Failed submissions keep their marks and roster for recovery after reopening; only a confirmed server save clears the draft. Reconnect and submit again to retry. Camera recognition entry points are hidden; the retained implementation is deferred.
- Profile includes developer contact information and email actions for bug reports and feature requests.

## Requirements and setup

Install Flutter with a Dart version compatible with `pubspec.yaml` (`^3.11.5`), the Android SDK and build tools, and a connected Android device or emulator. Start the sibling backend and database before running the app.

Copy [.env.example](.env.example) to a local `.env` and set `API_BASE_URL` to an HTTP or HTTPS API address reachable from the device. Include `/api` and omit a trailing slash. A physical phone needs a reachable LAN address or DNS name; `localhost` on the phone points to the phone. The Android emulator can usually reach the host through `10.0.2.2`. The `.env` file is bundled into the app, so keep backend secrets on the server and rebuild after changing the URL.

Use the **Run the app** section of [COMMANDS.md](docs/COMMANDS.md) to install dependencies and launch the app. Debug builds do not need production signing credentials. Authorized developers need the existing private release keystore and application ID configuration only for production APKs.

## Sessions and updates

The app stores its authentication token, user details, and preferences in SharedPreferences. It keeps a cached session during temporary network outages and clears it on logout or when the server rejects the token. It does not currently use a local database or secure-storage plugin. Attendance and profile changes still require the backend.

The website download button serves the highest-build versioned APK in its `public/apk` folder, falling back to the legacy `Attendify.apk` when no versioned APK exists. The release script can copy a verified APK into that folder with `-CopyToWebsite`. Android can install a newer release APK over an existing installation when the application ID and signing certificate remain the same and the version code increases. The release application ID is `com.attendify.mobile`; keep the existing release keystore backed up and unchanged. See [COMMANDS.md](docs/COMMANDS.md) for the release process and update checks.

## Project map

- `lib/main.dart` initializes the app, loads `.env`, and sets up navigation.
- `lib/core/` contains configuration such as the API base URL.
- `lib/services/` handles authentication and backend requests.
- `lib/models/` normalizes backend data.
- `lib/screens/` contains student and teacher flows.
- `lib/widgets/` contains shared UI elements.
- `android/` contains Android identity, signing, and manifest configuration.

The app uses Java/Kotlin target 17, Android Gradle Plugin 8.11.1, Kotlin 2.2.20, and Gradle 9.1.0. The CameraX override remains for the deferred recognition implementation. Platform scaffolds do not establish complete camera support on every target.

## Semester progression

Batches are assigned by the backend using programme and starting year; existing batch membership stays stable through semester upgrades. Cohort corrections, semester cycle selection, multiple teaching assistant assignments and upgrades are managed in the website admin console. The app consumes the same backend permissions: primary teachers and teaching assistants see subjects from the chosen even/odd cycle. Subjects and student status refresh when the app resumes.

After the final upgrade, students are marked **Passed**. Home and Reports display archived attendance totals per subject with a semester filter. Dated attendance remains during ordinary upgrades. It is deleted only after students pass, with semester totals preserved. Profile and sign-in remain available to passed students. Deploy the backend with the current migrations before distributing this client. Multiple assistants receive subject access through the existing teacher APIs; no mobile administration screens are required.

Run `flutter analyze` and `flutter test test/semester_history_test.dart` to check the history screen, filtering and error recovery. The complete suite also includes the existing splash-screen test.

Teachers can select a past date on the manual attendance screen to create or edit that class's marks. The selected date loads existing attendance and is sent with the save request. Student department and institution are managed by backend environment settings and displayed read-only in the profile.

Attendance date pickers show markers on dates with recorded classes, including zero-percent attendance. The same picker is used for marking/editing attendance and looking back through attendance. Teaching assistants use the same assigned-subject APIs and permissions as primary teachers. APK updates are managed manually by the project owner.

The manual date picker disables dates before the semester start month, and submission checks current semester rules before sending any marks. Earlier-cycle drafts are never applied to a new cohort. Run `flutter test test/manual_attendance_test.dart test/attendance_draft_test.dart` for date-boundary, draft recovery and responsive-layout regression checks.
