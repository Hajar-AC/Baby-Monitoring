import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart'; 
import 'dashboard.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  // Parent Controllers
  final _parentFirstNameController = TextEditingController();
  final _parentLastNameController = TextEditingController();
  
  // Auth Controllers
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  
  // Baby Controllers
  final _babyNameController = TextEditingController();
  final _babyBirthController = TextEditingController();

  bool _isLogin = true; 
  bool _isLoading = false;

  // Fonction pour afficher l'alerte 
  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.error_outline, color: Color.fromARGB(255, 160, 28, 28)),
            SizedBox(width: 10),
            Text("Authentication Error"),
          ],
        ),
        content: Text(message, style: const TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("OK", style: TextStyle(fontWeight: FontWeight.bold, color: Color.fromARGB(255, 127, 5, 123))),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    setState(() => _isLoading = true);
    try {
      if (_isLogin) {
        // --- LOGIN ---
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
      } else {
        // --- SIGN UP ---
        UserCredential userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );

        // 1. Save ALL info to Firestore (Parents + Baby)
        await FirebaseFirestore.instance.collection('users').doc(userCredential.user!.uid).set({
          'parent_firstname': _parentFirstNameController.text.trim(),
          'parent_lastname': _parentLastNameController.text.trim(),
          'email': _emailController.text.trim(),
          'baby_name': _babyNameController.text.trim(),
          'baby_birthday': _babyBirthController.text.trim(),
          'created_at': FieldValue.serverTimestamp(),
        });

        // 2. Initialize Servo Angle in Realtime Database
        final DatabaseReference dbRef = FirebaseDatabase.instance.ref();
        await dbRef.child('servo').set({
          'angle': 180,
        });
      }

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const DashboardPage()),
        );
      }
    } on FirebaseAuthException catch (e) {
      // Gestion des erreurs spécifiques pour l'alerte
      if (e.code == 'user-not-found' || e.code == 'invalid-credential') {
        _showErrorDialog("No account found with this email. Please check your email or sign up.");
      } else if (e.code == 'wrong-password') {
        _showErrorDialog("Incorrect password. Please try again.");
      } else {
        _showErrorDialog(e.message ?? "An authentication error occurred.");
      }
    } catch (e) {
      _showErrorDialog("An unexpected error occurred. Please try again later.");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(25.0),
          child: Column(
            children: [
              Image.asset('assets/logo.png', height: 180),
              const SizedBox(height: 20),
              Text(
                  _isLogin ? "Parental access" : "Family Registration", 
                  style: const TextStyle(
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                    color: Color.fromARGB(255, 100, 100, 106),
                  ),
                ),
              const SizedBox(height: 25),

              //PARENT FIELDS (Sign up only)
              if (!_isLogin) ...[
                Row(
                  children: [
                    Expanded(child: _buildInput(_parentFirstNameController, "First Name", Icons.person_outline)),
                    const SizedBox(width: 10),
                    Expanded(child: _buildInput(_parentLastNameController, "Last Name", Icons.person_outline)),
                  ],
                ),
                const SizedBox(height: 15),
              ],

              // Common Fields (Email/Password)
              _buildInput(_emailController, "Email", Icons.email_outlined),
              const SizedBox(height: 15),
              _buildInput(_passwordController, "Password", Icons.lock_outline, isObscure: true),
              
              //BABY FIELDS (Sign up only)
              if (!_isLogin) ...[
                const SizedBox(height: 25),
                const Divider(),
                const Text("Baby's Information", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                const SizedBox(height: 15),
                _buildInput(_babyNameController, "Baby's Name", Icons.child_care),
                const SizedBox(height: 15),
                _buildInput(_babyBirthController, "Date of Birth", Icons.cake_outlined),
              ],

              const SizedBox(height: 30),

              // Main Button
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 127, 5, 123),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading 
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(_isLogin ? "LOG IN" : "CREATE ACCOUNT", 
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),

              const SizedBox(height: 15),

              TextButton(
                onPressed: () => setState(() => _isLogin = !_isLogin),
                child: Text(
                  _isLogin ? "No account? Sign up here" : "Already registered? Log in",
                  style: const TextStyle(color: Colors.blueGrey),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInput(TextEditingController controller, String label, IconData icon, {bool isObscure = false}) {
    return TextField(
      controller: controller,
      obscureText: isObscure,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      ),
    );
  }
}