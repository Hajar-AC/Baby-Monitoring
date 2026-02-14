import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'profile_page.dart';
import 'lullaby_page.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 0;
  final AudioRecorder _recorder = AudioRecorder();
  bool _isAlarmPlaying = false;
  bool _isStreaming = false;
  double _currentAngle = 180.0;
  final List<String> _titles = [
    "Live Monitor",
    "Profile"
  ];

  // RÉFÉRENCES FIREBASE
  final DatabaseReference _cameraControlRef =
      FirebaseDatabase.instance.ref('baby_room/camera');
  final DatabaseReference _servoRef =
      FirebaseDatabase.instance.ref('baby_room/servo/angle');
  final DatabaseReference _cryDetectionRef =
      FirebaseDatabase.instance.ref('cry_detection');

  @override
  void initState() {
    super.initState();
    _loadInitialAngle();
    _checkStreamStatus();
  }

  void _loadInitialAngle() async {
    try {
      final snapshot =
          await _servoRef.get().timeout(const Duration(seconds: 5));
      if (snapshot.exists) {
        setState(() {
          _currentAngle = (snapshot.value as num).toDouble();
        });
      }
    } catch (e) {
      print("Erreur chargement initial : $e");
    }
  }

  void _checkStreamStatus() async {
    try {
      final snapshot = await _cameraControlRef.child('isRecording').get();
      if (snapshot.exists) {
        setState(() {
          _isStreaming = snapshot.value == 1;
        });
      }
    } catch (e) {
      print("Erreur vérification statut stream: $e");
    }
  }

  @override
  void dispose() {
    _recorder.dispose();
    super.dispose();
  }

  // --- LOGIQUE MIC---
  void _showMicPermissionDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20)),
          title: const Text("Accès au micro"),
          content: const Text(
              "Voulez-vous permettre l'accès au micro pour analyser les pleurs du bébé ?"),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Refuser",
                    style: TextStyle(color: Colors.red))),
            TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  _startRecordingAndAnalyze();
                },
                child: const Text("Confirmer")),
          ],
        );
      },
    );
  }

  Future<void> _startRecordingAndAnalyze() async {
    if (await _recorder.hasPermission()) {
      final directory = await getApplicationDocumentsDirectory();
      String filePath = '${directory.path}/baby_cry.m4a';
      await _recorder.start(const RecordConfig(), path: filePath);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Analyse en cours..."),
          backgroundColor: Colors.blue));
      await Future.delayed(const Duration(seconds: 5));
      await _recorder.stop();
      _simulateAIAnalysis();
    }
  }

  void _simulateAIAnalysis() {
    List<String> results = [
      "Hungry",
      "Sleepy",
      "Diaper Change",
      "Discomfort"
    ];
    _showCryResultDialog((results..shuffle()).first);
  }

  void _showCryResultDialog(String reason) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        title: const Center(child: Text("AI Analysis")),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_awesome,
                color: Colors.purple, size: 60),
            const SizedBox(height: 20),
            Text(
              reason.toUpperCase(),
              style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.purple),
            ),
          ],
        ),
        actions: [
          Center(
            child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("OK")),
          )
        ],
      ),
    );
  }

  // --- GESTION DU STREAM VIDÉO ---
  Future<void> _openStreamInBrowser() async {
    final String url = 'http://10.85.126.241:81/stream';
    
    try {
      final Uri uri = Uri.parse(url);
      
      if (await canLaunchUrl(uri)) {
        await launchUrl(
          uri,
          mode: LaunchMode.inAppWebView,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d\'ouvrir le flux vidéo'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print("Erreur lors de l'ouverture de l'URL: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _toggleStream() async {
    setState(() {
      _isStreaming = !_isStreaming;
    });

    try {
      await _cameraControlRef
          .update({'isRecording': _isStreaming ? 1 : 0})
          .timeout(const Duration(seconds: 4));

      if (_isStreaming) {
        _checkEsp32Ip();
      }
    } catch (e) {
      setState(() {
        _isStreaming = !_isStreaming;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _checkEsp32Ip() async {
    try {
      final snapshot = await FirebaseDatabase.instance
          .ref('baby_room/network/ip')
          .get()
          .timeout(const Duration(seconds: 3));

      if (!snapshot.exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('IP de la caméra non trouvée'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      print("Erreur vérification IP: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    double width = MediaQuery.of(context).size.width;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        selectedItemColor: const Color(0xFF031247),
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.videocam), label: 'Home'),
          BottomNavigationBarItem(
              icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
      body: SafeArea(child: _buildBody(width)),
    );
  }

  Widget _buildBody(double width) {
    switch (_selectedIndex) {
      case 0:
        return _buildCameraView(width);
      case 1:
        return const ProfilePage();
      default:
        return Center(
            child: Text(_titles[_selectedIndex],
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold)));
    }
  }

  Widget _buildCameraView(double width) {
    final user = FirebaseAuth.instance.currentUser;
    
    // Stream pour les capteurs
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance.ref('baby_room/sensors').onValue,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text("Connection Error"));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = (snapshot.data!.snapshot.value as Map?) ?? {};
        num temp = data['temperature'] ?? 0;
        num hum = data['humidity'] ?? 0;
        num gas = data['gas'] ?? 0;
        String statusFromRDB = data['status'] ?? "Analyzing...";

        
        // Stream pour camera 
        return StreamBuilder<DatabaseEvent>(
          stream: _cameraControlRef.onValue,
          builder: (context, cameraSnapshot) {
            int emergencyCapture = 0;
            if (cameraSnapshot.hasData && cameraSnapshot.data!.snapshot.value != null) {
              final cameraData = cameraSnapshot.data!.snapshot.value as Map?;
              emergencyCapture = cameraData?['emergency_capture'] ?? 0;
            }

            // Déterminer le statut de mouvement
            String movementStatus = emergencyCapture == 0 ? "Stable" : "Not Stable";
            Color movementColor = emergencyCapture == 0 ? Colors.green : Colors.red;

            return FutureBuilder<DocumentSnapshot>(
              future: FirebaseFirestore.instance
                  .collection('users')
                  .doc(user?.uid)
                  .get(),
              builder: (context, userSnapshot) {
                String babyName =
                    userSnapshot.data?.get('baby_name') ?? "Baby";

                // Stream pour cry_detection
                return StreamBuilder<DatabaseEvent>(
                  stream: _cryDetectionRef.onValue,
                  builder: (context, crySnapshot) {
                    String cryClass = "";
                    
                    if (crySnapshot.hasData && crySnapshot.data!.snapshot.value != null) {
                      final cryData = crySnapshot.data!.snapshot.value as Map?;
                      if (cryData != null && cryData.containsKey('class_name')) {
                        cryClass = cryData['class_name'].toString();
                      }
                    }

                    return SingleChildScrollView(
                      child: Column(
                        children: [
                          const SizedBox(height: 20),
                          Image.asset('assets/logo.png',
                              height: 120, width: width * 0.7),

                          // === SECTION VIDÉO AVEC BOUTON ===
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: GestureDetector(
                              onTap: _openStreamInBrowser,
                              child: Container(
                                height: 220,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: Colors.black,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: _isStreaming ? Colors.green : Colors.transparent,
                                    width: 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.3),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withOpacity(0.7),
                                      ],
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.2),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.play_arrow_rounded,
                                          color: Colors.white,
                                          size: 50,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'Démarrer le flux vidéo',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Regarder en direct',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.9),
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // === ACTIONS RAPIDES ===
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _buildQuickAction(Icons.mic, "Speak",
                                  _showMicPermissionDialog),
                              _buildQuickAction(
                                Icons.music_note,
                                "Lullaby",
                                () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          const LullabyPage()),
                                ),
                              ),
                            ],
                          ),

                          // === SECTION SERVO MOTEUR ===
                          Padding(
                            padding: const EdgeInsets.all(20.0),
                            child: Container(
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: const [
                                  BoxShadow(
                                      color: Colors.black12, blurRadius: 5)
                                ],
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text("Camera Angle",
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      Text(
                                        "${_currentAngle.toInt()}°",
                                        style: const TextStyle(
                                            color: Color(0xFF031247),
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                  Slider(
                                    value: _currentAngle,
                                    min: 0,
                                    max: 180,
                                    divisions: 18,
                                    activeColor: const Color(0xFF031247),
                                    onChanged: (double value) {
                                      setState(() => _currentAngle = value);
                                    },
                                    onChangeEnd: (double value) async {
                                      try {
                                        await _servoRef
                                            .set(value.toInt())
                                            .timeout(const Duration(seconds: 4));
                                        print("Angle servo mis à jour: $value");
                                      } catch (e) {
                                        print("❌ Erreur Servo : $e");
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                                'Erreur de synchronisation servo'),
                                            backgroundColor: Colors.red,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // === CARTE DE STATUT BÉBÉ ===
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: _buildStatusCard(babyName, cryClass),
                          ),

                          // === GRILLE DES CAPTEURS ===
                          Padding(
                            padding: const EdgeInsets.all(20.0),
                            child: GridView.count(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisCount: 2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 1.5,
                              children: [
                                _buildSensorCard(
                                  "Température",
                                  "${temp.toStringAsFixed(1)}°C",
                                  Icons.thermostat,
                                  Colors.orange,
                                ),
                                _buildSensorCard(
                                  "Humidité",
                                  "$hum%",
                                  Icons.water_drop,
                                  Colors.blue,
                                ),
                                _buildSensorCard(
                                  "Qualité air",
                                  "$gas ppm",
                                  Icons.air,
                                  Colors.green,
                                ),
                                _buildSensorCard(
                                  "Mouvement",
                                  movementStatus,
                                  Icons.sensors,
                                  movementColor,
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 30),
                        ],
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

 
  Widget _buildQuickAction(
      IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          CircleAvatar(
            radius: 25,
            backgroundColor: Colors.white,
            child: Icon(icon, color: const Color(0xFF031247)),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // CARTE DE STATUT BÉBÉ
  Widget _buildStatusCard(String babyName, String cryClass) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 5)
        ],
      ),
      child: Column(
        children: [
          Text(
            babyName,
            style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF031247)),
          ),
          const SizedBox(height: 5),
          if (cryClass.isNotEmpty)
            Text(
              "is $cryClass",
              style: TextStyle(
                fontSize: 18,
                color: Colors.purple,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            const Text(
              "Analyzing...",
              style: TextStyle(
                fontSize: 16,
                color: Colors.blueGrey,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSensorCard(
      String title, String value, IconData icon, Color color) {
    return Container(
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87),
          ),
        ],
      ),
    );
  }
}