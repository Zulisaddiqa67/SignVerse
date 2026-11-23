import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class AvatarScreen extends StatelessWidget {
  const AvatarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: '3D Sign Avatar',
      subtitle: 'Select a phrase and control playback.',
      children: [
        const AvatarPlaceholder(),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.avatarPhraseSelection),
          child: const Text('Choose phrase'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.push(RouteNames.avatarSettings),
          child: const Text('Avatar settings'),
        ),
      ],
    );
  }
}

class AvatarPhraseSelectionScreen extends StatelessWidget {
  const AvatarPhraseSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const phrases = ['Hello', 'Thank you', 'I need help', 'Please wait'];
    return SecondaryPage(
      title: 'Select Phrase',
      children: phrases
          .map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton(
                onPressed: () =>
                    context.push(RouteNames.avatarPlayback, extra: p),
                child: Text(p),
              ),
            ),
          )
          .toList(),
    );
  }
}

class AvatarPlaybackScreen extends StatefulWidget {
  const AvatarPlaybackScreen({super.key, required this.phrase});

  final String phrase;

  @override
  State<AvatarPlaybackScreen> createState() => _AvatarPlaybackScreenState();
}

class _AvatarPlaybackScreenState extends State<AvatarPlaybackScreen> {
  bool _playing = false;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Avatar Playback',
      children: [
        AvatarPlaceholder(phrase: widget.phrase),
        const SizedBox(height: 16),
        Text('Status: ${_playing ? 'Playing (demo)' : 'Stopped'}'),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ElevatedButton(
              onPressed: () => setState(() => _playing = true),
              child: const Text('Play'),
            ),
            OutlinedButton(
              onPressed: () => setState(() => _playing = false),
              child: const Text('Pause'),
            ),
            OutlinedButton(
              onPressed: () => setState(() => _playing = true),
              child: const Text('Replay'),
            ),
            OutlinedButton(
              onPressed: () => setState(() => _playing = false),
              child: const Text('Stop'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const IntegrationNotice(
          message: 'Animation engine not connected. Playback controls update UI state only.',
        ),
      ],
    );
  }
}

class AvatarSettingsScreen extends StatefulWidget {
  const AvatarSettingsScreen({super.key});

  @override
  State<AvatarSettingsScreen> createState() => _AvatarSettingsScreenState();
}

class _AvatarSettingsScreenState extends State<AvatarSettingsScreen> {
  double _speed = 1.0;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Avatar Settings',
      children: [
        Text('Playback speed: ${_speed.toStringAsFixed(1)}x'),
        Slider(
          value: _speed,
          min: 0.5,
          max: 1.5,
          divisions: 10,
          label: '${_speed.toStringAsFixed(1)}x',
          onChanged: (v) => setState(() => _speed = v),
        ),
      ],
    );
  }
}
