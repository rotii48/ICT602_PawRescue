import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'user_agent.dart' if (dart.library.io) 'user_agent_io.dart';

part 'connected.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_KEY');
  if (url.isEmpty || key.isEmpty) {
    runApp(const MyApp());
    return;
  }
  await Supabase.initialize(url: url, anonKey: key);
  runApp(const MyApp(connected: true));
}

const ink = Color(0xff292440);
const muted = Color(0xff605974);
const canvas = Color(0xfffbf9ff);
const violet = Color(0xff604993);
const lavender = Color(0xffeae0fb);
const mint = Color(0xffd9f1e5);
const peach = Color(0xffffe4d3);

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.connected = false});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(seedColor: violet).copyWith(
      primary: violet,
      onPrimary: Colors.white,
      surface: Colors.white,
      onSurface: ink,
      onSurfaceVariant: muted,
      secondaryContainer: lavender,
      onSecondaryContainer: ink,
    );
    return MaterialApp(
      title: 'Paw Rescue',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colors,
        scaffoldBackgroundColor: canvas,
        appBarTheme: const AppBarTheme(backgroundColor: canvas),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
          titleLarge: TextStyle(fontWeight: FontWeight.w800),
          bodyMedium: TextStyle(height: 1.45),
        ).apply(bodyColor: ink, displayColor: ink),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xffddd6ea)),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
      home: connected ? const SessionGate() : const WelcomeScreen(),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Center(child: Brand()),
          const SizedBox(height: 36),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 190,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [lavender, Color(0xfffce5ed)],
                      ),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: 38,
                          top: 37,
                          child: Mark(Icons.favorite_rounded, peach),
                        ),
                        Positioned(
                          right: 38,
                          bottom: 26,
                          child: Mark(Icons.location_on_rounded, mint),
                        ),
                        CircleAvatar(
                          radius: 53,
                          backgroundColor: Colors.white,
                          child: Icon(
                            Icons.pets_rounded,
                            color: violet,
                            size: 55,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Welcome to Paw Rescue',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Report animals in distress and follow nearby rescue cases.',
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const RescueHome(),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Explore the preview'),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Preview mode uses sample cases and saves drafts for this session.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class RescueHome extends StatefulWidget {
  const RescueHome({super.key});

  @override
  State<RescueHome> createState() => _RescueHomeState();
}

class _RescueHomeState extends State<RescueHome> {
  int screen = 0;
  String category = 'All';
  final drafts = <RescueCase>[];

  static const sampleCases = [
    RescueCase(
      'Cat',
      'Injured stray',
      'New',
      'A cat is limping near the park entrance.',
      Icons.healing_rounded,
      peach,
      Alignment(-0.45, -0.4),
    ),
    RescueCase(
      'Dog',
      'Lost pet',
      'Rescue in progress',
      'A dog with a blue collar was seen near the market.',
      Icons.search_rounded,
      lavender,
      Alignment(0.50, 0.25),
    ),
    RescueCase(
      'Bird',
      'Wildlife in distress',
      'Rescued',
      'A fledgling was collected by a wildlife volunteer.',
      Icons.eco_rounded,
      mint,
      Alignment(-0.30, 0.63),
    ),
  ];
  static const categories = [
    'Injured stray',
    'Abandoned pet',
    'Trapped animal',
    'Lost pet',
    'Suspected cruelty',
    'Wildlife in distress',
  ];

  void showCase(RescueCase item) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Mark(item.icon, item.color),
              const SizedBox(height: 12),
              Text(
                item.category,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                '${item.animal} · ${item.status}',
                style: const TextStyle(color: muted),
              ),
              const SizedBox(height: 12),
              Text(item.description),
              if (item.createdAt != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Draft created ${MaterialLocalizations.of(context).formatShortDate(item.createdAt!)} at ${TimeOfDay.fromDateTime(item.createdAt!).format(context)}',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget caseRow(RescueCase item) => Card(
    elevation: 0,
    color: Colors.white,
    margin: const EdgeInsets.only(bottom: 10),
    child: ListTile(
      leading: Mark(item.icon, item.color),
      title: Text(
        item.category,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text('${item.animal} · ${item.status}'),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => showCase(item),
    ),
  );

  Widget mapPanel(Iterable<RescueCase> cases) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Sample locations', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 230,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const CustomPaint(painter: MapSketch()),
              for (final item in cases)
                Align(
                  alignment: item.position,
                  child: Material(
                    color: item.color,
                    shape: const CircleBorder(
                      side: BorderSide(color: Colors.white, width: 2),
                    ),
                    elevation: 2,
                    child: IconButton(
                      icon: Icon(item.icon, color: ink),
                      tooltip: '${item.category}, ${item.status}',
                      onPressed: () => showCase(item),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget home() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: lavender,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Mark(Icons.pets_rounded, Colors.white),
            const SizedBox(height: 14),
            Text(
              'Welcome, guest',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 6),
            const Text(
              'See how Paw Rescue helps people flag cases and track rescue progress.',
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => setState(() => screen = 2),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Start a report'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      mapPanel(sampleCases),
      const SizedBox(height: 24),
      Text(
        'Recent sample cases',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 10),
      ...sampleCases.map(caseRow),
    ],
  );

  Widget map() {
    final visible = sampleCases.where(
      (item) => category == 'All' || item.category == category,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Rescue map', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        const Text('Select a marker or filter the sample cases by category.'),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 5,
          children: [
            for (final option in [
              'All',
              ...sampleCases.map((item) => item.category),
            ])
              ChoiceChip(
                label: Text(option),
                selected: category == option,
                onSelected: (_) => setState(() => category = option),
              ),
          ],
        ),
        const SizedBox(height: 18),
        mapPanel(visible),
        const SizedBox(height: 16),
        ...visible.map(caseRow),
      ],
    );
  }

  Widget profile() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Align(
        alignment: Alignment.centerLeft,
        child: Mark(Icons.person_rounded, lavender),
      ),
      const SizedBox(height: 12),
      Text('Guest profile', style: Theme.of(context).textTheme.headlineMedium),
      Text(
        '${drafts.length} ${drafts.length == 1 ? 'report draft' : 'report drafts'}',
      ),
      const SizedBox(height: 16),
      if (drafts.isEmpty) const Text('Draft reports will appear here.'),
      ...drafts.map(caseRow),
      const SizedBox(height: 18),
      const _AboutUsButton(),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Exit preview'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Brand(),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: Chip(label: Text('Preview')),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: IndexedStack(
              index: screen,
              children: [
                for (final page in [
                  home(),
                  map(),
                  ReportForm(
                    onSave: (report) {
                      setState(() {
                        drafts.insert(0, report);
                        screen = 3;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Report draft saved for this session.'),
                        ),
                      );
                    },
                  ),
                  profile(),
                ])
                  ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    children: [page],
                  ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: screen,
        onDestinationSelected: (index) => setState(() => screen = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline_rounded),
            selectedIcon: Icon(Icons.add_circle_rounded),
            label: 'Report',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class ReportForm extends StatefulWidget {
  const ReportForm({super.key, required this.onSave});

  final ValueChanged<RescueCase> onSave;

  @override
  State<ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<ReportForm> {
  final formKey = GlobalKey<FormState>();
  final description = TextEditingController();
  String? animal;
  String? category;

  @override
  void dispose() {
    description.dispose();
    super.dispose();
  }

  Widget picker(
    String label,
    List<String> options,
    ValueChanged<String?> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      decoration: InputDecoration(labelText: label),
      isExpanded: true,
      items: [
        for (final option in options)
          DropdownMenuItem(value: option, child: Text(option)),
      ],
      validator: (value) => value == null ? 'Choose an option' : null,
      onChanged: onChanged,
    );
  }

  void save() {
    if (!formKey.currentState!.validate()) return;
    final report = RescueCase(
      animal!,
      category!,
      'Draft',
      description.text.trim(),
      Icons.edit_note_rounded,
      lavender,
      Alignment.center,
      createdAt: DateTime.now(),
    );
    formKey.currentState!.reset();
    description.clear();
    widget.onSave(report);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Report an animal',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Create a draft with the animal type, case category, and what you observed.',
        ),
        const SizedBox(height: 20),
        picker('Animal type', [
          'Dog',
          'Cat',
          'Bird',
          'Wildlife',
          'Other',
        ], (value) => animal = value),
        const SizedBox(height: 14),
        picker(
          'Case category',
          _RescueHomeState.categories,
          (value) => category = value,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: description,
          maxLines: 4,
          maxLength: 1000,
          decoration: const InputDecoration(
            labelText: 'Description',
            alignLabelWithHint: true,
          ),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Describe what you observed'
              : null,
        ),
        const SizedBox(height: 10),
        const ListTile(
          leading: Icon(Icons.location_off_outlined, color: violet),
          title: Text('GPS and photo uploads require the connected app.'),
          contentPadding: EdgeInsets.zero,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: save,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Save draft'),
        ),
      ],
    ),
  );
}

class RescueCase {
  const RescueCase(
    this.animal,
    this.category,
    this.status,
    this.description,
    this.icon,
    this.color,
    this.position, {
    this.createdAt,
  });

  final String animal;
  final String category;
  final String status;
  final String description;
  final IconData icon;
  final Color color;
  final Alignment position;
  final DateTime? createdAt;
}

class Brand extends StatelessWidget {
  const Brand({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Mark(Icons.pets_rounded, lavender),
      SizedBox(width: 10),
      Text(
        'Paw Rescue',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink),
      ),
    ],
  );
}

class Mark extends StatelessWidget {
  const Mark(this.icon, this.color, {super.key});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Icon(icon, color: violet, size: 22),
  );
}

class _AboutUsButton extends StatelessWidget {
  const _AboutUsButton();

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
    ),
    icon: const Icon(Icons.info_outline_rounded),
    label: const Text('About Us'),
  );
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const repositoryUrl = 'https://github.com/rotii48/ICT602_PawRescue';
  static const _developers = [
    (
      name: 'NURIN IRDINA BINTI MOHAMAD FARIZAL',
      matric: '2024234118',
      photo: 'assets/developers/nurin.png',
    ),
    (
      name: 'SARAH NABILAH BINTI ABD WAHAB',
      matric: '2024651438',
      photo: 'assets/developers/sarah.png',
    ),
    (
      name: 'SYAIRA QISTINA BINTI HUSNI THAMRIN',
      matric: '2024410596',
      photo: 'assets/developers/syaira.png',
    ),
    (
      name: 'UMI KHADIJAH BINTI ABU MUSA',
      matric: '2024433286',
      photo: 'assets/developers/umi.jpg',
    ),
  ];

  Future<void> _openRepository(BuildContext context) async {
    bool opened;
    try {
      opened = await launchUrl(Uri.parse(repositoryUrl));
    } on Exception {
      opened = false;
    }
    if (!opened && context.mounted) {
      showMessage(context, 'Could not open GitHub. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('About Paw Rescue')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Card(
                color: const Color(0xfffff1ec),
                margin: EdgeInsets.zero,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 20, 14, 14),
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: const Color(0xfff4d8d6),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.pets_rounded,
                          size: 30,
                          color: Color(0xff844e5b),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Paw Rescue',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.favorite_border_rounded,
                                  size: 20,
                                  color: Color(0xff844e5b),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Our mission',
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Paw Rescue helps communities report stray or injured '
                              'animals, locate nearby cases on the map and follow '
                              'their rescue progress.',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                color: const Color(0xffe8efe4),
                margin: EdgeInsets.zero,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Meet our developers',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'ICT602 Mobile Technology group project',
                        style: TextStyle(color: muted),
                      ),
                      const SizedBox(height: 16),
                      for (final developer in _developers) ...[
                        if (developer != _developers.first)
                          const Divider(height: 24, color: Color(0xffcdd8cb)),
                        Row(
                          children: [
                            ClipOval(
                              child: Image.asset(
                                developer.photo,
                                width: 56,
                                height: 56,
                                fit: BoxFit.cover,
                                excludeFromSemantics: true,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    developer.name,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'No. Matrik: ${developer.matric}',
                                    style: const TextStyle(color: muted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                color: lavender,
                elevation: 0,
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  title: const Text('Project on GitHub'),
                  subtitle: const Text(repositoryUrl),
                  trailing: const Icon(Icons.open_in_new_rounded),
                  onTap: () => _openRepository(context),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                '© 2026 Paw Rescue project team.',
                style: TextStyle(color: muted),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class MapSketch extends CustomPainter {
  const MapSketch();

  @override
  void paint(Canvas draw, Size size) {
    final paint = Paint();
    draw.drawColor(const Color(0xffedf0e8), BlendMode.src);
    draw.save();
    draw.scale(size.width / 500, size.height / 230);
    paint.color = const Color(0xffcfe7d5);
    draw.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(24, 12, 130, 68),
        const Radius.circular(18),
      ),
      paint,
    );
    draw.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(340, 142, 129, 70),
        const Radius.circular(15),
      ),
      paint,
    );
    paint
      ..color = const Color(0xffcbe3ef)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 27;
    draw.drawPath(
      Path()
        ..moveTo(377, -15)
        ..cubicTo(330, 63, 472, 88, 460, 145)
        ..quadraticBezierTo(443, 196, 503, 234),
      paint,
    );
    paint
      ..color = Colors.white
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    draw.drawPath(
      Path()
        ..moveTo(-10, 128)
        ..cubicTo(142, 90, 262, 140, 511, 79),
      paint,
    );
    draw.drawPath(
      Path()
        ..moveTo(177, -12)
        ..quadraticBezierTo(172, 117, 221, 238),
      paint,
    );
    draw.drawPath(
      Path()
        ..moveTo(278, -10)
        ..quadraticBezierTo(332, 108, 295, 235),
      paint,
    );
    paint.strokeWidth = 5;
    draw.drawPath(
      Path()
        ..moveTo(-6, 53)
        ..lineTo(171, 77)
        ..lineTo(319, 62),
      paint,
    );
    draw.drawPath(
      Path()
        ..moveTo(-6, 187)
        ..quadraticBezierTo(173, 163, 427, 181),
      paint,
    );
    draw.restore();
  }

  @override
  bool shouldRepaint(MapSketch oldDelegate) => false;
}
