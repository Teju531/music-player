import 'dart:math';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../services/queue_service.dart';
import '../services/audio_service.dart';

class PlayerScreen extends StatefulWidget {
  final List<SongModel> songs;
  final int currentIndex;

  const PlayerScreen({
    super.key,
    required this.songs,
    required this.currentIndex,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with TickerProviderStateMixin {
    final AudioPlayer _audioPlayer = globalPlayer;
  late int currentIndex;
  bool isPlaying = false;

  late AnimationController leftController;
  late AnimationController rightController;

  @override
  void initState() {
    super.initState();
    currentIndex = widget.currentIndex;

    leftController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5500),
    );

    rightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    );

    _initPlayer();
  }

  Future<void> _initPlayer() async {
    await _audioPlayer.setFilePath(widget.songs[currentIndex].data);
    _audioPlayer.play();

    _audioPlayer.playerStateStream.listen((state) {
      setState(() => isPlaying = state.playing);

      if (state.playing) {
        leftController.repeat();
        rightController.repeat();
      } else {
        leftController.stop();
        rightController.stop();
      }
    });
  }

  void playNext() async {
    final queuedSong = queueService.getNextFromQueue();
    if (queuedSong != null) {
      await _audioPlayer.setFilePath(queuedSong.data);
      _audioPlayer.play();
      return;
    }

    currentIndex = (currentIndex + 1) % widget.songs.length;

    await _audioPlayer.setFilePath(widget.songs[currentIndex].data);
    _audioPlayer.play();
  }

  void playPrevious() async {
    currentIndex =
        (currentIndex - 1) < 0 ? widget.songs.length - 1 : currentIndex - 1;

    await _audioPlayer.setFilePath(widget.songs[currentIndex].data);
    _audioPlayer.play();
  }

  void togglePlayPause() {
    isPlaying ? _audioPlayer.pause() : _audioPlayer.play();
  }

  @override
  void dispose() {
    leftController.dispose();
    rightController.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trackNumber = (currentIndex + 1).toString().padLeft(2, '0');

    return Scaffold(
      backgroundColor: const Color(0xFF2B2B2B),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 50),

            Text(
              "TRACK:$trackNumber",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                letterSpacing: 2,
              ),
            ),

            const SizedBox(height: 40),

            // REELS + TAPE
            SizedBox(
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                    Flexible(
                    child: _buildReel(leftController, tapeFill: 0.7),
                    ),
                      Flexible(
                      child: _buildReel(rightController, tapeFill: 0.7),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 40),

            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.skip_previous),
                  color: Colors.white,
                  iconSize: 40,
                  onPressed: playPrevious,
                ),
                const SizedBox(width: 30),
                IconButton(
                  icon: Icon(
                    isPlaying
                        ? Icons.pause_circle
                        : Icons.play_circle,
                  ),
                  color: Colors.redAccent,
                  iconSize: 70,
                  onPressed: togglePlayPause,
                ),
                const SizedBox(width: 30),
                IconButton(
                  icon: const Icon(Icons.skip_next),
                  color: Colors.white,
                  iconSize: 40,
                  onPressed: playNext,
                ),
              ],
            ),

            const Spacer(),

            Text(
              isPlaying ? "PLAYING" : "STOPPED",
              style: TextStyle(
                color: isPlaying ? Colors.greenAccent : Colors.redAccent,
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildReel(AnimationController controller,
      {required double tapeFill}) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        return Transform.rotate(
          angle: controller.value * 2 * pi,
          child: CustomPaint(
            size: const Size(170, 170),
            painter: ReelPainter(tapeFill),
          ),
        );
      },
    );
  }
}

class ReelPainter extends CustomPainter {
  final double tapeFill;

  ReelPainter(this.tapeFill);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2;
    final rimRadius = outerRadius - 4;
    final plateRadius = outerRadius - 12;

    final tapeRadius =
        22 + (outerRadius - 40) * tapeFill.clamp(0.2, 0.95);

    // METALLIC OUTER RIM
    final rimPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.4, -0.6),
        radius: 1.2,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFEDEDED),
          Color(0xFFD6D8D5),
          Color(0xFFBFC2BE),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: rimRadius));

    canvas.drawCircle(center, rimRadius, rimPaint);

    // TAPE
    final tapePaint = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0xFF9A725C),
          Color(0xFF7A5745),
          Color(0xFF5E4235),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: tapeRadius));

    canvas.drawCircle(center, tapeRadius, tapePaint);

    // METAL PLATE
    final platePaint = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0xFFFBFBFA),
          Color(0xFFF0F1EE),
          Color(0xFFE0E1DE),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: plateRadius));

    canvas.saveLayer(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint(),
    );

    canvas.drawCircle(center, plateRadius, platePaint);

    final cutPaint = Paint()
      ..color = Colors.black
      ..blendMode = BlendMode.clear;

    for (int i = 0; i < 5; i++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(i * 2 * pi / 5);
      canvas.translate(-center.dx, -center.dy);

      final path = Path()
        ..moveTo(center.dx + 28, center.dy - 18)
        ..lineTo(center.dx + outerRadius - 18, center.dy - 28)
        ..lineTo(center.dx + outerRadius - 18, center.dy + 28)
        ..lineTo(center.dx + 28, center.dy + 18)
        ..close();

      canvas.drawPath(path, cutPaint);
      canvas.restore();
    }

    canvas.restore();

    // CENTER HUB
    canvas.drawCircle(
      center,
      16,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0xFFF0F1EF),
            Color(0xFFC8CBC8),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: 16)),
    );
  }

  @override
  bool shouldRepaint(covariant ReelPainter oldDelegate) =>
      oldDelegate.tapeFill != tapeFill;
}