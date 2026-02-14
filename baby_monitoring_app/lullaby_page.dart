import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';

class LullabyPage extends StatefulWidget {
  const LullabyPage({super.key});

  @override
  State<LullabyPage> createState() => _LullabyPageState();
}

class _LullabyPageState extends State<LullabyPage> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlaying = false;
  String? _currentFile;

  // Liste des 5 audios
  final List<Map<String, String>> _sleepSongs = [
    {"title": "Soft Lullaby", "file": "audio/sleep_1.mp3"},
    {"title": "Magic Moonlight", "file": "audio/sleep_2.mp3"},
    {"title": "Cloud Dreams", "file": "audio/sleep_3.mp3"},
    {"title": "Sweet Dreams", "file": "audio/sleep_4.mp3"},
    {"title": "Night Sky Melodies", "file": "audio/sleep_5.mp3"},
  ];

  @override
  void initState() {
    super.initState();
    // Configure la musique pour qu'elle tourne en boucle (Loop)
    _audioPlayer.setReleaseMode(ReleaseMode.loop);
  }

  @override
  void dispose() {
    _audioPlayer.dispose(); 
    super.dispose();
  }

  void _playPause(String filePath) async {
    try {
      if (_currentFile == filePath && _isPlaying) {
        await _audioPlayer.pause();
        setState(() => _isPlaying = false);
      } else {
        await _audioPlayer.play(AssetSource(filePath));
        setState(() {
          _currentFile = filePath;
          _isPlaying = true;
        });
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error playing audio: $e")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          "Sleepy Time",
          style: TextStyle(color: Colors.white),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        backgroundColor: const Color.fromARGB(255, 127, 5, 123),
        centerTitle: true,
        elevation: 0,
      ),
      body: Column(
        children: [
          const SizedBox(height: 30),
          
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 20),
              child: Image.asset(
                'assets/sleepy_time.png',
                height: 220, 
                width: 220,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                
                  return const Icon(
                    Icons.nightlight_round,
                    size: 100,
                    color: Colors.amber,
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 30),
          
          // Liste des musiques
          Expanded(
            child: ListView.builder(
              itemCount: _sleepSongs.length,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemBuilder: (context, index) {
                String file = _sleepSongs[index]['file']!;
                bool isCurrent = _currentFile == file;

                return Container(
                  margin: const EdgeInsets.only(bottom: 15),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    leading: CircleAvatar(
                      backgroundColor: isCurrent 
                          ? const Color.fromARGB(255, 127, 5, 123) 
                          : Colors.grey.shade100,
                      child: Icon(
                        isCurrent && _isPlaying ? Icons.music_note : Icons.bedtime_outlined,
                        color: isCurrent ? Colors.white : Colors.grey,
                      ),
                    ),
                    title: Text(
                      _sleepSongs[index]['title']!,
                      style: TextStyle(
                        fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                        color: isCurrent ? const Color.fromARGB(255, 127, 5, 123) : Colors.black87,
                      ),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        isCurrent && _isPlaying 
                            ? Icons.pause_circle_filled 
                            : Icons.play_circle_filled,
                        size: 45,
                        color: const Color.fromARGB(255, 127, 5, 123),
                      ),
                      onPressed: () => _playPause(file),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}