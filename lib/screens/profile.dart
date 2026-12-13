import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';
import 'auth.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final u = Api.user ?? <String, dynamic>{};
    return Scaffold(
      appBar: AppBar(title: const Text('Your profile')),
      body: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const Center(
            child: CircleAvatar(
                radius: 38,
                backgroundColor: mist,
                child: Icon(Icons.person, color: forest, size: 40)),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text('${u['name'] ?? ''}',
                style: const TextStyle(
                    fontSize: 24, color: forest, fontWeight: FontWeight.w800)),
          ),
          Center(
            child: Text('@${u['username'] ?? ''}', style: const TextStyle(color: muted)),
          ),
          const SizedBox(height: 22),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Server',
                  style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 3),
              Text(Api.baseUrl, style: const TextStyle(color: ink, fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  foregroundColor: danger, side: const BorderSide(color: danger)),
              icon: const Icon(Icons.logout),
              label: const Text('Log out / change server'),
              onPressed: () async {
                await Api.logout();
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const AuthScreen()),
                    (route) => false);
              },
            ),
          ),
        ],
      ),
    );
  }
}
