# Paw Rescue

A pastel Flutter prototype for the ICT602 Mobile Technology group project.

Run `flutter pub get` and `flutter run -d chrome` from this folder. Use an Android emulator or connected device to run the mobile target. Run `flutter test` to check the preview navigation and draft flow.

The preview includes sample case markers, category filters, case details and a report form. Guest drafts are stored in memory and cleared when the preview closes. The assignment's authentication, GPS, photo uploads, remote case storage, web admin interface, and final developer and website details still need integration.

## Connected Android app

The connected app uses Supabase Auth, Postgres, Realtime and a private Storage bucket.
The original preview opens when the app is started without a Supabase configuration.

1. Create one group-owned Supabase project. In the SQL Editor, run
   [supabase/paw_rescue.sql](supabase/paw_rescue.sql) once **before** registering users.
2. Copy the project URL and **publishable key** from Supabase. Use the same project
   for Flutter and the web admin. Keep service-role and secret keys out of both clients.
3. Start an Android emulator or connect an Android phone. Run these PowerShell commands
   in this directory. Use the Flutter SDK required by the project's pubspec.

   ```powershell
   $projectUrl = Read-Host "Supabase project URL"
   $publishableKey = Read-Host "Supabase publishable key"
   $developers = Read-Host "Developer names for the About page"
   flutter pub get
   flutter run "--dart-define=SUPABASE_URL=$projectUrl" "--dart-define=SUPABASE_KEY=$publishableKey" "--dart-define=PAW_RESCUE_DEVELOPERS=$developers"
   ```

4. Register a tester and an administrator using email, password, full name and
   username. Confirm both emails if email confirmation is enabled. In the SQL
   Editor, replace the example username below and promote only the intended account.
   Sign out and back in to reload the admin role.

   ```sql
   update public.profiles set is_admin = true where username = 'your_admin_username';
   ```

### Web teammate handoff

Use the same Supabase project and Auth login. The web admin queries `animal_cases`;
join `profiles(username)` through `reporter_id`. Reports contain
`animal_type`, `category`, `description`, `status`, `submitted_at`,
`latitude`, `longitude`, `user_agent` and `photo_path`. For an attached
photo, generate a short-lived signed URL using the authenticated client and
the private `case-photos` bucket. For a report with photo uploaded by the
admin, use the admin's own user ID as both the upload folder and reporter ID.
When permanently deleting a report, delete the row before removing its photo
from Storage. Never grant mobile or web users the ability to edit their own
admin role.

The web admin's UI must implement report search, animal type/category/date/status
filters, full case CRUD and shelter/rescue management as described in the assignment.
The mobile map subscribes to changes on the same `animal_cases` table. Mobile admins
can see case counts, review reports and evidence, and update case status.

### Verify before filming

- Sign in, check the real name and username, restart the app and confirm the session.
- Grant precise location, pan and zoom the map, and check that the blue GPS marker
  moves when the device location changes. On an emulator use Extended controls > Location.
- Submit a real report with a gallery photo. Confirm the details, GPS, submission
  timestamp and photo through a second device or the web admin.
- Change a case status in the web admin and confirm the map marker color and details
  update. Add and delete a case in the web admin and confirm it appears and disappears.
- Confirm a normal user cannot open the mobile admin dashboard or update case status.
- Open the About page and its website link, and confirm the actual group member
  names are shown.
