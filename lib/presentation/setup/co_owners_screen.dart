import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../auth/admin_register_screen.dart';

class CoOwnersScreen extends StatelessWidget {
  const CoOwnersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final owners = controller.owners;

    return Scaffold(
      appBar: AppBar(title: const Text('Co-Owners / Admins')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const AdminRegisterScreen(isCoOwnerMode: true),
            ),
          );
        },
        icon: const Icon(Icons.person_add),
        label: const Text('Add Co-Owner'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
              itemCount: owners.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final owner = owners[index];
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.admin_panel_settings_outlined),
                    ),
                    title: Text(
                      owner.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${owner.phone}'
                      '${owner.isPrimary ? ' • Primary Admin' : ' • Co-Owner'}'
                      '${owner.servesCustomers ? ' • Serves Customers' : ''}',
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
