
class RoleDashboard extends StatelessWidget {
  const RoleDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const LoginScreen();
    }

    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'FIRESTORE ERROR\n\n'
                  '${snapshot.error}\n\n'
                  'UID: ${user.uid}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        if (!snapshot.hasData || !snapshot.data!.exists) {
          return Scaffold(
            body: Center(
              child: Text(
                'USER DOCUMENT NOT FOUND\n\n'
                'UID: ${user.uid}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final data =
            snapshot.data!.data() as Map<String, dynamic>;

        final active = data['active'] == true;
        final role = data['role'] ?? 'unknown';

        if (!active) {
          return Scaffold(
            body: Center(
              child: Text(
                'ACCOUNT NOT ACTIVE\n\n'
                'Active: ${data['active']}\n'
                'UID: ${user.uid}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('UNIQUE AGENCY FMCG'),
            actions: [
              IconButton(
                icon: const Icon(Icons.logout),
                onPressed: () async {
                  await FirebaseAuth.instance.signOut();
                },
              ),
            ],
          ),
          body: Center(
            child: Text(
              'ACCOUNT ACTIVATED SUCCESSFULLY!\n\n'
              'Role: $role\n'
              'UID: ${user.uid}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      },
    );
  }
}
