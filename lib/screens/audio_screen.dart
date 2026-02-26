import 'package:flutter/material.dart';

class AudioScreen extends StatefulWidget {
  const AudioScreen({super.key});

  @override
  State<AudioScreen> createState() => _AudioScreenState();
}

class _AudioScreenState extends State<AudioScreen> {
  String _preset = 'Flat';
  double _bass = 0;
  double _treble = 0;
  bool _loudness = false;
  bool _crossfade = false;

  static const List<String> _presets = <String>[
    'Flat',
    'Pop',
    'Rock',
    'Jazz',
    'Classical',
    'Electronic',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        title: const Text('Audio Settings'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionCard(
            title: 'Equalizer Preset',
            child: DropdownButtonFormField<String>(
              initialValue: _preset,
              dropdownColor: const Color(0xFF151515),
              style: const TextStyle(color: Colors.white),
              decoration: _inputDecoration(),
              items: _presets
                  .map((p) => DropdownMenuItem<String>(
                        value: p,
                        child: Text(p),
                      ))
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _preset = value);
              },
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Tone',
            child: Column(
              children: [
                _sliderRow(
                  label: 'Bass',
                  value: _bass,
                  onChanged: (v) => setState(() => _bass = v),
                ),
                const SizedBox(height: 10),
                _sliderRow(
                  label: 'Treble',
                  value: _treble,
                  onChanged: (v) => setState(() => _treble = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Enhancements',
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Loudness Boost',
                      style: TextStyle(color: Colors.white)),
                  value: _loudness,
                  activeColor: const Color(0xFF79F6FC),
                  onChanged: (value) => setState(() => _loudness = value),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title:
                      const Text('Crossfade', style: TextStyle(color: Colors.white)),
                  value: _crossfade,
                  activeColor: const Color(0xFF79F6FC),
                  onChanged: (value) => setState(() => _crossfade = value),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required double value,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 15)),
            Text(value.toStringAsFixed(1),
                style: const TextStyle(color: Colors.white70)),
          ],
        ),
        Slider(
          value: value,
          min: -10,
          max: 10,
          divisions: 40,
          activeColor: const Color(0xFF79F6FC),
          inactiveColor: Colors.white24,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF151515),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  InputDecoration _inputDecoration() {
    return InputDecoration(
      filled: true,
      fillColor: Colors.black,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.white24),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF79F6FC)),
      ),
    );
  }
}
