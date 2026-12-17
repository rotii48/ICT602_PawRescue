# Paw Rescue

A pastel Flutter application for the ICT602 Mobile Technology group project. Paw Rescue helps users report animals in distress and follow rescue cases.

## Setup

Install Flutter and Android Studio (for Android), then open the project folder and run `flutter pub get`.

## Connected mobile app (Windows)

Start an Android emulator or connect an Android device. Double-click `run_pawrescue.bat` in the project root, or run `.\run_pawrescue.bat` in the VS Code PowerShell terminal. Select the Android device if prompted. The launcher supplies the existing Supabase public configuration. For Chrome, run `.\run_pawrescue.bat -d chrome`.

The connected app supports authentication, GPS, photo uploads and remote rescue cases. Location preview and online drafts are additions pending integration testing.

## Preview mode

Run `flutter run -d chrome` without Supabase defines, or `flutter run` and select an Android device. Preview mode uses sample cases and session-only guest drafts.

## Admin website

With Node.js installed, open a terminal in `admin_web` and run `npx.cmd serve .` on Windows. Open the local URL printed by the terminal (typically http://localhost:3000). Sign in with an authorized admin account.

## Database additions

An authorized Supabase project member must review and execute `supabase/shelters.sql` and `supabase/report_drafts.sql` in the existing project before testing the new features. Do not rerun the original schema merely to install these additions. Keep RLS enabled; never put a service-role or secret key in client code.

## Testing

Run `flutter analyze` and `flutter test` from the project root. Test connected login, location preview and submission, draft save/reopen/edit/delete, and admin shelter CRUD. Confirm user isolation and use agreed test data. The new integrations and launcher still require group verification.
