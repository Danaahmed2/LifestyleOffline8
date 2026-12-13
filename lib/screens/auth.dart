import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';
import 'shell.dart';

class AuthScreen extends StatefulWidget {
  final String? message;
  const AuthScreen({super.key, this.message});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final TextEditingController server;
  final username = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  bool register = false;
  bool busy = false;
  bool hide = true;
  String? error;

  @override
  void initState() {
    super.initState();
    server = TextEditingController(text: Api.baseUrl);
    error = widget.message;
  }

  @override
  void dispose() {
    server.dispose();
    username.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    FocusScope.of(context).unfocus();
    if (server.text.trim().isEmpty) {
      setState(() => error = 'Enter the server address first.');
      return;
    }
    if (username.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = 'Enter your username and password.');
      return;
    }
    if (register && name.text.trim().isEmpty) {
      setState(() => error = 'Enter your name.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Api.setServer(server.text);
      if (register) {
        await Api.register(
            name: name.text.trim(),
            username: username.text.trim(),
            password: password.text);
      } else {
        await Api.login(username.text.trim(), password.text);
      }
      if (!mounted) return;
      Navigator.of(context)
          .pushReplacement(MaterialPageRoute(builder: (_) => const Shell()));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        busy = false;
      });
    }
  }

  InputDecoration deco(String label, {String? hint, Widget? suffix}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 78,
                      height: 78,
                      decoration: BoxDecoration(
                          color: mist, borderRadius: BorderRadius.circular(26)),
                      child: const Icon(Icons.spa_rounded, size: 44, color: forest),
                    ),
                    const SizedBox(height: 20),
                    const Text('Mind Garden',
                        style: TextStyle(
                            fontSize: 32, fontWeight: FontWeight.w800, color: forest)),
                    const SizedBox(height: 6),
                    Text(
                        register
                            ? 'Create your account and start growing.'
                            : 'Welcome back. Log in to continue.',
                        style: const TextStyle(color: muted)),
                    const SizedBox(height: 22),
                    TextField(
                      controller: server,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: deco('Server address',
                          hint: '192.168.1.20:5000',
                          suffix: const Icon(Icons.dns_outlined)),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(6, 6, 6, 14),
                      child: Text(
                          'The address printed on your PC when you run:  python app.py --phone',
                          style: TextStyle(color: muted, fontSize: 11.5)),
                    ),
                    if (register) ...[
                      TextField(controller: name, decoration: deco('Your name')),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: username,
                      autocorrect: false,
                      decoration: deco('Username'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: password,
                      obscureText: hide,
                      onSubmitted: (_) => busy ? null : submit(),
                      decoration: deco('Password',
                          suffix: IconButton(
                            icon: Icon(hide ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => hide = !hide),
                          )),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Text(error!, style: const TextStyle(color: danger, fontSize: 13)),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: forest),
                        onPressed: busy ? null : submit,
                        child: busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5, color: Colors.white))
                            : Text(register ? 'Create account' : 'Log in',
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                  register = !register;
                                  error = null;
                                }),
                        child: Text(
                            register
                                ? 'I already have an account'
                                : 'New here? Create an account',
                            style: const TextStyle(color: forest)),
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
