part of 'main.dart';

SupabaseClient get backend => Supabase.instance.client;

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

const animalTypes = ['Dog', 'Cat', 'Bird', 'Wildlife', 'Other'];
const caseStatuses = ['New', 'Rescue in progress', 'Rescued'];

class SessionGate extends StatelessWidget {
  const SessionGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: backend.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = backend.auth.currentUser;
        if (user == null) return const AccountScreen();
        return ConnectedHome(key: ValueKey(user.id), user: user);
      },
    );
  }
}

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  final username = TextEditingController();
  bool registering = false;
  bool busy = false;

  @override
  void dispose() {
    for (final controller in [email, password, name, username]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      if (registering) {
        final response = await backend.auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {
            'full_name': name.text.trim(),
            'username': username.text.trim().toLowerCase(),
          },
        );
        if (response.session == null && mounted) {
          setState(() => registering = false);
          showMessage(context, 'Confirm your account by email, then sign in.');
        }
      } else {
        await backend.auth.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        final message = error.message.contains('Database error saving new user')
            ? 'Could not register. Try a different username.'
            : error.message;
        showMessage(context, message);
      }
    } catch (_) {
      if (mounted) showMessage(context, 'Could not connect. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Brand()),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                registering ? 'Create an account' : 'Sign in to Paw Rescue',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              if (registering) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  maxLength: 100,
                  validator: (value) => value!.trim().isEmpty ? 'Enter your full name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: username,
                  decoration: const InputDecoration(labelText: 'Username'),
                  validator: (value) => RegExp(r'^[a-zA-Z0-9_]{3,30}$').hasMatch(value!.trim())
                      ? null : 'Use 3–30 letters, numbers or underscores',
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: email,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                validator: (value) => value!.trim().contains('@') ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: password,
                decoration: const InputDecoration(labelText: 'Password'),
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                validator: (value) => value!.length >= 6 ? null : 'Enter at least 6 characters',
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy ? null : submit,
                child: Text(busy ? 'Please wait…' : registering ? 'Register' : 'Sign in'),
              ),
              TextButton(
                onPressed: busy ? null : () => setState(() => registering = !registering),
                child: Text(registering ? 'Already registered? Sign in' : 'Create an account'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ConnectedHome extends StatefulWidget {
  const ConnectedHome({super.key, required this.user});

  final User user;

  @override
  State<ConnectedHome> createState() => _ConnectedHomeState();
}

class _ConnectedHomeState extends State<ConnectedHome> {
  int screen = 0;
  String category = 'All';
  Position? position;
  String? locationError;
  bool findingLocation = false;
  StreamSubscription<Position>? locationUpdates;
  late Future<Map<String, dynamic>> profile;
  late Stream<List<Map<String, dynamic>>> cases;

  Future<Map<String, dynamic>> loadProfile() =>
      backend.from('profiles').select().eq('id', widget.user.id).single();

  Stream<List<Map<String, dynamic>>> loadCases() => backend
      .from('animal_cases')
      .stream(primaryKey: ['id'])
      .order('submitted_at', ascending: false);

  @override
  void initState() {
    super.initState();
    profile = loadProfile();
    cases = loadCases();
    startLocation();
  }

  Future<void> startLocation() async {
    if (findingLocation) return;
    setState(() {
      findingLocation = true;
      locationError = null;
    });
    try {
      await locationUpdates?.cancel();
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('Turn on location services and try again.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        throw StateError('Allow location access in your phone settings, then retry.');
      }
      if (permission == LocationPermission.denied) {
        throw StateError('Allow location access to show GPS and submit reports.');
      }
      final fix = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      setState(() => position = fix);
      locationUpdates = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).listen(
        (fix) {
          if (mounted) setState(() {
            position = fix;
            locationError = null;
          });
        },
        onError: (Object error) {
          if (mounted) setState(() {
            position = null;
            locationError = 'Location updates stopped. Try again.';
          });
        },
      );
    } on StateError catch (error) {
      if (mounted) setState(() => locationError = error.message);
    } catch (_) {
      if (mounted) setState(() => locationError = 'Could not get a GPS fix. Try again.');
    } finally {
      if (mounted) setState(() => findingLocation = false);
    }
  }

  @override
  void dispose() {
    locationUpdates?.cancel();
    super.dispose();
  }

  void openCase(Map<String, dynamic> report) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CaseDetails(report: report),
    ));
  }

  Future<void> signOut() async {
    try {
      await backend.auth.signOut();
    } catch (_) {
      if (mounted) showMessage(context, 'Could not sign out. Please try again.');
    }
  }

  Widget mapView(List<Map<String, dynamic>> reports) => CaseMap(
    position: position,
    reports: reports,
    onCase: openCase,
  );

  Widget caseList(Iterable<Map<String, dynamic>> reports) => Column(
    children: [
      for (final report in reports)
        ListTile(
          leading: Icon(caseIcon(report['category']), color: caseColor(report['status'])),
          title: Text(report['category'] as String),
          subtitle: Text("${report['animal_type']} · ${report['status']}"),
          onTap: () => openCase(report),
        ),
    ],
  );

  Widget page(Map<String, dynamic> account, List<Map<String, dynamic>> reports) {
    final visible = reports.where((report) =>
        category == 'All' || report['category'] == category).toList();
    switch (screen) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Welcome, ${account['full_name']}',
              style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 10),
            if (position case final fix?)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: lavender.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.my_location_rounded, size: 15, color: violet),
                    const SizedBox(width: 6),
                    Text(
                      '${fix.latitude.toStringAsFixed(5)}, ${fix.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: violet,
                      ),
                    ),
                  ],
                ),
              ),
            if (findingLocation) const LinearProgressIndicator(),
            if (locationError case final error?)
              ListTile(title: Text(error), trailing: TextButton(
                onPressed: startLocation, child: const Text('Retry'))),
            const SizedBox(height: 14),
            mapView(reports),
            const SizedBox(height: 16),
            Text('Recent cases', style: Theme.of(context).textTheme.titleLarge),
            if (reports.isEmpty) const Text('No animal cases yet.'),
            caseList(reports.take(5)),
          ],
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Rescue map', style: Theme.of(context).textTheme.headlineMedium),
          
              SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final option in ['All', ..._RescueHomeState.categories])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(option),
                        selected: category == option,
                        onSelected: (_) => setState(() => category = option),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            mapView(visible),
            caseList(visible),
          ],
        );
      case 2:
        return ReportSubmission(
          user: widget.user,
          onSubmitted: () => setState(() => screen = 1),
        );
      default:
        final mine = reports.where((report) => report['reporter_id'] == widget.user.id).toList();
        final fullName = (account['full_name'] as String? ?? '').trim();
        final initial = fullName.isNotEmpty ? fullName[0].toUpperCase() : 'P';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Profile', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 16),

            // User Header Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xffece6f5)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: lavender,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: violet,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: lavender.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '@${account['username']}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: violet,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Side-by-Side Stat Cards
            Row(
              children: [
                Expanded(
                  child: _ProfileStatCard(
                    icon: Icons.assignment_outlined,
                    iconBg: lavender,
                    value: '${mine.length}',
                    label: 'Reports submitted',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ProfileStatCard(
                    icon: Icons.favorite_rounded,
                    iconBg: mint,
                    value: '${mine.where((r) => r['status'] == 'Rescued').length}',
                    label: 'Cases rescued',
                  ),
                ),
              ],
            ),

            if (mine.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('My reports', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              caseList(mine),
            ],

            const SizedBox(height: 24),
            const _AboutUsButton(),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: signOut,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                side: const BorderSide(color: Color(0xffddd6ea)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sign out'),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: profile,
    builder: (context, account) => Scaffold(
      appBar: AppBar(
        title: const Brand(),
        actions: [
          if (account.data?['is_admin'] == true)
            IconButton(
              tooltip: 'Admin dashboard',
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AdminDashboard(cases: loadCases()),
              )),
            ),
          IconButton(
            tooltip: 'Refresh reports',
            onPressed: () => setState(() => cases = loadCases()),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: account.hasError
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Could not load your profile.'),
                    TextButton(onPressed: () => setState(() => profile = loadProfile()),
                      child: const Text('Retry')),
                    TextButton(onPressed: signOut, child: const Text('Sign out')),
                  ])
                : !account.hasData
                ? const CircularProgressIndicator()
                : StreamBuilder<List<Map<String, dynamic>>>(
                    stream: cases,
                    builder: (context, snapshot) => ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        if (snapshot.hasError) const Text('Could not load cases. Tap refresh to retry.'),
                        if (!snapshot.hasData && !snapshot.hasError) const LinearProgressIndicator(),
                        page(account.data!, snapshot.data ?? []),
                      ],
                    ),
                  ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: screen,
        onDestinationSelected: (value) => setState(() => screen = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Map'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'Report'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    ),
  );
}

IconData caseIcon(Object? category) => switch (category) {
  'Injured stray' => Icons.healing,
  'Abandoned pet' => Icons.pets,
  'Trapped animal' => Icons.report_problem_outlined,
  'Lost pet' => Icons.search,
  'Suspected cruelty' => Icons.warning_amber,
  'Wildlife in distress' => Icons.eco,
  _ => Icons.place,
};

Color caseColor(Object? status) => switch (status) {
  'Rescued' => const Color(0xff137552),
  'Rescue in progress' => const Color(0xff965300),
  _ => violet,
};

class CaseMap extends StatelessWidget {
  const CaseMap({super.key, required this.position, required this.reports, required this.onCase});

  final Position? position;
  final List<Map<String, dynamic>> reports;
  final ValueChanged<Map<String, dynamic>> onCase;

  @override
  Widget build(BuildContext context) {
    final fix = position;
    final userPoint = fix == null ? null : LatLng(fix.latitude, fix.longitude);
    return Column(
      children: [
        Wrap(
          spacing: 10,
          children: [
            for (final status in caseStatuses)
              Chip(
                avatar: Icon(Icons.circle, size: 12, color: caseColor(status)),
                label: Text(status),
              ),
          ],
        ),
        SizedBox(
          height: 300,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: FlutterMap(
              key: ValueKey(userPoint != null),
              options: MapOptions(
                initialCenter: userPoint ?? const LatLng(2.2275, 102.4319),
                initialZoom: 13,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'my.edu.uitm.pawrescue.rotii48',
                ),
                MarkerLayer(markers: [
                  for (final report in reports)
                    Marker(
                      point: LatLng(
                        (report['latitude'] as num).toDouble(),
                        (report['longitude'] as num).toDouble(),
                      ),
                      width: 50,
                      height: 50,
                      child: IconButton.filled(
                        tooltip: "${report['category']} · ${report['status']}",
                        style: IconButton.styleFrom(backgroundColor: caseColor(report['status'])),
                        icon: Icon(caseIcon(report['category']), size: 20),
                        onPressed: () => onCase(report),
                      ),
                    ),
                  if (userPoint != null)
                    Marker(
                      point: userPoint,
                      child: const Tooltip(
                        message: 'Your location',
                        child: Icon(Icons.my_location, color: Colors.blue),
                      ),
                    ),
                ]),
              ],
            ),
          ),
        ),
        TextButton(
          onPressed: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
          child: const Text('© OpenStreetMap contributors'),
        ),
      ],
    );
  }
}

class ReportSubmission extends StatefulWidget {
  const ReportSubmission({super.key, required this.user, required this.onSubmitted});

  final User user;
  final VoidCallback onSubmitted;

  @override
  State<ReportSubmission> createState() => _ReportSubmissionState();
}

class _ReportSubmissionState extends State<ReportSubmission> {
  final form = GlobalKey<FormState>();
  final description = TextEditingController();
  String? animal;
  String? category;
  Uint8List? photo;
  String? photoType;
  String? photoExtension;
  bool busy = false;
  bool picking = false;
  LatLng? previewPosition;
  String? draftId;
  int formVersion = 0;
  bool get locked => busy || picking || locating;
  bool locating = false;
  String? locationError;

  @override
  void dispose() {
    description.dispose();
    super.dispose();
  }

  Future<void> getPreviewLocation() async {
    if (busy || locating) return;
    setState(() {
      locating = true;
      locationError = null;
      previewPosition = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('Turn on location services and try again.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        throw StateError('Allow location access in your phone settings.');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (mounted) setState(() => previewPosition = LatLng(position.latitude, position.longitude));
    } catch (error) {
      if (mounted) setState(() {
        locationError = error is StateError
            ? error.message
            : 'Unable to retrieve GPS location.';
      });
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> choosePhoto() async {
    setState(() => picking = true);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (image == null || !mounted) return;
      final extension = image.name.split('.').last.toLowerCase();
      final type = switch (extension) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        'heic' => 'image/heic',
        'heif' => 'image/heif',
        _ => null,
      };
      if (type == null || await image.length() > 8388608) {
        if (mounted) showMessage(context, 'Choose a supported image under 8 MB.');
        return;
      }
      final bytes = await image.readAsBytes();
      if (mounted) setState(() {
        photo = bytes;
        photoType = type;
        photoExtension = extension;
      });
    } catch (_) {
      if (mounted) showMessage(context, 'Could not open this photo.');
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> submit() async {
    if (locked || !form.currentState!.validate()) return;
    setState(() => busy = true);
    String? uploadedPath;
    final evidence = backend.storage.from('case-photos');
    try {
      final fix = previewPosition;
      if (fix == null) throw StateError('Get your location before submitting.');
      if (photo case final bytes?) {
        final random = Random.secure();
        final suffix = List.generate(16, (_) => random.nextInt(256)
            .toRadixString(16).padLeft(2, '0')).join();
        final path = '${widget.user.id}/$suffix.$photoExtension';
        await evidence.uploadBinary(
          path, bytes, fileOptions: FileOptions(contentType: photoType),
        );
        uploadedPath = path;
      }
      await backend.from('animal_cases').insert({
        'animal_type': animal,
        'category': category,
        'description': description.text.trim(),
        'latitude': fix.latitude,
        'longitude': fix.longitude,
        'photo_path': uploadedPath,
        'user_agent': pawRescueUserAgent,
      });
      // A successful report must not be rolled back if draft cleanup fails.
      uploadedPath = null;
      var cleanupFailed = false;
      if (draftId != null) {
        try {
          await backend.from('report_drafts').delete()
              .eq('id', draftId!).eq('user_id', widget.user.id).select('id').single();
        } catch (_) { cleanupFailed = true; }
      }
      if (mounted) {
        showMessage(context, cleanupFailed
            ? 'Report submitted. Delete the old draft manually.'
            : 'Report submitted to Paw Rescue.');
        widget.onSubmitted();
      }
    } catch (error) {
      if (uploadedPath != null) {
        try {
          await evidence.remove([uploadedPath]);
        } catch (cleanupError) {
          debugPrint('Could not remove unattached report photo: $cleanupError');
        }
      }
      if (mounted) showMessage(
        context,
        error is StateError ? error.message : 'Could not submit. Check GPS and your connection, then retry.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveDraft() async {
    if (locked) return;
    setState(() => busy = true);
    try {
      final values = <String, dynamic>{
        'user_id': widget.user.id,
        'animal_type': animal,
        'category': category,
        'description': description.text.trim(),
        'latitude': previewPosition?.latitude,
        'longitude': previewPosition?.longitude,
        'photo_hex': photo?.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
        'photo_type': photo == null ? null : photoType,
        'photo_extension': photo == null ? null : photoExtension,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      final id = draftId;
      final row = id == null
          ? await backend.from('report_drafts').insert(values).select('id').single()
          : await backend.from('report_drafts').update(values)
              .eq('id', id).eq('user_id', widget.user.id).select('id').single();
      if (mounted) {
        setState(() => draftId = row['id'] as String);
        showMessage(context, 'Draft saved online.');
      }
    } catch (error) {
      debugPrint('Draft save failed: $error');
      if (mounted) showMessage(context, 'Could not save draft. Check connection and database setup.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void newDraft() {
    setState(() {
      draftId = null;
      animal = null;
      category = null;
      description.clear();
      photo = null;
      photoType = null;
      photoExtension = null;
      previewPosition = null;
      locationError = null;
      formVersion++;
    });
  }

  Future<void> openDrafts() async {
    if (locked) return;
    setState(() => busy = true);
    try {
      final rows = await backend.from('report_drafts')
          .select('id,animal_type,category,description,updated_at')
          .eq('user_id', widget.user.id).order('updated_at', ascending: false);
      if (!mounted) return;
      final choice = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Saved drafts'),
          content: SizedBox(width: 400, child: rows.isEmpty
              ? const Text('No online drafts yet.')
              : ListView(shrinkWrap: true, children: [
                  for (final row in rows) ListTile(
                    title: Text('${row['animal_type'] ?? 'Unfinished'} · ${row['category'] ?? 'No category'}'),
                    subtitle: Text(row['description'] as String? ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(dialogContext, {'id': row['id'], 'delete': false}),
                    trailing: IconButton(icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete draft',
                      onPressed: () => Navigator.pop(dialogContext, {'id': row['id'], 'delete': true})),
                  ),
                ])),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
        ),
      );
      if (choice == null || !mounted) return;
      final deleting = choice['delete'] == true;
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: Text(deleting ? 'Delete this draft?' : 'Open saved draft?'),
        content: Text(deleting ? 'This permanently deletes the saved draft.' : 'Unsaved changes in the current form will be replaced.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(deleting ? 'Delete' : 'Open'))],
      ));
      if (confirmed != true || !mounted) return;
      final id = choice['id'] as String;
      if (deleting) {
        await backend.from('report_drafts').delete().eq('id', id)
            .eq('user_id', widget.user.id).select('id').single();
        if (mounted) {
          if (draftId == id) setState(() => draftId = null);
          showMessage(context, 'Draft deleted.');
        }
        return;
      }
      final row = await backend.from('report_drafts').select().eq('id', id)
          .eq('user_id', widget.user.id).single();
      final hex = row['photo_hex'] as String?;
      final bytes = hex == null ? null : Uint8List.fromList([
        for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16),
      ]);
      if (!mounted) return;
      setState(() {
        draftId = id;
        animal = row['animal_type'] as String?;
        category = row['category'] as String?;
        description.text = row['description'] as String? ?? '';
        photo = bytes;
        photoType = row['photo_type'] as String?;
        photoExtension = row['photo_extension'] as String?;
        previewPosition = row['latitude'] == null || row['longitude'] == null ? null
            : LatLng((row['latitude'] as num).toDouble(), (row['longitude'] as num).toDouble());
        locationError = null;
        formVersion++;
      });
    } catch (error) {
      debugPrint('Draft operation failed: $error');
      if (mounted) showMessage(context, 'Could not access online drafts.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget dropdown(String label, List<String> options, ValueChanged<String?> changed) =>
      DropdownButtonFormField<String>(
        key: ValueKey('$label-$formVersion'),
        initialValue: label == 'Animal type' ? animal : category,
        decoration: InputDecoration(labelText: label),
        items: [for (final option in options) DropdownMenuItem(value: option, child: Text(option))],
        onChanged: locked ? null : changed,
        validator: (value) => value == null ? 'Choose an option' : null,
      );

  @override
  Widget build(BuildContext context) => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Report an animal', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: locked ? null : openDrafts,
          icon: const Icon(Icons.folder_open), label: const Text('Saved drafts')),
        if (draftId != null) const Text('Editing saved draft'),
        const SizedBox(height: 12),
        dropdown('Animal type', animalTypes, (value) => animal = value),
        const SizedBox(height: 12),
        dropdown('Case category', _RescueHomeState.categories, (value) => category = value),
        const SizedBox(height: 12),
        TextFormField(
          controller: description,
          enabled: !locked,
          maxLength: 1000,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Description'),
          validator: (value) => value!.trim().isEmpty ? 'Describe what you observed' : null,
        ),
        if (photo case final bytes?)
          Image.memory(bytes, height: 180, fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text('Photo selected')),
        OutlinedButton.icon(
          onPressed: locked ? null : choosePhoto,
          icon: const Icon(Icons.photo_outlined),
          label: Text(photo == null ? 'Choose supporting photo' : 'Replace photo'),
        ),
        if (photo != null)
          TextButton(onPressed: locked ? null : () => setState(() => photo = null),
            child: const Text('Remove photo')),
        
        const SizedBox(height: 16),

        Text(
          'Location Preview',
          style: Theme.of(context).textTheme.titleLarge,
        ),

        const SizedBox(height: 8),

        OutlinedButton.icon(
          onPressed: locked ? null : getPreviewLocation,
          icon: const Icon(Icons.my_location),
          label: Text(
            locating
                ? 'Getting location...'
                : previewPosition == null
                    ? 'Get Current Location'
                    : 'Refresh Location',
          ),
        ),

        if (locating)
          const LinearProgressIndicator(),

        if (locationError != null)
          Text(
            locationError!,
            style: const TextStyle(color: Colors.red),
          ),

        if (previewPosition != null) ...[
          const SizedBox(height: 8),

          Text(
            'Latitude: ${previewPosition!.latitude.toStringAsFixed(6)}',
          ),

          Text(
            'Longitude: ${previewPosition!.longitude.toStringAsFixed(6)}',
          ),

          const SizedBox(height: 8),

          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 220,
              child: FlutterMap(
                key: ValueKey(
                  '${previewPosition!.latitude},${previewPosition!.longitude}',
                ),
                options: MapOptions(
                  initialCenter: LatLng(
                    previewPosition!.latitude,
                    previewPosition!.longitude,
                  ),
                  initialZoom: 16,
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'my.edu.uitm.pawrescue.rotii48',
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(
                          previewPosition!.latitude,
                          previewPosition!.longitude,
                        ),
                        width: 50,
                        height: 50,
                        child: const Icon(
                          Icons.location_pin,
                          color: Colors.red,
                          size: 45,
                        ),
                      ),
                    ],
                  ),
                  const Align(
                    alignment: Alignment.bottomRight,
                    child: ColoredBox(
                      color: Colors.white,
                      child: Text(
                        '© OpenStreetMap contributors',
                        style: TextStyle(fontSize: 10),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 8),

          const Text(
            'Check your location before submitting the report.',
          ),
        ],

        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: locked ? null : saveDraft,
          icon: const Icon(Icons.save_outlined), label: const Text('Save draft online')),
        TextButton(onPressed: locked ? null : () async {
          final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('Start a new draft?'),
            content: const Text('Unsaved changes will be cleared. Saved drafts remain online.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start new'))],
          ));
          if (mounted && confirmed == true) newDraft();
        }, child: const Text('Start new draft')),
        FilledButton(
          onPressed: locked || previewPosition == null ? null : submit,
          child: Text(busy ? 'Please wait…' : 'Submit report'),
        ),
      ],
    ),
  );
}

String reportDate(BuildContext context, Map<String, dynamic> report) {
  final date = DateTime.parse(report['submitted_at'] as String).toLocal();
  return '${MaterialLocalizations.of(context).formatShortDate(date)} '
      '${TimeOfDay.fromDateTime(date).format(context)}';
}

class CaseDetails extends StatefulWidget {
  const CaseDetails({super.key, required this.report, this.admin = false});

  final Map<String, dynamic> report;
  final bool admin;

  @override
  State<CaseDetails> createState() => _CaseDetailsState();
}

class _CaseDetailsState extends State<CaseDetails> {
  late String status = widget.report['status'] as String;
  late Future<String>? photoUrl = widget.report['photo_path'] == null
      ? null : backend.storage.from('case-photos')
          .createSignedUrl(widget.report['photo_path'] as String, 300);
  late final Future<Map<String, dynamic>>? reporter = widget.admin
      ? backend.from('profiles').select('username')
          .eq('id', widget.report['reporter_id'] as String).single()
      : null;
  bool saving = false;

  Future<void> updateStatus() async {
    setState(() => saving = true);
    try {
      await backend.from('animal_cases').update({'status': status})
          .eq('id', widget.report['id'] as String).select('id').single();
      if (mounted) {
        showMessage(context, 'Case status updated.');
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) showMessage(context, 'Could not update the status.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    return Scaffold(
      appBar: AppBar(title: const Text('Paw Rescue · Case details')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text("${report['animal_type']} · ${report['category']}",
            style: Theme.of(context).textTheme.titleLarge),
          Text('Status: ${report['status']}'),
          Text('Submitted: ${reportDate(context, report)}'),
          Text('GPS: ${report['latitude']}, ${report['longitude']}'),
          const SizedBox(height: 12),
          Text(report['description'] as String),
          if (photoUrl != null)
            FutureBuilder<String>(
              future: photoUrl,
              builder: (context, snapshot) {
                if (snapshot.hasError) return const Text('Could not load the photo.');
                if (!snapshot.hasData) return const LinearProgressIndicator();
                return Image.network(snapshot.data!, errorBuilder: (_, _, _) =>
                    const Text('Could not display the photo.'));
              },
            ),
          if (widget.admin) ...[
            const SizedBox(height: 16),
            FutureBuilder<Map<String, dynamic>>(
              future: reporter,
              builder: (context, snapshot) => Text(
                'Reported by: ${snapshot.data?['username'] ?? 'Unavailable'}',
              ),
            ),
            Text('User agent: ${report['user_agent']}'),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: status,
              decoration: const InputDecoration(labelText: 'Change case status'),
              items: [for (final value in caseStatuses)
                DropdownMenuItem(value: value, child: Text(value))],
              onChanged: saving ? null : (value) => setState(() => status = value!),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: saving || status == report['status'] ? null : updateStatus,
              child: const Text('Save status'),
            ),
          ],
        ],
      ),
    );
  }
}

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key, required this.cases});

  final Stream<List<Map<String, dynamic>>> cases;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Paw Rescue · Admin')),
    body: StreamBuilder<List<Map<String, dynamic>>>(
      stream: cases,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text('Could not load reports.'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final reports = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Case overview', style: Theme.of(context).textTheme.headlineMedium),
            Wrap(
              spacing: 8,
              children: [
                Chip(label: Text('Total: ${reports.length}')),
                for (final status in caseStatuses)
                  Chip(label: Text('$status: ${reports.where((r) => r['status'] == status).length}')),
              ],
            ),
            if (reports.isEmpty) const Text('No reports yet.'),
            for (final report in reports)
              ListTile(
                leading: Icon(caseIcon(report['category']), color: caseColor(report['status'])),
                title: Text("${report['animal_type']} · ${report['category']}"),
                subtitle: Text("${report['status']} · ${reportDate(context, report)}"),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => CaseDetails(report: report, admin: true),
                )),
              ),
          ],
        );
      },
    ),
  );
}

class _ProfileStatCard extends StatelessWidget {
  const _ProfileStatCard({
    required this.icon,
    required this.iconBg,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconBg;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xffece6f5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Mark(icon, iconBg),
          const SizedBox(height: 14),
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}
