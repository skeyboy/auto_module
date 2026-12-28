import 'package:flutter/widgets.dart';
import 'package:gx_routing/gx_routing.dart';

void main() => runApp(const SessionDemo());

class SessionDemo extends StatefulWidget {
  const SessionDemo({super.key});
  @override
  State<SessionDemo> createState() => _SessionDemoState();
}

class _SessionDemoState extends State<SessionDemo> {
  final session = GxSession();
  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: ListenableBuilder(
        listenable: session,
        builder: (_, child) => GestureDetector(
          onTap: () {
            // Simulation only: in production supply grants from a verified identity.
            if (session.signedIn) {
              session.signOut();
            } else {
              session.signIn('demo');
            }
          },
          child: Text(session.signedIn ? 'Sign out' : 'Sign in'),
        ),
      ),
    ),
  );
}
