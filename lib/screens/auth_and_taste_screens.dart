import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/sync_and_io_service.dart';
import '../theme/matrix_theme.dart';

/// First-launch screen with 2 clear options: Sign In (Cloud Account) or Continue as Guest.
/// Guests can browse & play music, while creating/importing playlists requires Sign In.
class AuthGateScreen extends StatefulWidget {
  final MatrixSettings settings;
  final void Function({required bool isGuest, String? email, String? userId}) onComplete;

  const AuthGateScreen({
    super.key,
    required this.settings,
    required this.onComplete,
  });

  @override
  State<AuthGateScreen> createState() => _AuthGateScreenState();
}

class _AuthGateScreenState extends State<AuthGateScreen> {
  bool _showLoginForm = false;
  bool _isRegister = false;
  bool _busy = false;
  String? _error;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (pass.length < 4) {
      setState(() => _error = 'Enter a password (at least 4 characters).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final uid = await SyncAndIoService.loginWithBackend(
        backendUrl: widget.settings.backendUrl,
        email: email,
        password: pass,
        register: _isRegister,
      );
      if (!mounted) return;
      widget.onComplete(isGuest: false, email: email.toLowerCase(), userId: uid);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = MatrixTheme.accentOf(widget.settings);
    return Container(
      decoration: BoxDecoration(gradient: MatrixTheme.backgroundGradient(widget.settings)),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [accent.withOpacity(0.95), const Color(0xFF422C21)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withOpacity(0.32),
                          blurRadius: 30,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text(
                        'M',
                        style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'MATRIX',
                    style: TextStyle(
                      fontSize: 28,
                      letterSpacing: 6,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Ad-free online albums, local MP3 library,\nnative screen-off equalizer & cloud sync.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MatrixTheme.textMuted, height: 1.45),
                  ),
                  const SizedBox(height: 32),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: MatrixTheme.glassFill,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: MatrixTheme.glassBorder),
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          child: _showLoginForm
                              ? Column(
                                  key: const ValueKey('login'),
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        ChoiceChip(
                                          label: const Text('Sign In'),
                                          selected: !_isRegister,
                                          selectedColor: accent,
                                          labelStyle: TextStyle(color: !_isRegister ? Colors.black : Colors.white),
                                          onSelected: (_) => setState(() => _isRegister = false),
                                        ),
                                        const SizedBox(width: 8),
                                        ChoiceChip(
                                          label: const Text('Create Account'),
                                          selected: _isRegister,
                                          selectedColor: accent,
                                          labelStyle: TextStyle(color: _isRegister ? Colors.black : Colors.white),
                                          onSelected: (_) => setState(() => _isRegister = true),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'Use your email + a separate Matrix password (saved hashed in MongoDB).',
                                      style: TextStyle(fontSize: 12, color: MatrixTheme.textMuted),
                                    ),
                                    const SizedBox(height: 16),
                                    TextField(
                                      controller: _emailCtrl,
                                      keyboardType: TextInputType.emailAddress,
                                      decoration: InputDecoration(
                                        labelText: 'Email',
                                        filled: true,
                                        fillColor: Colors.black26,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(14),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: _passCtrl,
                                      obscureText: true,
                                      decoration: InputDecoration(
                                        labelText: 'Separate Matrix Password',
                                        filled: true,
                                        fillColor: Colors.black26,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(14),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                    if (_busy)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 10),
                                        child: Text(
                                          'Waking up cloud server (first login can take ~30–45s)...',
                                          style: TextStyle(color: MatrixTheme.textMuted, fontSize: 11),
                                        ),
                                      ),
                                    if (_error != null) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        _error!,
                                        style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                                      ),
                                    ],
                                    const SizedBox(height: 16),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: accent,
                                        foregroundColor: Colors.black,
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                      ),
                                      onPressed: _busy ? null : _submitLogin,
                                      child: _busy
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                            )
                                          : Text(_isRegister ? 'Create Account' : 'Sign In', style: const TextStyle(fontWeight: FontWeight.w800)),
                                    ),
                                    const SizedBox(height: 8),
                                    TextButton(
                                      onPressed: _busy ? null : () => setState(() => _showLoginForm = false),
                                      child: const Text('Back'),
                                    ),
                                  ],
                                )
                              : Column(
                                  key: const ValueKey('options'),
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: accent,
                                        foregroundColor: Colors.black,
                                        padding: const EdgeInsets.symmetric(vertical: 15),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                      ),
                                      onPressed: () => setState(() => _showLoginForm = true),
                                      icon: const Icon(Icons.person_rounded),
                                      label: const Text('Sign In / Log In', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                    ),
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        side: const BorderSide(color: MatrixTheme.glassBorder),
                                        padding: const EdgeInsets.symmetric(vertical: 15),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                      ),
                                      onPressed: () => widget.onComplete(isGuest: true),
                                      icon: const Icon(Icons.explore_outlined),
                                      label: const Text('Continue as Guest', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'Guest mode lets you browse, search & play songs. Sign in is required to create or import playlists.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 11, color: MatrixTheme.textMuted),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Multi-step Music Taste Intro:
/// Step 1: Pick multiple languages (Telugu, Tamil, Hindi, Malayalam, Kannada, English).
/// Step 2: Pick multiple Music Directors / Singers / Artists across those languages (+ custom add).
class TasteOnboardingScreen extends StatefulWidget {
  final MatrixSettings settings;
  final void Function(List<String> languages, List<String> artists) onSaved;

  const TasteOnboardingScreen({
    super.key,
    required this.settings,
    required this.onSaved,
  });

  @override
  State<TasteOnboardingScreen> createState() => _TasteOnboardingScreenState();
}

class _TasteOnboardingScreenState extends State<TasteOnboardingScreen> {
  int _step = 0;
  late Set<String> _langs;
  late Set<String> _artists;
  final _customArtistCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _langs = widget.settings.selectedLanguages.toSet();
    if (_langs.isEmpty) _langs.add('Telugu');
    _artists = widget.settings.selectedArtists.toSet();
  }

  @override
  void dispose() {
    _customArtistCtrl.dispose();
    super.dispose();
  }

  List<String> _availableArtists() {
    final seen = <String>{};
    final out = <String>[];
    for (final lang in _langs) {
      final list = MatrixTheme.artistsByLanguage[lang] ?? [];
      for (final a in list) {
        if (seen.add(a)) out.add(a);
      }
    }
    for (final a in _artists) {
      if (seen.add(a)) out.add(a);
    }
    return out;
  }

  void _addCustomArtist() {
    final name = _customArtistCtrl.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _artists.add(name);
      _customArtistCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = MatrixTheme.accentOf(widget.settings);
    final pool = _availableArtists();

    return Container(
      decoration: BoxDecoration(gradient: MatrixTheme.backgroundGradient(widget.settings)),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(_step == 0 ? 'Step 1 of 2 • Languages' : 'Step 2 of 2 • Artists & Directors'),
          actions: [
            if (_step == 1)
              TextButton(
                onPressed: () => setState(() => _step = 0),
                child: const Text('Languages'),
              ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: _step == 0
                  ? Column(
                      key: const ValueKey('langs'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Which languages\ndo you vibe to?',
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.15),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Pick as many as you want. Example: Telugu + Tamil gives you releases from both.',
                          style: TextStyle(color: MatrixTheme.textMuted),
                        ),
                        const SizedBox(height: 24),
                        Expanded(
                          child: GridView.builder(
                            itemCount: MatrixTheme.languages.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 2.1,
                            ),
                            itemBuilder: (_, i) {
                              final l = MatrixTheme.languages[i];
                              final selected = _langs.contains(l);
                              return GestureDetector(
                                onTap: () {
                                  setState(() {
                                    if (selected && _langs.length > 1) {
                                      _langs.remove(l);
                                    } else {
                                      _langs.add(l);
                                    }
                                  });
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  decoration: BoxDecoration(
                                    color: selected ? accent : MatrixTheme.glassFill,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: selected ? accent : MatrixTheme.glassBorder,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      l,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: selected ? Colors.black : Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                            ),
                            onPressed: () => setState(() => _step = 1),
                            child: Text('Next (${_langs.length} selected)', style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      key: const ValueKey('artists'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Pick your favourite\nDirectors & Artists',
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.15),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Home will show their releases in ${_langs.join(', ')} — newest first.',
                          style: const TextStyle(color: MatrixTheme.textMuted),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _customArtistCtrl,
                                onSubmitted: (_) => _addCustomArtist(),
                                decoration: InputDecoration(
                                  hintText: 'Add any artist / composer...',
                                  filled: true,
                                  fillColor: MatrixTheme.glassFill,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              style: IconButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.black),
                              onPressed: _addCustomArtist,
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Expanded(
                          child: SingleChildScrollView(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 10,
                              children: pool.map((a) {
                                final active = _artists.contains(a);
                                return FilterChip(
                                  label: Text(a),
                                  selected: active,
                                  selectedColor: accent,
                                  backgroundColor: MatrixTheme.glassFill,
                                  checkmarkColor: Colors.black,
                                  labelStyle: TextStyle(
                                    color: active ? Colors.black : Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  onSelected: (v) {
                                    setState(() {
                                      if (v) {
                                        _artists.add(a);
                                      } else {
                                        _artists.remove(a);
                                      }
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                            ),
                            onPressed: () => widget.onSaved(_langs.toList(), _artists.toList()),
                            child: Text(
                              _artists.isEmpty ? 'Start Listening' : 'Build My Home Feed (${_artists.length})',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
